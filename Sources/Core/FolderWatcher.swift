import Foundation
import CoreServices

public enum FolderWatcherError: Error, LocalizedError, Equatable {
    case noRoots
    case invalidRoot(URL)
    case rootNotDirectory(URL)
    case streamCreationFailed
    case streamStartFailed

    public var errorDescription: String? {
        switch self {
        case .noRoots:
            return "At least one watch root is required."
        case .invalidRoot(let url):
            return "The watch root is not a local file URL: \(url.absoluteString)"
        case .rootNotDirectory(let url):
            return "The watch root is not an existing directory: \(url.path)"
        case .streamCreationFailed:
            return "The file system event stream could not be created."
        case .streamStartFailed:
            return "The file system event stream could not be started."
        }
    }
}

public final class FolderWatcher {
    public init() {}

    deinit {
        stop()
    }

    public func start(roots: [URL], handler: @escaping ([URL], Set<URL>, Bool) -> Void) throws {
        let watchedRoots = try WatcherRoot.makeRoots(from: roots)

        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }

        let session = WatcherSession(
            roots: watchedRoots,
            startedAt: Date(),
            handler: handler
        )
        let callbackQueue = DispatchQueue(
            label: "io.github.puerjjj.CloudOmit.FolderWatcher.\(UUID().uuidString)",
            qos: .utility
        )
        let contextInfo = Unmanaged.passUnretained(session).toOpaque()
        var context = FSEventStreamContext(
            version: 0,
            info: contextInfo,
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let streamPaths = watchedRoots.map(\.logicalPath) as CFArray
        let createFlags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents |
            kFSEventStreamCreateFlagWatchRoot |
            kFSEventStreamCreateFlagUseCFTypes
        )
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            FolderWatcher.streamCallback,
            &context,
            streamPaths,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            FolderWatcher.latency,
            createFlags
        ) else {
            session.deactivate()
            throw FolderWatcherError.streamCreationFailed
        }

        FSEventStreamSetDispatchQueue(stream, callbackQueue)
        guard FSEventStreamStart(stream) else {
            session.deactivate()
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            callbackQueue.sync {}
            throw FolderWatcherError.streamStartFailed
        }

        let nextState = WatcherState(
            stream: stream,
            callbackQueue: callbackQueue,
            session: session
        )
        let previousState = state
        state = nextState
        if let previousState {
            retire(previousState)
        }
    }

    public func stop() {
        lifecycleLock.lock()
        let previousState = state
        state = nil
        lifecycleLock.unlock()

        if let previousState {
            retire(previousState)
        }
    }

    private static let latency: CFTimeInterval = 0.1

    private static let streamCallback: FSEventStreamCallback = {
        _, info, reportedEventCount, eventPaths, eventFlags, _ in
        guard let info else { return }
        let session = Unmanaged<WatcherSession>.fromOpaque(info).takeUnretainedValue()
        guard session.isActive else { return }

        let pathArray = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
        let availableCount = CFArrayGetCount(pathArray)
        let decodedCount = min(reportedEventCount, availableCount)
        var events: [RawWatcherEvent] = []
        events.reserveCapacity(decodedCount)
        var malformed = reportedEventCount != availableCount

        for index in 0..<decodedCount {
            guard let rawValue = CFArrayGetValueAtIndex(pathArray, index) else {
                malformed = true
                continue
            }
            let cfValue = unsafeBitCast(rawValue, to: CFTypeRef.self)
            guard CFGetTypeID(cfValue) == CFStringGetTypeID() else {
                malformed = true
                continue
            }
            let path = Unmanaged<CFString>.fromOpaque(rawValue).takeUnretainedValue() as String
            events.append(RawWatcherEvent(path: path, flags: eventFlags[index]))
        }

        var batch = WatcherEventClassifier.classify(
            events: events,
            reportedEventCount: reportedEventCount,
            roots: session.roots
        )
        if malformed {
            batch = batch.requiringFullRescan()
        }
        session.deliver(batch)
    }

    private let lifecycleLock = NSLock()
    private var state: WatcherState?

    private func retire(_ oldState: WatcherState) {
        oldState.session.deactivate()
        FSEventStreamStop(oldState.stream)
        FSEventStreamInvalidate(oldState.stream)
        FSEventStreamRelease(oldState.stream)
        oldState.callbackQueue.sync {}
    }
}

