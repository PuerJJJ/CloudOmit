import Combine
import Foundation

public struct TransferReading: Identifiable, Equatable, Sendable {
    public var id: String
    public var url: URL?
    public var uploading: Bool
    public var completed: Int64
    public var total: Int64
    public var itemCount: Int?
    public var bytesPerSecond: Double?
    public var stalled: Bool
    public var status: String

    public init(
        id: String,
        url: URL?,
        uploading: Bool,
        completed: Int64,
        total: Int64,
        itemCount: Int? = nil,
        bytesPerSecond: Double? = nil,
        stalled: Bool = false,
        status: String = "active"
    ) {
        self.id = id
        self.url = url
        self.uploading = uploading
        self.completed = completed
        self.total = total
        self.itemCount = itemCount
        self.bytesPerSecond = bytesPerSecond
        self.stalled = stalled
        self.status = status
    }
}

public struct TransferMenuSummary: Equatable, Sendable {
    public let uploadBytesPerSecond: Double?
    public let downloadBytesPerSecond: Double?
    public let completedBytes: Int64
    public let totalBytes: Int64
    public let itemCount: Int?
    public let progressFraction: Double?
    public let isUploading: Bool
    public let isDownloading: Bool

    public init?(readings: [TransferReading]) {
        var seen = Set<String>()
        let global = readings.filter { reading in
            guard reading.url == nil else { return false }
            return seen.insert(reading.id).inserted
        }
        guard !global.isEmpty else { return nil }
        let active = global.filter { reading in
            reading.status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "active" && !reading.stalled
        }
        let selected = active.isEmpty ? global : active

        func directionSpeed(uploading: Bool) -> Double? {
            let speeds = selected.compactMap { reading -> Double? in
                guard reading.uploading == uploading,
                      reading.status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "active",
                      !reading.stalled,
                      let speed = reading.bytesPerSecond,
                      speed.isFinite, speed > 0, speed < Double(Int64.max) else { return nil }
                return speed
            }
            guard !speeds.isEmpty else { return nil }
            return speeds.reduce(0) { partial, speed in
                min(Double(Int64.max) - partial, partial + speed)
            }
        }

        let uploadSpeed = directionSpeed(uploading: true)
        let downloadSpeed = directionSpeed(uploading: false)
        let completed = selected.reduce(Int64(0)) { partial, reading in
            partial + min(Int64.max - partial, max(0, reading.completed))
        }
        let total = selected.reduce(Int64(0)) { partial, reading in
            partial + min(Int64.max - partial, max(0, reading.total))
        }
        let counts = selected.compactMap(\.itemCount)
        self.uploadBytesPerSecond = uploadSpeed
        self.downloadBytesPerSecond = downloadSpeed
        self.completedBytes = completed
        self.totalBytes = total
        self.itemCount = counts.isEmpty ? nil : counts.reduce(0) { partial, count in
            partial + min(Int.max - partial, max(0, count))
        }
        if total > 0 {
            self.progressFraction = min(max(Double(completed) / Double(total), 0), 1)
        } else {
            self.progressFraction = nil
        }
        let first = selected.first
        self.isUploading = uploadSpeed != nil || (downloadSpeed == nil && first?.uploading == true)
        self.isDownloading = downloadSpeed != nil || (uploadSpeed == nil && first?.uploading == false)
    }
}

internal enum TransferDirection: String, Sendable, Equatable {
    case upload
    case download

    var uploading: Bool {
        self == .upload
    }
}

internal struct TransferKey: Hashable, Sendable {
    var url: URL?
    var uploading: Bool

    init(url: URL?, uploading: Bool) {
        self.url = url?.standardizedFileURL
        self.uploading = uploading
    }
}

internal struct ObservedResourceState: Equatable, Sendable {
    var isUbiquitous = false
    var isUploading = false
    var isDownloading = false
    var isUploaded: Bool?
    var downloadIsCurrent = false
    var downloadIsDownloaded = false
    var downloadNotDownloaded = false
    var downloadRequested = false
    var uploadExcluded = false
    var uploadError = false
    var downloadError = false
    var total: Int64 = 0
}

internal enum ObservedTransferState: Equatable, Sendable {
    case active
    case waiting
    case completed
    case error
}

internal struct ObservedTransferOutcome: Equatable, Sendable {
    var direction: TransferDirection
    var state: ObservedTransferState
}

internal enum TransferClassification {
    static func operationKindString(_ value: Any?) -> String? {
        if let string = value as? String {
            return string
        }
        if let kind = value as? Progress.FileOperationKind {
            return kind.rawValue
        }
        return nil
    }

    static func direction(
        operationKind: Any?,
        uploadingHint: Bool = false,
        downloadingHint: Bool = false,
        uploadError: Bool = false,
        downloadError: Bool = false
    ) -> TransferDirection? {
        if let rawKind = operationKindString(operationKind) {
            let normalized = rawKind.lowercased()
            if normalized.contains("upload") {
                return .upload
            }
            if normalized.contains("download") || normalized.contains("receiv") {
                return .download
            }
        }
        if uploadError != downloadError {
            return uploadError ? .upload : .download
        }
        if uploadingHint != downloadingHint {
            return uploadingHint ? .upload : .download
        }
        return nil
    }

    static func identifier(for key: TransferKey) -> String {
        if let url = key.url?.standardizedFileURL {
            return "file:\(key.uploading ? "upload" : "download"):\(url.path)"
        }
        return key.uploading ? "global:upload" : "global:download"
    }

    static func identifier(url: URL?, uploading: Bool) -> String {
        identifier(for: TransferKey(url: url, uploading: uploading))
    }

    static func isCompleted(completed: Int64, total: Int64, isFinished: Bool) -> Bool {
        isFinished || (total > 0 && completed >= total)
    }

    static func status(
        completed: Int64,
        total: Int64,
        isFinished: Bool,
        isCancelled: Bool,
        isPaused: Bool,
        hasError: Bool,
        waiting: Bool
    ) -> String {
        if hasError || isCancelled {
            return "error"
        }
        if isCompleted(completed: completed, total: total, isFinished: isFinished) {
            return "completed"
        }
        if isPaused || waiting {
            return "waiting"
        }
        return "active"
    }

    static func observedOutcome(
        values: ObservedResourceState,
        previousDirection: TransferDirection?
    ) -> ObservedTransferOutcome? {
        if values.uploadError && values.downloadError {
            return ObservedTransferOutcome(direction: previousDirection ?? .upload, state: .error)
        }
        if values.uploadError {
            return ObservedTransferOutcome(direction: .upload, state: .error)
        }
        if values.downloadError {
            return ObservedTransferOutcome(direction: .download, state: .error)
        }
        if values.isUploading && values.isDownloading {
            return ObservedTransferOutcome(direction: previousDirection ?? .upload, state: .active)
        }
        if values.isUploading {
            return ObservedTransferOutcome(direction: .upload, state: .active)
        }
        if values.isDownloading {
            return ObservedTransferOutcome(direction: .download, state: .active)
        }
        guard values.isUbiquitous else { return nil }
        if let previousDirection {
            switch previousDirection {
            case .upload:
                if values.isUploaded == true {
                    return ObservedTransferOutcome(direction: .upload, state: .completed)
                }
                if !values.uploadExcluded && values.isUploaded == false {
                    return ObservedTransferOutcome(direction: .upload, state: .waiting)
                }
            case .download:
                if values.downloadRequested && values.downloadNotDownloaded {
                    return ObservedTransferOutcome(direction: .download, state: .waiting)
                }
                if !values.downloadRequested && (values.downloadIsCurrent || values.downloadIsDownloaded) {
                    return ObservedTransferOutcome(direction: .download, state: .completed)
                }
            }
        }
        if values.isUploaded == false && !values.uploadExcluded {
            return ObservedTransferOutcome(direction: .upload, state: .waiting)
        }
        if values.downloadRequested && values.downloadNotDownloaded {
            return ObservedTransferOutcome(direction: .download, state: .waiting)
        }
        return nil
    }
}