private struct WatcherState {
    let stream: FSEventStreamRef
    let callbackQueue: DispatchQueue
    let session: WatcherSession
}

private final class WatcherSession {
    let roots: [WatcherRoot]

    init(
        roots: [WatcherRoot],
        startedAt: Date,
        handler: @escaping ([URL], Set<URL>, Bool) -> Void
    ) {
        self.roots = roots
        self.startedAt = startedAt
        self.handler = handler
    }

    var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return active
    }

    func deactivate() {
        lock.lock()
        active = false
        lock.unlock()
    }

    func deliver(_ batch: WatcherBatch) {
        guard isActive else { return }
        let filteredBatch = filteringPreexistingDirectories(from: batch)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isActive else { return }
            self.handler(
                filteredBatch.changedPaths,
                filteredBatch.newDirectories,
                filteredBatch.requiresFullRescan
            )
        }
    }

    private func filteringPreexistingDirectories(from batch: WatcherBatch) -> WatcherBatch {
        guard !batch.newDirectories.isEmpty else { return batch }
        let existingBeforeStart = batch.newDirectories.filter { url in
            guard let creationDate = (
                try? url.resourceValues(forKeys: [.creationDateKey])
            )?.creationDate else {
                return false
            }
            return creationDate < startedAt
        }
        guard !existingBeforeStart.isEmpty else { return batch }
        return WatcherBatch(
            changedPaths: batch.changedPaths,
            newDirectories: batch.newDirectories.subtracting(existingBeforeStart),
            requiresFullRescan: batch.requiresFullRescan
        )
    }

    private let lock = NSLock()
    private let startedAt: Date
    private let handler: ([URL], Set<URL>, Bool) -> Void
    private var active = true
}

struct WatcherRoot: Equatable {
    let logicalURL: URL
    let logicalPath: String
    let matchingPaths: [String]

    init(url: URL) throws {
        guard url.isFileURL else {
            throw FolderWatcherError.invalidRoot(url)
        }
        guard url.path.hasPrefix("/") else {
            throw FolderWatcherError.invalidRoot(url)
        }
        let logicalPath = WatcherRoot.lexicalPath(url.path)

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: logicalPath, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw FolderWatcherError.rootNotDirectory(url)
        }

        var candidates: [String] = []
        let resolvedPath = WatcherRoot.lexicalPath(url.resolvingSymlinksInPath().path)
        let canonicalPath = (try? url.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath
        var pathsToAdd = [logicalPath, resolvedPath]
        if let canonicalPath {
            pathsToAdd.append(WatcherRoot.lexicalPath(canonicalPath))
        }
        if let physicalCanonicalPath = WatcherRoot.physicalCanonicalPath(for: url) {
            pathsToAdd.append(physicalCanonicalPath)
        }
        for candidate in pathsToAdd where candidate.hasPrefix("/") && !candidates.contains(candidate) {
            candidates.append(candidate)
        }

        self.logicalURL = URL(fileURLWithPath: logicalPath, isDirectory: true)
        self.logicalPath = logicalPath
        self.matchingPaths = candidates
    }

    static func makeRoots(from urls: [URL]) throws -> [WatcherRoot] {
        guard !urls.isEmpty else {
            throw FolderWatcherError.noRoots
        }
        var roots: [WatcherRoot] = []
        var seenPaths: Set<String> = []
        for url in urls {
            let root = try WatcherRoot(url: url)
            if seenPaths.insert(root.logicalPath).inserted {
                roots.append(root)
            }
        }
        return roots
    }

    func matchLength(for standardizedPath: String) -> Int? {
        var bestLength: Int?
        for candidate in matchingPaths where matches(candidate, path: standardizedPath) {
            if bestLength == nil || candidate.count > bestLength! {
                bestLength = candidate.count
            }
        }
        return bestLength
    }

    func mappedPath(from standardizedPath: String, matchedLength: Int) -> String? {
        guard let candidate = matchingPaths.first(where: {
            $0.count == matchedLength && matches($0, path: standardizedPath)
        }) else {
            return nil
        }
        let suffix = standardizedPath.dropFirst(candidate.count)
        let relative = suffix.hasPrefix("/") ? String(suffix.dropFirst()) : String(suffix)
        if relative.isEmpty {
            return logicalPath
        }
        return logicalPath == "/" ? "/" + relative : logicalPath + "/" + relative
    }

    private func matches(_ candidate: String, path: String) -> Bool {
        if path == candidate {
            return true
        }
        if candidate == "/" {
            return path.hasPrefix("/")
        }
        return path.hasPrefix(candidate + "/")
    }

    static func lexicalPath(_ path: String) -> String {
        var components: [String] = []
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            if component == "." {
                continue
            }
            if component == ".." {
                if !components.isEmpty {
                    components.removeLast()
                }
                continue
            }
            components.append(String(component))
        }
        return "/" + components.joined(separator: "/")
    }

    private static func physicalCanonicalPath(for url: URL) -> String? {
        var currentURL = url
        for _ in 0..<32 {
            guard let resourceValues = try? currentURL.resourceValues(
                forKeys: [.canonicalPathKey, .isSymbolicLinkKey]
            ), let canonicalPath = resourceValues.canonicalPath else {
                return nil
            }
            let canonicalURL = URL(fileURLWithPath: canonicalPath)
            if resourceValues.isSymbolicLink == true,
               let destination = try? FileManager.default.destinationOfSymbolicLink(
                   atPath: canonicalURL.path
               ) {
                let destinationPath: String
                if destination.hasPrefix("/") {
                    destinationPath = destination
                } else {
                    let parentPath = (canonicalURL.path as NSString).deletingLastPathComponent
                    destinationPath = parentPath + "/" + destination
                }
                currentURL = URL(fileURLWithPath: lexicalPath(destinationPath))
                continue
            }
            return lexicalPath(canonicalPath)
        }
        return nil
    }
}

struct RawWatcherEvent {
    let path: String
    let flags: FSEventStreamEventFlags
}

struct WatcherBatch {
    let changedPaths: [URL]
    let newDirectories: Set<URL>
    let requiresFullRescan: Bool

    func requiringFullRescan() -> WatcherBatch {
        WatcherBatch(
            changedPaths: changedPaths,
            newDirectories: [],
            requiresFullRescan: true
        )
    }
}

enum WatcherEventClassifier {
    static let maxRawEventsPerBatch = 2048
    static let maxChangedPathsPerBatch = 2048
    static let maxNewDirectoriesPerBatch = 128