internal struct TransferReadingCandidate: Equatable, Sendable {
    var reading: TransferReading
    var updatedAt: TimeInterval
}

internal enum TransferReadingReducer {
    static func deduplicate(_ candidates: [TransferReadingCandidate]) -> [TransferReading] {
        var selected: [TransferKey: TransferReadingCandidate] = [:]
        for candidate in candidates {
            var normalized = candidate
            let key = TransferKey(url: normalized.reading.url, uploading: normalized.reading.uploading)
            normalized.reading.url = key.url
            normalized.reading.id = TransferClassification.identifier(for: key)
            if let existing = selected[key] {
                if ranksHigher(normalized, than: existing) {
                    selected[key] = normalized
                }
            } else {
                selected[key] = normalized
            }
        }
        return sortedUniqueReadings(selected.values.map { candidate in
            candidate.reading
        })
    }

    static func sortedUniqueReadings(_ readings: [TransferReading]) -> [TransferReading] {
        readings.sorted(by: sortsBefore)
    }

    private static func ranksHigher(
        _ candidate: TransferReadingCandidate,
        than existing: TransferReadingCandidate
    ) -> Bool {
        if candidate.updatedAt != existing.updatedAt {
            return candidate.updatedAt > existing.updatedAt
        }
        let candidateRank = selectionRank(candidate.reading.status)
        let existingRank = selectionRank(existing.reading.status)
        if candidateRank != existingRank {
            return candidateRank > existingRank
        }
        if candidate.reading.completed != existing.reading.completed {
            return candidate.reading.completed > existing.reading.completed
        }
        if candidate.reading.total != existing.reading.total {
            return candidate.reading.total > existing.reading.total
        }
        return candidate.reading.id < existing.reading.id
    }

    private static func selectionRank(_ status: String) -> Int {
        switch status {
        case "error":
            return 4
        case "completed":
            return 3
        case "waiting":
            return 2
        case "active":
            return 1
        default:
            return 0
        }
    }

    private static func sortsBefore(
        _ left: TransferReading,
        _ right: TransferReading
    ) -> Bool {
        let leftRank = displayRank(left.status)
        let rightRank = displayRank(right.status)
        if leftRank != rightRank {
            return leftRank < rightRank
        }
        if (left.url == nil) != (right.url == nil) {
            return left.url == nil
        }
        if left.uploading != right.uploading {
            return left.uploading
        }
        return left.id < right.id
    }

    private static func displayRank(_ status: String) -> Int {
        switch status {
        case "active":
            return 0
        case "waiting":
            return 1
        case "error":
            return 2
        case "completed":
            return 3
        default:
            return 4
        }
    }
}

internal struct TransferRateTracker: Sendable {
    private struct Sample: Sendable {
        var completed: Int64
        var timestamp: TimeInterval
    }

    static let sampleWindow: TimeInterval = 5
    static let freshnessInterval: TimeInterval = 10
    static let minimumElapsed: TimeInterval = 0.2
    static let maximumSamples = 12

    private var samples: [Sample] = []
    private var smoothedRate: Double?
    private var lastReportedRate: Double?
    private var lastActivity: TimeInterval?

    init(startedAt: TimeInterval? = nil) {
        self.lastActivity = startedAt
    }

    var lastActivityTime: TimeInterval? {
        lastActivity
    }

    mutating func record(
        completed: Int64,
        at timestamp: TimeInterval,
        reportedThroughput: Double?,
        activity: Bool = true
    ) -> Double? {
        let sanitizedReported = sanitize(reportedThroughput)
        if let sanitizedReported {
            lastReportedRate = sanitizedReported
        }
        if activity {
            lastActivity = timestamp
        }
        let normalizedCompleted = max(0, completed)
        if let currentSample = samples.last, normalizedCompleted < currentSample.completed {
            samples.removeAll(keepingCapacity: true)
            smoothedRate = nil
            lastReportedRate = sanitizedReported
        }
        guard let previousSample = samples.last else {
            samples.append(Sample(completed: normalizedCompleted, timestamp: timestamp))
            if smoothedRate == nil {
                smoothedRate = sanitizedReported
            }
            return currentRate(at: timestamp)
        }
        if normalizedCompleted > previousSample.completed {
            let elapsed = timestamp - previousSample.timestamp
            if elapsed >= Self.minimumElapsed {
                samples.append(Sample(completed: normalizedCompleted, timestamp: timestamp))
                if samples.count > Self.maximumSamples {
                    samples.removeFirst(samples.count - Self.maximumSamples)
                }
                while samples.count > 2, let oldest = samples.first, timestamp - oldest.timestamp > Self.sampleWindow {
                    samples.removeFirst()
                }
                if let oldest = samples.first {
                    let windowElapsed = timestamp - oldest.timestamp
                    if windowElapsed > 0 {
                        let byteDelta = Double(normalizedCompleted - oldest.completed)
                        let instantRate = max(0, byteDelta / windowElapsed)
                        if let previousRate = smoothedRate {
                            smoothedRate = previousRate * 0.65 + instantRate * 0.35
                        } else {
                            smoothedRate = instantRate
                        }
                    }
                }
            }
        }
        if smoothedRate == nil {
            smoothedRate = sanitizedReported
        }
        return currentRate(at: timestamp)
    }

    func currentRate(at timestamp: TimeInterval) -> Double? {
        guard let lastActivity else {
            return smoothedRate
        }
        if timestamp - lastActivity > Self.freshnessInterval {
            return 0
        }
        return smoothedRate ?? lastReportedRate
    }

    func isStalled(at timestamp: TimeInterval, stallInterval: TimeInterval) -> Bool {
        guard let lastActivity else {
            return false
        }
        return timestamp - lastActivity >= stallInterval
    }

    private func sanitize(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else {
            return nil
        }
        return value
    }
}

internal struct ProgressSnapshot: Equatable, Sendable {
    var operationKind: String?
    var fileURL: URL?
    var completedUnitCount: Int64
    var totalUnitCount: Int64
    var fileCompletedCount: Int?
    var fileTotalCount: Int?
    var throughput: Double?
    var isFinished: Bool
    var isCancelled: Bool
    var isPaused: Bool
    var isOld: Bool

    init(progress: Progress) {
        let userInfo = progress.userInfo
        let directKind = progress.fileOperationKind?.rawValue
        let infoKind = TransferClassification.operationKindString(userInfo[.fileOperationKindKey])
        self.operationKind = directKind?.isEmpty == false ? directKind : infoKind
        self.fileURL = progress.fileURL ?? Self.url(from: userInfo[.fileURLKey])
        self.completedUnitCount = max(0, progress.completedUnitCount)
        self.totalUnitCount = max(0, progress.totalUnitCount)
        self.fileCompletedCount = progress.fileCompletedCount ?? Self.integer(from: userInfo[.fileCompletedCountKey]).map { count in
            Int(clamping: count)
        }
        self.fileTotalCount = progress.fileTotalCount ?? Self.integer(from: userInfo[.fileTotalCountKey]).map { count in
            Int(clamping: count)
        }
        if let throughput = progress.throughput, throughput > 0 {
            self.throughput = Double(throughput)
        } else {
            self.throughput = Self.double(from: userInfo[.throughputKey])
        }
        self.isFinished = progress.isFinished
        self.isCancelled = progress.isCancelled
        self.isPaused = progress.isPaused
        self.isOld = progress.isOld
    }