    static let itemCreated = FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated)
    static let itemRemoved = FSEventStreamEventFlags(kFSEventStreamEventFlagItemRemoved)
    static let itemRenamed = FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed)
    static let itemIsDir = FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsDir)
    static let itemIsSymlink = FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsSymlink)
    static let itemIsHardlink = FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsHardlink)
    static let itemIsLastHardlink = FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsLastHardlink)
    static let itemCloned = FSEventStreamEventFlags(kFSEventStreamEventFlagItemCloned)
    static let historyDone = FSEventStreamEventFlags(kFSEventStreamEventFlagHistoryDone)
    static let mount = FSEventStreamEventFlags(kFSEventStreamEventFlagMount)
    static let unmount = FSEventStreamEventFlags(kFSEventStreamEventFlagUnmount)

    static let rescanFlags = FSEventStreamEventFlags(
        kFSEventStreamEventFlagMustScanSubDirs |
        kFSEventStreamEventFlagUserDropped |
        kFSEventStreamEventFlagKernelDropped |
        kFSEventStreamEventFlagEventIdsWrapped |
        kFSEventStreamEventFlagRootChanged |
        kFSEventStreamEventFlagMount |
        kFSEventStreamEventFlagUnmount
    )

    static let allowedNewDirectoryFlags = FSEventStreamEventFlags(
        kFSEventStreamEventFlagItemCreated |
        kFSEventStreamEventFlagItemIsDir |
        kFSEventStreamEventFlagItemInodeMetaMod |
        kFSEventStreamEventFlagItemModified |
        kFSEventStreamEventFlagItemFinderInfoMod |
        kFSEventStreamEventFlagItemChangeOwner |
        kFSEventStreamEventFlagItemXattrMod |
        kFSEventStreamEventFlagOwnEvent
    )

    static func classify(
        events: [RawWatcherEvent],
        reportedEventCount: Int? = nil,
        roots: [WatcherRoot]
    ) -> WatcherBatch {
        let rawCount = max(reportedEventCount ?? events.count, events.count)
        var requiresFullRescan = rawCount > maxRawEventsPerBatch
        var orderedPaths: [String] = []
        var flagsByPath: [String: FSEventStreamEventFlags] = [:]

        for event in events {
            if event.flags & rescanFlags != 0 {
                requiresFullRescan = true
            }
            if event.flags & historyDone != 0 {
                continue
            }
            guard let mappedPath = map(path: event.path, roots: roots) else {
                continue
            }
            if let existingFlags = flagsByPath[mappedPath] {
                flagsByPath[mappedPath] = existingFlags | event.flags
            } else {
                orderedPaths.append(mappedPath)
                flagsByPath[mappedPath] = event.flags
            }
        }

        if orderedPaths.count > maxChangedPathsPerBatch {
            requiresFullRescan = true
        }

        let rootPaths = Set(roots.map(\.logicalPath))
        let newDirectoryCandidates = orderedPaths.filter { path in
            guard !rootPaths.contains(path),
                  let eventFlags = flagsByPath[path] else {
                return false
            }
            let requiredFlags = itemCreated | itemIsDir
            return eventFlags & requiredFlags == requiredFlags &&
                eventFlags & ~allowedNewDirectoryFlags == 0
        }
        if newDirectoryCandidates.count > maxNewDirectoriesPerBatch {
            requiresFullRescan = true
        }

        let changedPaths = orderedPaths.map { path -> URL in
            let isDirectory = rootPaths.contains(path) ||
                ((flagsByPath[path] ?? 0) & itemIsDir != 0)
            return URL(fileURLWithPath: path, isDirectory: isDirectory)
        }
        let newDirectories: Set<URL>
        if requiresFullRescan {
            newDirectories = []
        } else {
            newDirectories = Set(
                newDirectoryCandidates.map { URL(fileURLWithPath: $0, isDirectory: true) }
            )
        }

        return WatcherBatch(
            changedPaths: changedPaths,
            newDirectories: newDirectories,
            requiresFullRescan: requiresFullRescan
        )
    }

    private static func map(path rawPath: String, roots: [WatcherRoot]) -> String? {
        guard rawPath.hasPrefix("/") else { return nil }
        let standardizedPath = WatcherRoot.lexicalPath(rawPath)

        var bestRoot: WatcherRoot?
        var bestLength = -1
        for root in roots {
            guard let matchLength = root.matchLength(for: standardizedPath) else { continue }
            if matchLength > bestLength {
                bestLength = matchLength
                bestRoot = root
            }
        }
        return bestRoot?.mappedPath(from: standardizedPath, matchedLength: bestLength)
    }
}