    private static func url(from value: Any?) -> URL? {
        if let url = value as? URL {
            return url
        }
        if let url = value as? NSURL {
            return url as URL
        }
        return nil
    }

    private static func integer(from value: Any?) -> Int64? {
        if let number = value as? NSNumber {
            return number.int64Value
        }
        if let value = value as? Int64 {
            return value
        }
        if let value = value as? Int {
            return Int64(value)
        }
        return nil
    }

    private static func double(from value: Any?) -> Double? {
        if let number = value as? NSNumber {
            let converted = number.doubleValue
            return converted.isFinite && converted > 0 ? converted : nil
        }
        if let value = value as? Double {
            return value.isFinite && value > 0 ? value : nil
        }
        if let value = value as? Int {
            return Double(value)
        }
        return nil
    }
}

internal struct ObservedFingerprint: Equatable, Sendable {
    var modificationDate: Date?
    var creationDate: Date?
    var fileSize: Int64
    var lastSeenAt: Date

    func sameContent(as other: ObservedFingerprint) -> Bool {
        modificationDate == other.modificationDate
            && creationDate == other.creationDate
            && fileSize == other.fileSize
    }
}

internal struct ScannedTransferFile: Equatable, Sendable {
    var url: URL
    var direction: TransferDirection
    var state: ObservedTransferState
    var total: Int64
    var fingerprint: ObservedFingerprint
}

internal struct TransferScanRequest: Sendable {
    var roots: [URL]
    var tracked: [String: TransferDirection]
    var knownFingerprints: [String: ObservedFingerprint]
    var now: Date
    var projects: [URL: String]? = nil
}

internal struct TransferScanResult: Sendable {
    var files: [ScannedTransferFile]
    var fingerprints: [String: ObservedFingerprint]
    var missingTrackedPaths: [String]
    var traversalWasTruncated: Bool
}

internal enum TransferFileScanner {
    static let maximumRoots = 24
    static let maximumVisitedEntries = 2048
    static let maximumResultFiles = 256
    static let maximumTrackedFiles = 128
    static let maximumFingerprints = 4096
    static let recentWindow: TimeInterval = 48 * 60 * 60
    static let maximumDuration: TimeInterval = 1

    private struct InspectedFile {
        var transfer: ScannedTransferFile?
        var fingerprint: ObservedFingerprint
    }

    private static let basicResourceKeys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isPackageKey,
        .contentModificationDateKey,
        .creationDateKey,
        .fileSizeKey
    ]

    private static let detailResourceKeys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isPackageKey,
        .contentModificationDateKey,
        .creationDateKey,
        .fileSizeKey,
        .totalFileSizeKey,
        .isUbiquitousItemKey,
        .ubiquitousItemIsUploadingKey,
        .ubiquitousItemIsDownloadingKey,
        .ubiquitousItemIsUploadedKey,
        .ubiquitousItemDownloadingStatusKey,
        .ubiquitousItemDownloadRequestedKey,
        .ubiquitousItemUploadingErrorKey,
        .ubiquitousItemDownloadingErrorKey,
        .ubiquitousItemIsExcludedFromSyncKey
    ]

    static func authorizedRoots(_ urls: [URL]) -> [URL] {
        let candidates = urls.filter { url in
            url.isFileURL && url.standardizedFileURL.path != "/"
        }.map { url in
            url.standardizedFileURL
        }
        let sorted = candidates.sorted { left, right in
            let leftDepth = left.pathComponents.count
            let rightDepth = right.pathComponents.count
            if leftDepth != rightDepth {
                return leftDepth < rightDepth
            }
            if left.path.count != right.path.count {
                return left.path.count < right.path.count
            }
            return left.path < right.path
        }
        var selected: [URL] = []
        for candidate in sorted {
            let isDuplicate = selected.contains { existing in
                candidate.path == existing.path || isDescendant(candidate, of: existing)
            }
            if !isDuplicate {
                selected.append(candidate)
            }
            if selected.count >= maximumRoots {
                break
            }
        }
        return selected
    }

    static func suppliedTargets(_ urls: [URL]) -> [URL] {
        var seenPaths = Set<String>()
        var selected: [URL] = []
        for url in urls {
            guard url.isFileURL else {
                continue
            }
            let standardized = url.standardizedFileURL
            guard standardized.path != "/", seenPaths.insert(standardized.path).inserted else {
                continue
            }
            selected.append(standardized)
            if selected.count >= maximumRoots {
                break
            }
        }
        return selected
    }

    static func allows(_ file: URL, in projects: [URL: String]) -> Bool {
        guard file.isFileURL, !file.hasDirectoryPath else { return false }
        return projects.keys.contains { root in
            guard Containment.child(file, of: root) else { return false }
            return !file.pathComponents.dropFirst(root.pathComponents.count).contains { component in
                CloudSafetyEngine.isSensitiveName(component) || CloudSafetyEngine.isPackageName(component)
            }
        }
    }

    static func scan(_ request: TransferScanRequest) -> TransferScanResult {
        let valid = request.projects?.filter { root, identity in
            (try? CloudSafety.identity(root)) == identity && root.resolvingSymlinksInPath().path == root.path
        }
        func permitted(_ file: URL) -> Bool {
            guard let valid else { return true }
            guard allows(file, in: valid), file.resolvingSymlinksInPath().path == file.path else { return false }
            return (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        let roots = suppliedTargets(request.roots).filter(permitted)
        let cutoff = request.now.addingTimeInterval(-recentWindow)
        let startedAt = ProcessInfo.processInfo.systemUptime
        var fingerprints = request.knownFingerprints
        var inspectedPaths = Set<String>()
        var candidates: [ScannedTransferFile] = []
        var missingTrackedPaths: [String] = []

        let trackedEntries = request.tracked.sorted { left, right in
            left.key < right.key
        }
        for entry in trackedEntries.prefix(maximumTrackedFiles) {
            let normalizedPath = URL(fileURLWithPath: entry.key).standardizedFileURL.path
            inspectedPaths.insert(normalizedPath)
            let trackedURL = URL(fileURLWithPath: normalizedPath)
            guard permitted(trackedURL) else {
                missingTrackedPaths.append(normalizedPath)
                continue
            }
            if let inspected = inspectFile(
                at: trackedURL,
                previousDirection: entry.value,
                now: request.now
            ) {
                fingerprints[normalizedPath] = inspected.fingerprint
                if let transfer = inspected.transfer {
                    candidates.append(transfer)
                }
            } else {
                missingTrackedPaths.append(normalizedPath)
            }
        }

        var processedTargets = Set<String>()
        for root in roots {
            guard let rootValues = try? root.resourceValues(forKeys: basicResourceKeys),
                  rootValues.isRegularFile == true,
                  rootValues.isSymbolicLink != true,
                  rootValues.isPackage != true else {
                continue
            }
            let rootPath = root.standardizedFileURL.path
            processedTargets.insert(rootPath)
            if request.tracked[rootPath] != nil, inspectedPaths.contains(rootPath) {
                continue
            }
            let previousDirection = request.tracked[rootPath]
            if let inspected = inspectFile(
                at: root,
                previousDirection: previousDirection,
                now: request.now
            ) {
                inspectedPaths.insert(rootPath)
                fingerprints[rootPath] = inspected.fingerprint
                if let transfer = inspected.transfer {
                    candidates.append(transfer)
                }
            }
        }

        var visitedCount = 0
        var traversalWasTruncated = false
        var processedDirectories: [URL] = []
        rootLoop: for root in roots {
            let rootPath = root.standardizedFileURL.path
            if processedTargets.contains(rootPath) {
                continue
            }
            if let rootValues = try? root.resourceValues(forKeys: basicResourceKeys) {
                if rootValues.isSymbolicLink == true || rootValues.isPackage == true {
                    continue
                }
                if rootValues.isRegularFile == true {
                    continue
                }
                if rootValues.isDirectory == true {
                    let isCovered = processedDirectories.contains { existing in
                        rootPath == existing.path || isDescendant(root, of: existing)
                    }
                    if isCovered {
                        continue
                    }
                    processedDirectories.append(root.standardizedFileURL)
                }
            }
            if valid != nil { continue }
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: Array(basicResourceKeys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else {
                traversalWasTruncated = true
                continue
            }
            while let entry = enumerator.nextObject() as? URL {
                if visitedCount >= maximumVisitedEntries {
                    traversalWasTruncated = true
                    break rootLoop
                }
                visitedCount += 1
                if visitedCount % 64 == 0,
                   ProcessInfo.processInfo.systemUptime - startedAt >= maximumDuration {
                    traversalWasTruncated = true
                    break rootLoop
                }
                let standardizedEntry = entry.standardizedFileURL
                guard standardizedEntry.path == root.standardizedFileURL.path
                    || isDescendant(standardizedEntry, of: root.standardizedFileURL) else {
                    continue
                }
                let entryPath = standardizedEntry.path
                guard !inspectedPaths.contains(entryPath),
                      let basicValues = try? standardizedEntry.resourceValues(forKeys: basicResourceKeys) else {
                    continue
                }
                guard basicValues.isRegularFile == true,
                      basicValues.isSymbolicLink != true,
                      basicValues.isPackage != true else {
                    continue
                }
                guard isRecent(
                    modificationDate: basicValues.contentModificationDate,
                    creationDate: basicValues.creationDate,
                    cutoff: cutoff
                ) else {
                    continue
                }
                let probe = ObservedFingerprint(
                    modificationDate: basicValues.contentModificationDate,
                    creationDate: basicValues.creationDate,
                    fileSize: Int64(max(0, basicValues.fileSize ?? 0)),
                    lastSeenAt: request.now
                )
                if let cached = request.knownFingerprints[entryPath], cached.sameContent(as: probe) {
                    continue
                }
                guard let inspected = inspectFile(
                    at: standardizedEntry,
                    previousDirection: nil,
                    now: request.now
                ) else {
                    continue
                }
                inspectedPaths.insert(entryPath)
                fingerprints[entryPath] = inspected.fingerprint
                if let transfer = inspected.transfer {
                    candidates.append(transfer)
                }
            }
        }

        candidates.sort { left, right in
            let leftPriority = statePriority(left.state)
            let rightPriority = statePriority(right.state)
            if leftPriority != rightPriority {
                return leftPriority < rightPriority
            }
            let leftDate = left.fingerprint.modificationDate ?? Date.distantPast
            let rightDate = right.fingerprint.modificationDate ?? Date.distantPast
            if leftDate != rightDate {
                return leftDate > rightDate
            }
            return left.url.path < right.url.path
        }
        if candidates.count > maximumResultFiles {
            candidates = Array(candidates.prefix(maximumResultFiles))
            traversalWasTruncated = true
        }
        return TransferScanResult(
            files: candidates,
            fingerprints: limitedFingerprints(fingerprints),
            missingTrackedPaths: missingTrackedPaths.sorted(),
            traversalWasTruncated: traversalWasTruncated
        )
    }

    private static func inspectFile(
        at url: URL,
        previousDirection: TransferDirection?,
        now: Date
    ) -> InspectedFile? {
        guard let values = try? url.resourceValues(forKeys: detailResourceKeys) else {
            return nil
        }
        guard values.isRegularFile == true,
              values.isSymbolicLink != true,
              values.isPackage != true else {
            return nil
        }
        let fileSize = Int64(max(0, values.fileSize ?? values.totalFileSize ?? 0))
        let fingerprint = ObservedFingerprint(
            modificationDate: values.contentModificationDate,
            creationDate: values.creationDate,
            fileSize: fileSize,
            lastSeenAt: now
        )
        let downloadingStatus = values.ubiquitousItemDownloadingStatus
        let resourceState = ObservedResourceState(
            isUbiquitous: values.isUbiquitousItem == true,
            isUploading: values.ubiquitousItemIsUploading == true,
            isDownloading: values.ubiquitousItemIsDownloading == true,
            isUploaded: values.ubiquitousItemIsUploaded,
            downloadIsCurrent: downloadingStatus == .current,
            downloadIsDownloaded: downloadingStatus == .downloaded,
            downloadNotDownloaded: downloadingStatus == .notDownloaded,
            downloadRequested: values.ubiquitousItemDownloadRequested == true,
            uploadExcluded: values.ubiquitousItemIsExcludedFromSync == true,
            uploadError: values.ubiquitousItemUploadingError != nil,
            downloadError: values.ubiquitousItemDownloadingError != nil,
            total: fileSize
        )
        guard let outcome = TransferClassification.observedOutcome(
            values: resourceState,
            previousDirection: previousDirection
        ) else {
            return InspectedFile(transfer: nil, fingerprint: fingerprint)
        }
        let transfer = ScannedTransferFile(
            url: url.standardizedFileURL,
            direction: outcome.direction,
            state: outcome.state,
            total: fileSize,
            fingerprint: fingerprint
        )
        return InspectedFile(transfer: transfer, fingerprint: fingerprint)
    }

    private static func isRecent(
        modificationDate: Date?,
        creationDate: Date?,
        cutoff: Date
    ) -> Bool {
        if let modificationDate, modificationDate >= cutoff {
            return true
        }
        if let creationDate, creationDate >= cutoff {
            return true
        }
        return false
    }

    private static func isDescendant(_ candidate: URL, of root: URL) -> Bool {
        let rootComponents = root.standardizedFileURL.pathComponents
        let candidateComponents = candidate.standardizedFileURL.pathComponents
        return candidateComponents.count > rootComponents.count
            && candidateComponents.starts(with: rootComponents)
    }

    private static func statePriority(_ state: ObservedTransferState) -> Int {
        switch state {
        case .error:
            return 0
        case .active:
            return 1
        case .waiting:
            return 2
        case .completed:
            return 3
        }
    }

    private static func limitedFingerprints(
        _ fingerprints: [String: ObservedFingerprint]
    ) -> [String: ObservedFingerprint] {
        guard fingerprints.count > maximumFingerprints else {
            return fingerprints
        }
        let keptPaths = Set(
            fingerprints.sorted { left, right in
                if left.value.lastSeenAt != right.value.lastSeenAt {
                    return left.value.lastSeenAt > right.value.lastSeenAt
                }
                return left.key < right.key
            }
            .prefix(maximumFingerprints)
            .map { entry in
                entry.key
            }
        )
        return fingerprints.filter { entry in
            keptPaths.contains(entry.key)
        }
    }
}

private final class WeakReference<Value: AnyObject>: @unchecked Sendable {
    weak var value: Value?

    init(_ value: Value) {
        self.value = value
    }
}

private final class ProgressLifecycle: @unchecked Sendable {
    private let lock = NSLock()
    private var ended = false

    var hasEnded: Bool {
        lock.lock()
        let current = ended
        lock.unlock()
        return current
    }

    func markEnded() {
        lock.lock()
        ended = true
        lock.unlock()
    }
}

final class ProgressRelay: @unchecked Sendable {
    private let lock = NSLock()
    private let minimumInterval: TimeInterval
    private let delivery: @MainActor @Sendable (ProgressSnapshot) -> Void
    private var pendingSnapshot: ProgressSnapshot?
    private var deliveryScheduled = false
    private var lastDeliveryTime: TimeInterval = -Double.infinity

    init(
        minimumInterval: TimeInterval,
        delivery: @escaping @MainActor @Sendable (ProgressSnapshot) -> Void
    ) {
        self.minimumInterval = minimumInterval
        self.delivery = delivery
    }

    func submit(_ snapshot: ProgressSnapshot) {
        lock.lock()
        if deliveryScheduled {
            pendingSnapshot = snapshot
            lock.unlock()
            return
        }
        pendingSnapshot = snapshot
        deliveryScheduled = true
        let now = ProcessInfo.processInfo.systemUptime
        let delay = max(0, minimumInterval - (now - lastDeliveryTime))
        lock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            Task { @MainActor in
                self?.deliverPending()
            }
        }
    }

    @MainActor
    private func deliverPending() {
        lock.lock()
        let snapshot = pendingSnapshot
        pendingSnapshot = nil
        deliveryScheduled = false
        lastDeliveryTime = ProcessInfo.processInfo.systemUptime
        lock.unlock()
        if let snapshot {
            delivery(snapshot)
        }
    }
}

private struct MonitoringRow: Equatable {
    let identifier: String
    var key: TransferKey
    var completed: Int64
    var total: Int64
    var itemCount: Int?
    var bytesPerSecond: Double?
    var stalled: Bool
    var status: String
    var updatedAt: TimeInterval
    var lastMovementAt: TimeInterval
    var observedDirection: TransferDirection?
    var observedFingerprint: ObservedFingerprint?
    var lastObservedAt: TimeInterval?
    var waiting: Bool
    var observedErrorAt: TimeInterval?
    var retireAt: TimeInterval?

    init(key: TransferKey, now: TimeInterval) {
        self.identifier = TransferClassification.identifier(for: key)
        self.key = key
        self.completed = 0
        self.total = 0
        self.itemCount = nil
        self.bytesPerSecond = nil
        self.stalled = false
        self.status = "active"
        self.updatedAt = now
        self.lastMovementAt = now
        self.observedDirection = nil
        self.observedFingerprint = nil
        self.lastObservedAt = nil
        self.waiting = false
        self.observedErrorAt = nil
        self.retireAt = nil
    }

    var reading: TransferReading {
        TransferReading(
            id: identifier,
            url: key.url,
            uploading: key.uploading,
            completed: completed,
            total: total,
            itemCount: itemCount,
            bytesPerSecond: bytesPerSecond,
            stalled: stalled,
            status: status
        )
    }
}

private final class ProgressEntry {
    let sourceID: ObjectIdentifier
    let key: TransferKey
    var snapshot: ProgressSnapshot
    var tracker: TransferRateTracker
    var lastSnapshotAt: TimeInterval
    var lastMovementAt: TimeInterval
    var relay: ProgressRelay?
    var observations: [NSKeyValueObservation] = []

    init(
        sourceID: ObjectIdentifier,
        key: TransferKey,
        snapshot: ProgressSnapshot,
        tracker: TransferRateTracker,
        now: TimeInterval
    ) {
        self.sourceID = sourceID
        self.key = key
        self.snapshot = snapshot
        self.tracker = tracker
        self.lastSnapshotAt = now
        self.lastMovementAt = now
    }
}

@MainActor
public final class TransferMonitor: ObservableObject {
    @Published public private(set) var readings: [TransferReading]

    private static let cloudRootURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library", isDirectory: true)
        .appendingPathComponent("Mobile Documents", isDirectory: true)
    private static let stallInterval: TimeInterval = 180
    private static let successRetention: TimeInterval = 8
    private static let errorRetention: TimeInterval = 20
    private static let unresolvedRetention: TimeInterval = 6
    private static let observedStaleInterval: TimeInterval = 45
    private static let staleSourceInterval: TimeInterval = 600
    private static let trackedRefreshInterval: TimeInterval = 5
    private static let progressCoalescingInterval: TimeInterval = 0.25

    private let scanQueue = DispatchQueue(label: "io.github.puerjjj.CloudOmit.transfer-scan", qos: .utility)
    private let refreshQueue = DispatchQueue(label: "io.github.puerjjj.CloudOmit.transfer-refresh", qos: .utility)
    private var subscriberToken: Any?
    private var refreshTimer: DispatchSourceTimer?
    private var isRunning = false
    private var projects: [URL: String] = [:]
    private var hasMonitoringActivity = false
    private var runtimeGeneration = 0
    private var scanEpoch = 0
    private var scanInFlight = false
    private var pendingRoots: [URL] = []
    private var observedFingerprints: [String: ObservedFingerprint] = [:]
    private var progressEntries: [ObjectIdentifier: ProgressEntry] = [:]
    private var progressSourcesByKey: [TransferKey: Set<ObjectIdentifier>] = [:]
    private var readingsDirty = false
    private var rowStates: [TransferKey: MonitoringRow] = [:] {
        didSet {
            readingsDirty = true
        }
    }
    private var lastTrackedScanUptime: TimeInterval = 0

    public init(readings: [TransferReading] = []) {
        self.readings = readings
        self.readingsDirty = !readings.isEmpty
    }

    public var readingChanges: AnyPublisher<[TransferReading], Never> {
        $readings.eraseToAnyPublisher()
    }

    deinit {
        refreshTimer?.cancel()
        if let subscriberToken {
            Progress.removeSubscriber(subscriberToken)
        }
    }

    public func start(projects: [Project] = []) {
        guard !isRunning else {
            return
        }
        self.projects = Dictionary(projects.map { ($0.url, $0.id) }, uniquingKeysWith: { first, _ in first })
        isRunning = true
        hasMonitoringActivity = true
        runtimeGeneration &+= 1
        let generation = runtimeGeneration
        startRefreshTimer(generation: generation)
        let weakMonitor = WeakReference(self)
        let cloudRoot = Self.cloudRootURL
        subscriberToken = Progress.addSubscriber(
            forFileURL: cloudRoot,
            withPublishingHandler: { progress in
                let sourceID = ObjectIdentifier(progress)
                let lifecycle = ProgressLifecycle()
                Task { @MainActor in
                    guard !lifecycle.hasEnded else {
                        return
                    }
                    weakMonitor.value?.attachPublishedProgress(
                        progress,
                        sourceID: sourceID,
                        generation: generation
                    )
                }
                return {
                    lifecycle.markEnded()
                    Task { @MainActor in
                        weakMonitor.value?.handleProgressUnpublished(
                            sourceID: sourceID,
                            generation: generation
                        )
                    }
                }
            }
        )
    }

    public func observe(_ urls: [URL]) {
        guard isRunning, !urls.isEmpty, pendingRoots.count < TransferFileScanner.maximumRoots else { return }
        // Collect a bounded sample between timer ticks. Never start a metadata
        // query per FSEvent, or recheck all tracked files for each change.
        let limit = TransferFileScanner.maximumRoots
        var seen = Set(pendingRoots.map(\.path))
        for url in urls.reversed() {
            if pendingRoots.count == limit { break }
            guard seen.insert(url.path).inserted, TransferFileScanner.allows(url, in: projects) else { continue }
            pendingRoots.append(url)
        }
    }

    public func stop() {
        isRunning = false
        projects.removeAll()
        let clearPresentedReadings = hasMonitoringActivity
        hasMonitoringActivity = false
        runtimeGeneration &+= 1
        scanEpoch &+= 1
        scanInFlight = false
        pendingRoots = []
        lastTrackedScanUptime = 0
        observedFingerprints.removeAll()
        refreshTimer?.cancel()
        refreshTimer = nil
        let sourceIDs = Array(progressEntries.keys)
        for sourceID in sourceIDs {
            invalidateProgressEntry(sourceID)
        }
        progressSourcesByKey.removeAll(keepingCapacity: true)
        rowStates.removeAll()
        readingsDirty = false
        if clearPresentedReadings && !readings.isEmpty {
            readings = []
        }
        let token = subscriberToken
        subscriberToken = nil
        if let token {
            Progress.removeSubscriber(token)
        }
    }

    private func startRefreshTimer(generation: Int) {
        refreshTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: refreshQueue)
        timer.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(150))
        let weakMonitor = WeakReference(self)
        timer.setEventHandler {
            Task { @MainActor in
                weakMonitor.value?.refresh(generation: generation)
            }
        }
        refreshTimer = timer
        timer.resume()
    }

    private func attachPublishedProgress(
        _ progress: Progress,
        sourceID: ObjectIdentifier,
        generation: Int
    ) {
        guard isRunning, generation == runtimeGeneration else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let snapshot = ProgressSnapshot(progress: progress)
        if progressEntries[sourceID] != nil {
            receiveProgressSnapshot(snapshot, sourceID: sourceID, generation: generation)
            return
        }
        if snapshot.isOld && snapshot.isFinished {
            return
        }
        let cloudRoot = Self.cloudRootURL
        let rawURL = snapshot.fileURL?.standardizedFileURL
        var fileURL: URL?
        if let rawURL {
            guard rawURL.isFileURL else {
                return
            }
            if rawURL.path != cloudRoot.standardizedFileURL.path {
                guard Self.isContained(rawURL, in: cloudRoot), TransferFileScanner.allows(rawURL, in: projects) else {
                    return
                }
                fileURL = rawURL
            }
        }
        let uploadKey = TransferKey(url: fileURL, uploading: true)
        let downloadKey = TransferKey(url: fileURL, uploading: false)
        let uploadHint = fileURL != nil && rowStates[uploadKey]?.observedDirection == .upload
        let downloadHint = fileURL != nil && rowStates[downloadKey]?.observedDirection == .download
        var direction = TransferClassification.direction(
            operationKind: snapshot.operationKind,
            uploadingHint: uploadHint,
            downloadingHint: downloadHint
        )
        if direction == nil, fileURL != nil {
            if let uploadRow = rowStates[uploadKey], uploadRow.lastObservedAt == nil,
               uploadRow.status == "active" || uploadRow.status == "waiting" {
                direction = .upload
            } else if let downloadRow = rowStates[downloadKey], downloadRow.lastObservedAt == nil,
                      downloadRow.status == "active" || downloadRow.status == "waiting" {
                direction = .download
            }
        }
        guard let direction else {
            return
        }
        let key = TransferKey(url: fileURL, uploading: direction.uploading)
        var tracker = TransferRateTracker(startedAt: now)
        _ = tracker.record(
            completed: snapshot.completedUnitCount,
            at: now,
            reportedThroughput: snapshot.throughput,
            activity: true
        )
        let entry = ProgressEntry(
            sourceID: sourceID,
            key: key,
            snapshot: snapshot,
            tracker: tracker,
            now: now
        )
        progressEntries[sourceID] = entry
        progressSourcesByKey[key, default: []].insert(sourceID)
        let weakMonitor = WeakReference(self)
        let relay = ProgressRelay(minimumInterval: Self.progressCoalescingInterval) { delivered in
            weakMonitor.value?.receiveProgressSnapshot(
                delivered,
                sourceID: sourceID,
                generation: generation
            )
        }
        entry.relay = relay
        entry.observations = Self.makeProgressObservations(for: progress, relay: relay)
        if snapshot.isCancelled || TransferClassification.isCompleted(
            completed: snapshot.completedUnitCount,
            total: snapshot.totalUnitCount,
            isFinished: snapshot.isFinished
        ) {
            finishProgressEntry(entry, at: now)
        } else {
            renderProgressRow(for: key, now: now)
        }
        publishReadings()
    }

    private static func makeProgressObservations(
        for progress: Progress,
        relay: ProgressRelay
    ) -> [NSKeyValueObservation] {
        [
            progress.observe(\.completedUnitCount, options: [.new]) { [weak relay] observed, _ in
                relay?.submit(ProgressSnapshot(progress: observed))
            },
            progress.observe(\.totalUnitCount, options: [.new]) { [weak relay] observed, _ in
                relay?.submit(ProgressSnapshot(progress: observed))
            },
            progress.observe(\.isFinished, options: [.new]) { [weak relay] observed, _ in
                relay?.submit(ProgressSnapshot(progress: observed))
            },
            progress.observe(\.isCancelled, options: [.new]) { [weak relay] observed, _ in
                relay?.submit(ProgressSnapshot(progress: observed))
            },
            progress.observe(\.isPaused, options: [.new]) { [weak relay] observed, _ in
                relay?.submit(ProgressSnapshot(progress: observed))
            },
            progress.observe(\.fractionCompleted, options: [.new]) { [weak relay] observed, _ in
                relay?.submit(ProgressSnapshot(progress: observed))
            }
        ]
    }

    private func receiveProgressSnapshot(
        _ snapshot: ProgressSnapshot,
        sourceID: ObjectIdentifier,
        generation: Int
    ) {
        guard isRunning, generation == runtimeGeneration,
              let entry = progressEntries[sourceID] else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let previous = entry.snapshot
        let moved = snapshot.completedUnitCount != previous.completedUnitCount
            || snapshot.fileCompletedCount != previous.fileCompletedCount
            || snapshot.operationKind != previous.operationKind
        entry.snapshot = snapshot
        entry.lastSnapshotAt = now
        if moved {
            entry.lastMovementAt = now
        }
        _ = entry.tracker.record(
            completed: snapshot.completedUnitCount,
            at: now,
            reportedThroughput: snapshot.throughput,
            activity: moved
        )
        if snapshot.isCancelled || TransferClassification.isCompleted(
            completed: snapshot.completedUnitCount,
            total: snapshot.totalUnitCount,
            isFinished: snapshot.isFinished
        ) {
            finishProgressEntry(entry, at: now)
        } else {
            renderProgressRow(for: entry.key, now: now)
        }
        publishReadings()
    }

    private func finishProgressEntry(_ entry: ProgressEntry, at now: TimeInterval) {
        let snapshot = entry.snapshot
        let cancelled = snapshot.isCancelled
        detachAllProgressSources(for: entry.key)
        var row = rowStates[entry.key] ?? MonitoringRow(key: entry.key, now: now)
        row.completed = max(0, snapshot.completedUnitCount)
        row.total = max(0, snapshot.totalUnitCount)
        if let itemCount = snapshot.fileTotalCount {
            row.itemCount = itemCount
        }
        row.bytesPerSecond = nil
        row.stalled = false
        row.waiting = false
        row.status = cancelled ? "error" : "completed"
        row.observedErrorAt = cancelled ? now : nil
        row.updatedAt = now
        row.lastMovementAt = now
        row.retireAt = now + (cancelled ? Self.errorRetention : Self.successRetention)
        rowStates[entry.key] = row
    }

    private func renderProgressRow(for key: TransferKey, now: TimeInterval) {
        guard let sourceIDs = progressSourcesByKey[key] else {
            return
        }
        var primary: ProgressEntry?
        for sourceID in sourceIDs {
            guard let entry = progressEntries[sourceID] else { continue }
            if let current = primary {
                if isPreferred(entry, over: current) {
                    primary = entry
                }
            } else {
                primary = entry
            }
        }
        guard let primary else {
            return
        }
        let snapshot = primary.snapshot
        let existing = rowStates[key]
        var row = existing ?? MonitoringRow(key: key, now: now)
        var total = max(0, snapshot.totalUnitCount)
        if total == 0,
           let fingerprint = row.observedFingerprint,
           row.observedDirection?.uploading == key.uploading {
            total = fingerprint.fileSize
        }
        row.completed = max(0, snapshot.completedUnitCount)
        row.total = total
        if let itemCount = snapshot.fileTotalCount {
            row.itemCount = itemCount
        }
        row.waiting = snapshot.isPaused
        row.lastMovementAt = primary.lastMovementAt
        let stalled = !snapshot.isPaused
            && primary.tracker.isStalled(at: now, stallInterval: Self.stallInterval)
        let observedErrorActive: Bool
        let errorExpiry: TimeInterval
        if let observedErrorAt = row.observedErrorAt, now - observedErrorAt < Self.errorRetention {
            observedErrorActive = true
            errorExpiry = observedErrorAt + Self.errorRetention
        } else {
            observedErrorActive = false
            errorExpiry = 0
            row.observedErrorAt = nil
        }
        if observedErrorActive {
            row.status = "error"
            row.stalled = false
            row.bytesPerSecond = nil
            row.retireAt = errorExpiry
        } else {
            row.retireAt = nil
            row.stalled = stalled
            row.bytesPerSecond = snapshot.isPaused ? nil : primary.tracker.currentRate(at: now)
            row.status = TransferClassification.status(
                completed: row.completed,
                total: row.total,
                isFinished: snapshot.isFinished,
                isCancelled: snapshot.isCancelled,
                isPaused: snapshot.isPaused,
                hasError: false,
                waiting: snapshot.isPaused
            )
        }
        if existing == nil || row != existing {
            row.updatedAt = now
            rowStates[key] = row
        }
    }

    private func isPreferred(_ candidate: ProgressEntry, over existing: ProgressEntry) -> Bool {
        if candidate.lastSnapshotAt != existing.lastSnapshotAt {
            return candidate.lastSnapshotAt > existing.lastSnapshotAt
        }
        if candidate.snapshot.totalUnitCount != existing.snapshot.totalUnitCount {
            return candidate.snapshot.totalUnitCount > existing.snapshot.totalUnitCount
        }
        if candidate.snapshot.completedUnitCount != existing.snapshot.completedUnitCount {
            return candidate.snapshot.completedUnitCount > existing.snapshot.completedUnitCount
        }
        return false
    }

    private func handleProgressUnpublished(
        sourceID: ObjectIdentifier,
        generation: Int
    ) {
        guard isRunning, generation == runtimeGeneration,
              let entry = invalidateProgressEntry(sourceID) else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        if hasProgressSources(for: entry.key) {
            renderProgressRow(for: entry.key, now: now)
        } else {
            applyDisappearanceFallback(for: entry.key, now: now)
        }
        publishReadings()
    }

    private func applyDisappearanceFallback(for key: TransferKey, now: TimeInterval) {
        guard var row = rowStates[key] else {
            return
        }
        if let retireAt = row.retireAt, retireAt > now,
           row.status == "completed" || row.status == "error" {
            return
        }
        if let retireAt = row.retireAt, retireAt > now,
           row.status == "waiting", row.waiting {
            return
        }
        row.status = "waiting"
        row.waiting = true
        row.bytesPerSecond = nil
        row.stalled = now - row.lastMovementAt >= Self.stallInterval
        row.updatedAt = now
        row.retireAt = now + Self.unresolvedRetention
        rowStates[key] = row
    }

    private func hasProgressSources(for key: TransferKey) -> Bool {
        progressSourcesByKey[key]?.isEmpty == false
    }

    private func detachAllProgressSources(for key: TransferKey) {
        let sourceIDs = Array(progressSourcesByKey[key] ?? [])
        for sourceID in sourceIDs {
            invalidateProgressEntry(sourceID)
        }
    }

    @discardableResult
    private func invalidateProgressEntry(_ sourceID: ObjectIdentifier) -> ProgressEntry? {
        guard let entry = progressEntries.removeValue(forKey: sourceID) else {
            return nil
        }
        if var sourceIDs = progressSourcesByKey[entry.key] {
            sourceIDs.remove(sourceID)
            if sourceIDs.isEmpty {
                progressSourcesByKey.removeValue(forKey: entry.key)
            } else {
                progressSourcesByKey[entry.key] = sourceIDs
            }
        }
        for observation in entry.observations {
            observation.invalidate()
        }
        entry.observations.removeAll()
        entry.relay = nil
        return entry
    }

    private func scheduleAutomaticScan(now: TimeInterval) {
        guard !scanInFlight else { return }
        let refreshTracked = now - lastTrackedScanUptime >= Self.trackedRefreshInterval
        guard refreshTracked || !pendingRoots.isEmpty else { return }
        var tracked = trackedDirections()
        if refreshTracked {
            lastTrackedScanUptime = now
        } else {
            let changedPaths = Set(pendingRoots.map(\.path))
            tracked = tracked.filter { changedPaths.contains($0.key) }
        }
        guard !pendingRoots.isEmpty || !tracked.isEmpty else { return }
        scanInFlight = true
        let request = TransferScanRequest(
            roots: pendingRoots,
            tracked: tracked,
            knownFingerprints: observedFingerprints,
            now: Date(),
            projects: projects
        )
        pendingRoots.removeAll(keepingCapacity: true)
        let epoch = scanEpoch
        let weakMonitor = WeakReference(self)
        scanQueue.async {
            let result = TransferFileScanner.scan(request)
            Task { @MainActor in
                weakMonitor.value?.completeScan(
                    result,
                    epoch: epoch
                )
            }
        }
    }

    private func completeScan(
        _ result: TransferScanResult,
        epoch: Int
    ) {
        guard epoch == scanEpoch else {
            return
        }
        scanInFlight = false
        let now = ProcessInfo.processInfo.systemUptime
        applyScanResult(result, now: now)
        refreshRowsWithoutSources(now: now)
        publishReadings()
    }

    private func applyScanResult(_ result: TransferScanResult, now: TimeInterval) {
        for (path, fingerprint) in result.fingerprints {
            if let existing = observedFingerprints[path], existing.lastSeenAt > fingerprint.lastSeenAt {
                continue
            }
            observedFingerprints[path] = fingerprint
        }
        if observedFingerprints.count > TransferFileScanner.maximumFingerprints {
            let keptPaths = Set(
                observedFingerprints.sorted { left, right in
                    if left.value.lastSeenAt != right.value.lastSeenAt {
                        return left.value.lastSeenAt > right.value.lastSeenAt
                    }
                    return left.key < right.key
                }
                .prefix(TransferFileScanner.maximumFingerprints)
                .map { entry in
                    entry.key
                }
            )
            observedFingerprints = observedFingerprints.filter { entry in
                keptPaths.contains(entry.key)
            }
        }
        for path in result.missingTrackedPaths {
            let url = URL(fileURLWithPath: path).standardizedFileURL
            for uploading in [true, false] {
                let key = TransferKey(url: url, uploading: uploading)
                guard var row = rowStates[key], row.status != "completed", row.status != "error" else {
                    continue
                }
                if row.status == "waiting", row.retireAt != nil {
                    continue
                }
                if hasProgressSources(for: key) {
                    continue
                }
                row.status = "waiting"
                row.waiting = true
                row.bytesPerSecond = nil
                row.stalled = now - row.lastMovementAt >= Self.stallInterval
                row.updatedAt = now
                row.retireAt = now + Self.unresolvedRetention
                rowStates[key] = row
            }
        }
        for scannedFile in result.files {
            applyScannedFile(scannedFile, now: now)
        }
    }

    private func applyScannedFile(_ scannedFile: ScannedTransferFile, now: TimeInterval) {
        let key = TransferKey(url: scannedFile.url, uploading: scannedFile.direction.uploading)
        var row = rowStates[key] ?? MonitoringRow(key: key, now: now)
        if scannedFile.state == .completed, rowStates[key] == nil {
            return
        }
        let previousFingerprint = row.observedFingerprint
        let fingerprintChanged = previousFingerprint.map { existing in
            !existing.sameContent(as: scannedFile.fingerprint)
        } ?? false
        if fingerprintChanged {
            detachAllProgressSources(for: key)
            row.completed = 0
            row.total = 0
            row.bytesPerSecond = nil
            row.stalled = false
            row.status = "active"
            row.observedErrorAt = nil
            row.retireAt = nil
            row.lastMovementAt = now
        }
        row.observedDirection = scannedFile.direction
        row.observedFingerprint = scannedFile.fingerprint
        row.lastObservedAt = now
        row.updatedAt = now
        switch scannedFile.state {
        case .completed:
            if row.status == "completed",
               let retireAt = row.retireAt,
               retireAt > now {
                row.waiting = false
                row.stalled = false
                rowStates[key] = row
                return
            }
            detachAllProgressSources(for: key)
            let completedTotal = max(scannedFile.total, row.total, row.completed)
            row.total = completedTotal
            row.completed = completedTotal > 0 ? completedTotal : row.completed
            row.bytesPerSecond = nil
            row.stalled = false
            row.waiting = false
            row.status = "completed"
            row.observedErrorAt = nil
            row.retireAt = now + Self.successRetention
            row.lastMovementAt = now
        case .error:
            row.total = max(scannedFile.total, row.total)
            row.bytesPerSecond = nil
            row.stalled = false
            row.waiting = false
            row.status = "error"
            row.observedErrorAt = now
            row.retireAt = now + Self.errorRetention
            if hasProgressSources(for: key) {
                renderProgressRow(for: key, now: now)
            }
        case .active:
            row.waiting = false
            row.observedErrorAt = nil
            if hasProgressSources(for: key) {
                row.retireAt = nil
                rowStates[key] = row
                renderProgressRow(for: key, now: now)
                return
            }
            if row.status == "completed",
               let retireAt = row.retireAt,
               retireAt > now,
               !fingerprintChanged {
                rowStates[key] = row
                return
            }
            row.total = max(scannedFile.total, fingerprintChanged ? 0 : row.total)
            row.completed = fingerprintChanged ? 0 : min(row.completed, row.total > 0 ? row.total : row.completed)
            row.status = "active"
            row.retireAt = nil
            row.stalled = now - row.lastMovementAt >= Self.stallInterval
            if row.stalled {
                row.bytesPerSecond = 0
            } else if fingerprintChanged {
                row.bytesPerSecond = nil
            }
        case .waiting:
            row.observedErrorAt = nil
            if hasProgressSources(for: key) {
                row.retireAt = nil
                rowStates[key] = row
                renderProgressRow(for: key, now: now)
                return
            }
            if row.status == "completed",
               let retireAt = row.retireAt,
               retireAt > now,
               !fingerprintChanged {
                rowStates[key] = row
                return
            }
            row.total = max(scannedFile.total, fingerprintChanged ? 0 : row.total)
            row.completed = fingerprintChanged ? 0 : min(row.completed, row.total > 0 ? row.total : row.completed)
            row.status = "waiting"
            row.waiting = true
            row.retireAt = nil
            row.stalled = now - row.lastMovementAt >= Self.stallInterval
            row.bytesPerSecond = row.stalled ? 0 : nil
        }
        rowStates[key] = row
    }

    private func refresh(generation: Int) {
        guard isRunning, generation == runtimeGeneration else {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let staleSourceIDs = progressEntries.compactMap { entry in
            now - entry.value.lastSnapshotAt >= Self.staleSourceInterval ? entry.key : nil
        }
        for sourceID in staleSourceIDs {
            if let entry = invalidateProgressEntry(sourceID) {
                if hasProgressSources(for: entry.key) {
                    renderProgressRow(for: entry.key, now: now)
                } else {
                    applyDisappearanceFallback(for: entry.key, now: now)
                }
            }
        }
        refreshRowsWithoutSources(now: now)
        scheduleAutomaticScan(now: now)
        publishReadings()
    }

    private func refreshRowsWithoutSources(now: TimeInterval) {
        for key in progressSourcesByKey.keys {
            renderProgressRow(for: key, now: now)
        }
        for key in Array(rowStates.keys) {
            guard progressSourcesByKey[key] == nil, var row = rowStates[key] else {
                continue
            }
            if let retireAt = row.retireAt, retireAt <= now {
                rowStates.removeValue(forKey: key)
                continue
            }
            guard row.status != "completed", row.status != "error" else {
                continue
            }
            if let lastObservedAt = row.lastObservedAt,
               now - lastObservedAt >= Self.observedStaleInterval,
               row.retireAt == nil {
                row.status = "waiting"
                row.waiting = true
                row.bytesPerSecond = nil
                row.stalled = now - row.lastMovementAt >= Self.stallInterval
                row.updatedAt = now
                row.retireAt = now + Self.unresolvedRetention
                rowStates[key] = row
                continue
            }
            let stalled = now - row.lastMovementAt >= Self.stallInterval
            if stalled != row.stalled {
                row.stalled = stalled
                if stalled && row.status == "active" {
                    row.bytesPerSecond = 0
                }
                row.updatedAt = now
                rowStates[key] = row
            }
        }
    }

    private func trackedDirections() -> [String: TransferDirection] {
        var entries: [(path: String, direction: TransferDirection, updatedAt: TimeInterval)] = []
        for (key, row) in rowStates {
            guard let url = key.url, row.status != "completed" else {
                continue
            }
            let direction: TransferDirection?
            if let observedDirection = row.observedDirection {
                direction = observedDirection
            } else if row.lastObservedAt == nil {
                direction = key.uploading ? .upload : .download
            } else {
                direction = nil
            }
            guard let direction else {
                continue
            }
            entries.append((url.standardizedFileURL.path, direction, row.updatedAt))
        }
        entries.sort { left, right in
            if left.updatedAt != right.updatedAt {
                return left.updatedAt > right.updatedAt
            }
            return left.path < right.path
        }
        var tracked: [String: TransferDirection] = [:]
        for entry in entries.prefix(TransferFileScanner.maximumTrackedFiles) {
            tracked[entry.path] = entry.direction
        }
        return tracked
    }

    private func publishReadings() {
        guard readingsDirty else {
            return
        }
        let nextReadings = TransferReadingReducer.sortedUniqueReadings(
            rowStates.values.map { row in
                row.reading
            }
        )
        if nextReadings != readings {
            readings = nextReadings
        }
        readingsDirty = false
    }

    private static func isContained(_ url: URL, in root: URL) -> Bool {
        let rootComponents = root.standardizedFileURL.pathComponents
        let urlComponents = url.standardizedFileURL.pathComponents
        return urlComponents.count > rootComponents.count
            && urlComponents.starts(with: rootComponents)
    }
}
