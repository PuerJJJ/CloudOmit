import Darwin
import Foundation

public enum CloudSafetyLanguage: String, Sendable {
    case english
    case chinese
}

public enum CloudSafetyError: Error, LocalizedError, Equatable, Sendable {
    case invalidURL
    case itemNotFound(URL)
    case notDirectory(URL)
    case permissionDenied(URL)
    case symlinkInPath(URL)
    case deviceMismatch(root: URL, target: URL)
    case rootOutsideICloudDrive(URL)
    case rootIsContainer(URL)
    case targetOutsideRoot(root: URL, target: URL)
    case parentNotInICloud(URL)
    case itemNotSynced(URL)
    case itemExcluded(URL)
    case itemShared(URL)
    case unresolvedConflict(URL)
    case datalessItem(URL)
    case notFullyMaterialized(URL)
    case cloudStateUnclear(URL)
    case cloudCopyExists(URL)
    case downloadingInProgress(URL)
    case identityMismatch(expected: String, actual: String, at: URL)
    case hardLinkNotAllowed(URL)
    case packageNotAllowed(URL)
    case sensitiveContent(URL)
    case invalidSymbolicLink(URL)
    case externalSymbolicLink(URL)
    case specialFileNotAllowed(URL)
    case contentsChanged(URL)
    case writeFailed(URL, reason: String)
    case verificationFailed(URL, backup: URL?)
    case systemCallFailed(URL, code: Int32)
}

private func selectText(_ language: CloudSafetyLanguage, chinese: String, english: String) -> String {
    language == .chinese ? chinese : english
}

extension CloudSafetyError {
    public static var currentLanguage: CloudSafetyLanguage {
        for identifier in Locale.preferredLanguages {
            if identifier.hasPrefix("zh") {
                return .chinese
            }
            if identifier.hasPrefix("en") {
                return .english
            }
        }
        return .english
    }

    public var errorDescription: String? {
        message(in: Self.currentLanguage)
    }

    public func message(in language: CloudSafetyLanguage) -> String {
        switch self {
        case .invalidURL:
            return selectText(language, chinese: "无效的文件地址。", english: "Invalid file URL.")
        case .itemNotFound(let url):
            return selectText(language, chinese: "找不到项目：\(url.path)", english: "Item not found: \(url.path)")
        case .notDirectory(let url):
            return selectText(language, chinese: "不是文件夹：\(url.path)", english: "Not a folder: \(url.path)")
        case .permissionDenied(let url):
            return selectText(language, chinese: "没有权限读取：\(url.path)", english: "Permission denied: \(url.path)")
        case .symlinkInPath(let url):
            return selectText(language, chinese: "路径包含符号链接，已停止：\(url.path)", english: "Path contains a symbolic link: \(url.path)")
        case .deviceMismatch(let root, let target):
            return selectText(language, chinese: "根目录与目标不在同一磁盘卷：\(root.path) / \(target.path)", english: "Root and target are not on the same volume: \(root.path) / \(target.path)")
        case .rootOutsideICloudDrive(let url):
            return selectText(language, chinese: "只能选择 iCloud 云盘中的用户子文件夹：\(url.path)", english: "Only user subfolders in iCloud Drive can be selected: \(url.path)")
        case .rootIsContainer(let url):
            return selectText(language, chinese: "不能选择整个 iCloud 容器或整个同步文件夹，请选择其中更小的子文件夹：\(url.path)", english: "The entire iCloud container or synced folder cannot be selected; choose a smaller subfolder: \(url.path)")
        case .targetOutsideRoot(let root, let target):
            return selectText(language, chinese: "目标必须是根目录内的子文件夹，不能是根目录本身或上级目录：\(target.path)（根目录：\(root.path)）", english: "The target must be a strict subfolder of the root, not the root itself or an ancestor: \(target.path) (root: \(root.path))")
        case .parentNotInICloud(let url):
            return selectText(language, chinese: "上级文件夹已不在 iCloud 同步中，无法恢复：\(url.path)", english: "The parent folder is no longer synced by iCloud: \(url.path)")
        case .itemNotSynced(let url):
            return selectText(language, chinese: "文件夹不在 iCloud 同步中，状态不明确：\(url.path)", english: "Folder is not actively synced by iCloud; state is unclear: \(url.path)")
        case .itemExcluded(let url):
            return selectText(language, chinese: "文件夹已被排除在 iCloud 同步之外：\(url.path)", english: "Folder is excluded from iCloud sync: \(url.path)")
        case .itemShared(let url):
            return selectText(language, chinese: "发现共享项目，已停止：\(url.path)", english: "Shared item detected: \(url.path)")
        case .unresolvedConflict(let url):
            return selectText(language, chinese: "发现未解决的 iCloud 冲突：\(url.path)", english: "Unresolved iCloud conflict detected: \(url.path)")
        case .datalessItem(let url):
            return selectText(language, chinese: "包含尚未下载到本机的云端占位项目：\(url.path)", english: "Contains a cloud-only placeholder that is not downloaded: \(url.path)")
        case .notFullyMaterialized(let url):
            return selectText(language, chinese: "项目未完整保存在本机，已停止：\(url.path)", english: "The item is not fully materialized locally: \(url.path)")
        case .cloudStateUnclear(let url):
            return selectText(language, chinese: "iCloud 同步状态不明确：\(url.path)", english: "iCloud sync state is unclear: \(url.path)")
        case .cloudCopyExists(let url):
            return selectText(language, chinese: "自动排除已停止：项目已上传到 iCloud，请改为手动确认：\(url.path)", english: "Automatic exclusion stopped because the item is already uploaded to iCloud; confirm manually instead: \(url.path)")
        case .downloadingInProgress(let url):
            return selectText(language, chinese: "自动排除已停止：项目仍在从 iCloud 下载：\(url.path)", english: "Automatic exclusion stopped because the item is still downloading from iCloud: \(url.path)")
        case .identityMismatch(let expected, let actual, let url):
            return selectText(language, chinese: "文件夹已被替换或更改，请重新检查后再试：\(url.path)（预期 \(expected)，实际 \(actual)）", english: "The folder was replaced or changed; check it again before retrying: \(url.path) (expected \(expected), actual \(actual))")
        case .hardLinkNotAllowed(let url):
            return selectText(language, chinese: "包含硬链接，已停止：\(url.path)", english: "Hard link detected: \(url.path)")
        case .packageNotAllowed(let url):
            return selectText(language, chinese: "包含应用包或资源包，已停止：\(url.path)", english: "Application or resource package detected: \(url.path)")
        case .sensitiveContent(let url):
            return selectText(language, chinese: "包含仓库、凭据或其他敏感内容，已停止：\(url.path)", english: "Repository, credentials, or other sensitive content detected: \(url.path)")
        case .invalidSymbolicLink(let url):
            return selectText(language, chinese: "包含无效或失效的符号链接：\(url.path)", english: "Invalid or dangling symbolic link: \(url.path)")
        case .externalSymbolicLink(let url):
            return selectText(language, chinese: "包含指向目标外部的符号链接：\(url.path)", english: "Symbolic link points outside the target: \(url.path)")
        case .specialFileNotAllowed(let url):
            return selectText(language, chinese: "包含不支持的特殊文件：\(url.path)", english: "Unsupported special file: \(url.path)")
        case .contentsChanged(let url):
            return selectText(language, chinese: "文件夹内容在处理期间发生变化，已停止：\(url.path)", english: "Folder contents changed during the operation: \(url.path)")
        case .writeFailed(let url, let reason):
            return selectText(language, chinese: "无法更改 iCloud 排除状态：\(url.path)（\(reason)）", english: "Could not change the iCloud exclusion state: \(url.path) (\(reason))")
        case .verificationFailed(let url, let backup):
            let baseText = selectText(language, chinese: "系统尚未确认 iCloud 状态，请核实后再试：\(url.path)", english: "The system did not confirm the iCloud state; check again before retrying: \(url.path)")
            guard let backup else {
                return baseText
            }
            return baseText + selectText(language, chinese: "。本地备份：\(backup.path)", english: ". Local backup: \(backup.path)")
        case .systemCallFailed(let url, let code):
            return selectText(language, chinese: "系统错误（\(code)）：\(url.path)", english: "System error (\(code)): \(url.path)")
        }
    }
}

enum CloudDownloadStatus: Equatable, Sendable {
    case notDownloaded
    case downloaded
    case current
    case other
}

struct CloudItemState: Equatable, Sendable {
    var isUbiquitous: Bool?
    var isExcludedFromSync: Bool?
    var isShared: Bool?
    var hasUnresolvedConflicts: Bool?
    var downloadingStatus: CloudDownloadStatus?
    var isUploading: Bool?
    var isUploaded: Bool?
    var isDownloading: Bool?

    init(
        isUbiquitous: Bool? = nil,
        isExcludedFromSync: Bool? = nil,
        isShared: Bool? = nil,
        hasUnresolvedConflicts: Bool? = nil,
        downloadingStatus: CloudDownloadStatus? = nil,
        isUploading: Bool? = nil,
        isUploaded: Bool? = nil,
        isDownloading: Bool? = nil
    ) {
        self.isUbiquitous = isUbiquitous
        self.isExcludedFromSync = isExcludedFromSync
        self.isShared = isShared
        self.hasUnresolvedConflicts = hasUnresolvedConflicts
        self.downloadingStatus = downloadingStatus
        self.isUploading = isUploading
        self.isUploaded = isUploaded
        self.isDownloading = isDownloading
    }
}

struct ICloudSafetyBases: Equatable, Sendable {
    let mobileDocuments: URL
    let cloudDocs: URL
    let documents: URL
    let desktop: URL
}

protocol CloudSafetyBackend {
    func allowedICloudBases() -> ICloudSafetyBases
    func metadata(for url: URL) throws -> stat
    func attributes(for url: URL) throws -> CloudItemState
    func setExcludedFromSync(_ excluded: Bool, for url: URL) throws
    func readSymbolicLink(at url: URL) throws -> String
    func resolvedPath(for url: URL) throws -> String
    func isPackage(at url: URL, metadata: stat) -> Bool
}

struct LiveCloudSafetyBackend: CloudSafetyBackend {
    static let shared = LiveCloudSafetyBackend()

    func allowedICloudBases() -> ICloudSafetyBases {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let mobileDocuments = home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Mobile Documents", isDirectory: true)
        return ICloudSafetyBases(
            mobileDocuments: mobileDocuments,
            cloudDocs: mobileDocuments.appendingPathComponent("com~apple~CloudDocs", isDirectory: true),
            documents: home.appendingPathComponent("Documents", isDirectory: true),
            desktop: home.appendingPathComponent("Desktop", isDirectory: true)
        )
    }

    func metadata(for url: URL) throws -> stat {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            let code = errno
            throw Self.posixError(for: url, code: code)
        }
        return info
    }

    func attributes(for url: URL) throws -> CloudItemState {
        let keys: Set<URLResourceKey> = [
            .isUbiquitousItemKey,
            .ubiquitousItemIsExcludedFromSyncKey,
            .ubiquitousItemIsSharedKey,
            .ubiquitousItemHasUnresolvedConflictsKey,
            .ubiquitousItemDownloadingStatusKey,
            .ubiquitousItemIsUploadingKey,
            .ubiquitousItemIsUploadedKey,
            .ubiquitousItemIsDownloadingKey,
        ]
        let values: URLResourceValues
        do {
            values = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        } catch {
            throw Self.resourceError(for: url, error: error)
        }
        var status: CloudDownloadStatus?
        if let rawStatus = values.ubiquitousItemDownloadingStatus {
            if rawStatus == URLUbiquitousItemDownloadingStatus.current {
                status = .current
            } else if rawStatus == URLUbiquitousItemDownloadingStatus.downloaded {
                status = .downloaded
            } else if rawStatus == URLUbiquitousItemDownloadingStatus.notDownloaded {
                status = .notDownloaded
            } else {
                status = .other
            }
        }
        return CloudItemState(
            isUbiquitous: values.isUbiquitousItem,
            isExcludedFromSync: values.ubiquitousItemIsExcludedFromSync,
            isShared: values.ubiquitousItemIsShared,
            hasUnresolvedConflicts: values.ubiquitousItemHasUnresolvedConflicts,
            downloadingStatus: status,
            isUploading: values.ubiquitousItemIsUploading,
            isUploaded: values.ubiquitousItemIsUploaded,
            isDownloading: values.ubiquitousItemIsDownloading
        )
    }

    func setExcludedFromSync(_ excluded: Bool, for url: URL) throws {
        var mutableURL = URL(fileURLWithPath: url.path)
        var values = URLResourceValues()
        values.ubiquitousItemIsExcludedFromSync = excluded
        try mutableURL.setResourceValues(values)
    }

    func readSymbolicLink(at url: URL) throws -> String {
        try FileManager.default.destinationOfSymbolicLink(atPath: url.path)
    }

    func resolvedPath(for url: URL) throws -> String {
        guard let resolved = realpath(url.path, nil) else {
            let code = errno
            throw Self.posixError(for: url, code: code)
        }
        defer {
            free(resolved)
        }
        return String(cString: resolved)
    }

    func isPackage(at url: URL, metadata: stat) -> Bool {
        guard (metadata.st_mode & S_IFMT) == S_IFDIR else {
            return false
        }
        return (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? false
    }

    private static func posixError(for url: URL, code: Int32) -> CloudSafetyError {
        switch code {
        case ENOENT, ENOTDIR:
            return .itemNotFound(url)
        case EACCES, EPERM:
            return .permissionDenied(url)
        case ELOOP:
            return .symlinkInPath(url)
        default:
            return .systemCallFailed(url, code: code)
        }
    }

    private static func resourceError(for url: URL, error: Error) -> CloudSafetyError {
        if let cloudError = error as? CloudSafetyError {
            return cloudError
        }
        let nsError = error as NSError
        switch nsError.code {
        case NSFileNoSuchFileError, NSFileReadNoSuchFileError:
            return .itemNotFound(url)
        case NSFileReadNoPermissionError, NSFileWriteNoPermissionError:
            return .permissionDenied(url)
        default:
            return .systemCallFailed(url, code: Int32(nsError.code))
        }
    }
}

enum CloudSafetyTestHooks {
    static var backend: CloudSafetyBackend?
    static var backupCopy: ((URL) throws -> URL)?
    static var readbackAttempts = 40
    static var readbackInterval: TimeInterval = 0.5

    static func reset() {
        backend = nil
        backupCopy = nil
        readbackAttempts = 40
        readbackInterval = 0.5
    }
}

struct PathFingerprint: Equatable {
    let url: URL
    let identity: String
    let device: Int32
}

struct RootContext {
    let url: URL
    let identity: String
    let device: Int32
    let metadata: stat
    let ancestors: [PathFingerprint]
    let base: MatchedBase
}

enum BaseKind {
    case cloudDocs
    case documents
    case desktop
}

struct MatchedBase {
    let url: URL
    let kind: BaseKind
    let components: [String]
}

enum TreeValidationMode: Equatable {
    case manualExclude
    case automaticExclude
    case restore
    case structureOnly
}

struct TreeEntry: Equatable {
    let relativePath: String
    let mode: UInt16
    let device: Int32
    let inode: UInt64
    let size: Int64
    let birthSeconds: Int64
    let birthNanoseconds: Int64
    let modificationSeconds: Int64
    let modificationNanoseconds: Int64
    let changeSeconds: Int64
    let changeNanoseconds: Int64
    let linkTarget: String?

    init(relativePath: String, metadata: stat, linkTarget: String?) {
        self.relativePath = relativePath
        self.mode = UInt16(metadata.st_mode)
        self.device = metadata.st_dev
        self.inode = metadata.st_ino
        self.size = Int64(metadata.st_size)
        self.birthSeconds = Int64(metadata.st_birthtimespec.tv_sec)
        self.birthNanoseconds = Int64(metadata.st_birthtimespec.tv_nsec)
        self.modificationSeconds = Int64(metadata.st_mtimespec.tv_sec)
        self.modificationNanoseconds = Int64(metadata.st_mtimespec.tv_nsec)
        self.changeSeconds = Int64(metadata.st_ctimespec.tv_sec)
        self.changeNanoseconds = Int64(metadata.st_ctimespec.tv_nsec)
        self.linkTarget = linkTarget
    }

    var fileType: UInt16 {
        mode & UInt16(S_IFMT)
    }
}

struct TreeSnapshot: Equatable {
    let entries: [TreeEntry]
}

struct TargetChainResult {
    let fingerprints: [PathFingerprint]
    let targetMetadata: stat
}

enum TargetClassification: Equatable {
    case active
    case excludedLocal
    case unclear
}

struct CloudSafetyEngine {
    let backend: CloudSafetyBackend
    let bases: ICloudSafetyBases

    init(backend: CloudSafetyBackend) {
        self.backend = backend
        self.bases = backend.allowedICloudBases()
    }

    func identity(for url: URL) throws -> String {
        let metadata = try backend.metadata(for: url)
        return Self.formatIdentity(metadata)
    }

    static func formatIdentity(_ metadata: stat) -> String {
        let device = UInt32(bitPattern: metadata.st_dev)
        let birthSeconds = Int64(metadata.st_birthtimespec.tv_sec)
        let birthNanoseconds = Int64(metadata.st_birthtimespec.tv_nsec)
        return "dev-\(device)-ino-\(metadata.st_ino)-birth-\(birthSeconds).\(birthNanoseconds)"
    }

    static func hasDatalessFlag(_ metadata: stat) -> Bool {
        (metadata.st_flags & UInt32(SF_DATALESS)) != 0
    }

    static func lexicalComponents(_ url: URL) -> [String] {
        var components: [String] = ["/"]
        for part in url.path.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." {
                continue
            }
            if part == ".." {
                if components.count > 1 {
                    components.removeLast()
                }
                continue
            }
            components.append(String(part))
        }
        return components
    }

    static func normalize(_ url: URL) throws -> URL {
        guard url.isFileURL else {
            throw CloudSafetyError.invalidURL
        }
        let rawPath = url.path
        guard rawPath.hasPrefix("/"), !rawPath.utf8.contains(0) else {
            throw CloudSafetyError.invalidURL
        }
        return Self.url(components: lexicalComponents(url))
    }

    static func url(components: [String]) -> URL {
        guard let first = components.first, first == "/" else {
            return URL(fileURLWithPath: components.joined(separator: "/"))
        }
        let remainder = components.dropFirst().joined(separator: "/")
        return URL(fileURLWithPath: "/" + remainder)
    }

    func isExcluded(_ url: URL) -> Bool? {
        guard let normalized = try? Self.normalize(url) else {
            return nil
        }
        guard let metadata = try? backend.metadata(for: normalized) else {
            return nil
        }
        let fileType = metadata.st_mode & S_IFMT
        guard fileType == S_IFDIR || fileType == S_IFREG else {
            return nil
        }
        guard !Self.hasDatalessFlag(metadata) else {
            return nil
        }
        guard let state = try? backend.attributes(for: normalized) else {
            return nil
        }
        guard let classification = try? classifyTarget(normalized, state: state) else {
            return nil
        }
        switch classification {
        case .active:
            return false
        case .excludedLocal:
            return true
        case .unclear:
            return nil
        }
    }

    func resourceStateAllowsActive(_ state: CloudItemState, url: URL, requireKnownSharing: Bool = false) throws {
        if state.isShared == true {
            throw CloudSafetyError.itemShared(url)
        }
        if requireKnownSharing, state.isShared != false {
            throw CloudSafetyError.cloudStateUnclear(url)
        }
        if state.hasUnresolvedConflicts == true {
            throw CloudSafetyError.unresolvedConflict(url)
        }
        if state.isExcludedFromSync == true {
            throw CloudSafetyError.itemExcluded(url)
        }
        guard state.isUbiquitous == true else {
            throw CloudSafetyError.itemNotSynced(url)
        }
        if state.downloadingStatus == .notDownloaded {
            throw CloudSafetyError.notFullyMaterialized(url)
        }
        if state.downloadingStatus == .other {
            throw CloudSafetyError.cloudStateUnclear(url)
        }
    }

    func validateRoot(_ rootURL: URL) throws -> RootContext {
        let root = try Self.normalize(rootURL)
        let rootComponents = root.pathComponents
        let matchedBase = try matchBase(rootComponents, originalURL: root)
        var baseMetadata: stat?
        var rootMetadata: stat?
        var fingerprints: [PathFingerprint] = []
        for count in 1...rootComponents.count {
            let prefixComponents = Array(rootComponents.prefix(count))
            let prefixURL = Self.url(components: prefixComponents)
            let metadata = try backend.metadata(for: prefixURL)
            let fileType = metadata.st_mode & S_IFMT
            guard fileType != S_IFLNK else {
                throw CloudSafetyError.symlinkInPath(prefixURL)
            }
            guard fileType == S_IFDIR else {
                throw CloudSafetyError.notDirectory(prefixURL)
            }
            if count == matchedBase.components.count {
                guard !Self.hasDatalessFlag(metadata) else {
                    throw CloudSafetyError.datalessItem(prefixURL)
                }
                let state = try backend.attributes(for: prefixURL)
                try resourceStateAllowsActive(state, url: prefixURL, requireKnownSharing: true)
                baseMetadata = metadata
                fingerprints.append(PathFingerprint(url: prefixURL, identity: Self.formatIdentity(metadata), device: metadata.st_dev))
            } else if count > matchedBase.components.count {
                guard let baseMetadata else {
                    throw CloudSafetyError.cloudStateUnclear(prefixURL)
                }
                guard metadata.st_dev == baseMetadata.st_dev else {
                    throw CloudSafetyError.deviceMismatch(root: root, target: prefixURL)
                }
                guard !Self.hasDatalessFlag(metadata) else {
                    throw CloudSafetyError.datalessItem(prefixURL)
                }
                let name = prefixComponents.last ?? ""
                if Self.isSensitiveName(name) {
                    throw CloudSafetyError.sensitiveContent(prefixURL)
                }
                if Self.isPackageName(name) || backend.isPackage(at: prefixURL, metadata: metadata) {
                    throw CloudSafetyError.packageNotAllowed(prefixURL)
                }
                let state = try backend.attributes(for: prefixURL)
                try resourceStateAllowsActive(state, url: prefixURL, requireKnownSharing: true)
                if count == rootComponents.count {
                    rootMetadata = metadata
                }
                fingerprints.append(PathFingerprint(url: prefixURL, identity: Self.formatIdentity(metadata), device: metadata.st_dev))
            }
        }
        guard let rootMetadata else {
            throw CloudSafetyError.notDirectory(root)
        }
        return RootContext(
            url: root,
            identity: Self.formatIdentity(rootMetadata),
            device: rootMetadata.st_dev,
            metadata: rootMetadata,
            ancestors: fingerprints,
            base: matchedBase
        )
    }

    func change(
        root rootURL: URL,
        target targetURL: URL,
        identity: String,
        excluding: Bool,
        automatic: Bool,
        backup: BackupMode
    ) throws -> URL? {
        let root = try Self.normalize(rootURL)
        let target = try Self.normalize(targetURL)
        let restore = !excluding
        let rootContext = try validateRoot(root)
        let rootComponents = rootContext.url.pathComponents
        let targetComponents = target.pathComponents
        guard targetComponents.count > rootComponents.count, targetComponents.starts(with: rootComponents) else {
            throw CloudSafetyError.targetOutsideRoot(root: rootContext.url, target: target)
        }
        let chain = try inspectTargetChain(rootContext: rootContext, target: target, restore: restore)
        let targetMetadata = chain.targetMetadata
        let currentIdentity = Self.formatIdentity(targetMetadata)
        guard currentIdentity == identity else {
            throw CloudSafetyError.identityMismatch(expected: identity, actual: currentIdentity, at: target)
        }
        let initialState = try backend.attributes(for: target)
        let classification = try classifyTarget(target, state: initialState)
        let mode: TreeValidationMode
        if excluding {
            switch classification {
            case .excludedLocal:
                return nil
            case .active:
                mode = automatic ? .automaticExclude : .manualExclude
            case .unclear:
                throw CloudSafetyError.cloudStateUnclear(target)
            }
        } else {
            switch classification {
            case .active:
                return nil
            case .excludedLocal:
                try requireParentStillSynced(target)
                mode = .restore
            case .unclear:
                throw CloudSafetyError.cloudStateUnclear(target)
            }
        }
        let snapshot = try scanTree(targetURL: target, targetMetadata: targetMetadata, mode: mode, rootContext: rootContext)
        let wantsBackup: Bool
        switch backup {
        case .off:
            wantsBackup = false
        case .manual:
            wantsBackup = !automatic
        case .always:
            wantsBackup = true
        }
        var backupURL: URL?
        if wantsBackup {
            backupURL = try performBackup(target)
        }
        _ = try preflightChange(
            root: root,
            rootContext: rootContext,
            target: target,
            targetIdentity: identity,
            chainFingerprints: chain.fingerprints,
            snapshot: snapshot,
            mode: mode,
            excluding: excluding
        )
        do {
            try backend.setExcludedFromSync(excluding, for: target)
        } catch {
            throw CloudSafetyError.writeFailed(target, reason: error.localizedDescription)
        }
        let attempts = max(1, CloudSafetyTestHooks.readbackAttempts)
        let interval = max(0, CloudSafetyTestHooks.readbackInterval)
        var confirmed = false
        for attempt in 0..<attempts {
            if let state = try? backend.attributes(for: target), Self.isFinalState(state, excluding: excluding) {
                confirmed = true
                break
            }
            if attempt + 1 < attempts, interval > 0 {
                Thread.sleep(forTimeInterval: interval)
            }
        }
        guard confirmed else {
            throw CloudSafetyError.verificationFailed(target, backup: backupURL)
        }
        do {
            let postRoot = try validateRoot(root)
            guard postRoot.identity == rootContext.identity, postRoot.ancestors == rootContext.ancestors else {
                throw CloudSafetyError.contentsChanged(root)
            }
            let postChain = try inspectTargetChain(rootContext: postRoot, target: target, restore: restore)
            guard postChain.fingerprints == chain.fingerprints else {
                throw CloudSafetyError.contentsChanged(target)
            }
            let postSnapshot = try scanTree(targetURL: target, targetMetadata: postChain.targetMetadata, mode: .structureOnly, rootContext: postRoot)
            guard Self.sameContentsAfterChange(snapshot, postSnapshot) else {
                throw CloudSafetyError.contentsChanged(target)
            }
        } catch {
            throw CloudSafetyError.verificationFailed(target, backup: backupURL)
        }
        return backupURL
    }

    func performBackup(_ target: URL) throws -> URL {
        if let override = CloudSafetyTestHooks.backupCopy {
            return try override(target)
        }
        return try BackupStore.copy(target)
    }

    func preflightChange(
        root: URL,
        rootContext: RootContext,
        target: URL,
        targetIdentity: String,
        chainFingerprints: [PathFingerprint],
        snapshot: TreeSnapshot,
        mode: TreeValidationMode,
        excluding: Bool
    ) throws -> stat {
        let freshRoot = try validateRoot(root)
        guard freshRoot.identity == rootContext.identity,
              freshRoot.device == rootContext.device,
              freshRoot.ancestors == rootContext.ancestors else {
            throw CloudSafetyError.contentsChanged(root)
        }
        let freshChain = try inspectTargetChain(rootContext: freshRoot, target: target, restore: !excluding)
        guard freshChain.fingerprints == chainFingerprints else {
            throw CloudSafetyError.contentsChanged(target)
        }
        let freshIdentity = Self.formatIdentity(freshChain.targetMetadata)
        guard freshIdentity == targetIdentity else {
            throw CloudSafetyError.identityMismatch(expected: targetIdentity, actual: freshIdentity, at: target)
        }
        let state = try backend.attributes(for: target)
        let classification = try classifyTarget(target, state: state)
        if excluding {
            guard classification == .active else {
                throw CloudSafetyError.contentsChanged(target)
            }
        } else {
            guard classification == .excludedLocal else {
                throw CloudSafetyError.contentsChanged(target)
            }
            try requireParentStillSynced(target)
        }
        let freshSnapshot = try scanTree(targetURL: target, targetMetadata: freshChain.targetMetadata, mode: mode, rootContext: freshRoot)
        guard freshSnapshot == snapshot else {
            throw CloudSafetyError.contentsChanged(target)
        }
        return freshChain.targetMetadata
    }

    func inspectTargetChain(rootContext: RootContext, target: URL, restore: Bool) throws -> TargetChainResult {
        let rootComponents = rootContext.url.pathComponents
        let targetComponents = target.pathComponents
        guard targetComponents.count > rootComponents.count, targetComponents.starts(with: rootComponents) else {
            throw CloudSafetyError.targetOutsideRoot(root: rootContext.url, target: target)
        }
        var fingerprints: [PathFingerprint] = []
        var targetMetadata: stat?
        for count in (rootComponents.count + 1)...targetComponents.count {
            let prefixComponents = Array(targetComponents.prefix(count))
            let prefixURL = Self.url(components: prefixComponents)
            let metadata = try backend.metadata(for: prefixURL)
            let fileType = metadata.st_mode & S_IFMT
            guard fileType != S_IFLNK else {
                throw CloudSafetyError.symlinkInPath(prefixURL)
            }
            guard fileType == S_IFDIR else {
                throw CloudSafetyError.notDirectory(prefixURL)
            }
            guard metadata.st_dev == rootContext.device else {
                throw CloudSafetyError.deviceMismatch(root: rootContext.url, target: prefixURL)
            }
            guard !Self.hasDatalessFlag(metadata) else {
                throw CloudSafetyError.datalessItem(prefixURL)
            }
            let name = prefixComponents.last ?? ""
            if Self.isSensitiveName(name) {
                throw CloudSafetyError.sensitiveContent(prefixURL)
            }
            if Self.isPackageName(name) || backend.isPackage(at: prefixURL, metadata: metadata) {
                throw CloudSafetyError.packageNotAllowed(prefixURL)
            }
            if count == targetComponents.count {
                targetMetadata = metadata
                fingerprints.append(PathFingerprint(url: prefixURL, identity: Self.formatIdentity(metadata), device: metadata.st_dev))
                continue
            }
            do {
                let state = try backend.attributes(for: prefixURL)
                try resourceStateAllowsActive(state, url: prefixURL, requireKnownSharing: true)
            } catch let error as CloudSafetyError {
                throw mapAncestorError(error, restore: restore, url: prefixURL)
            }
            fingerprints.append(PathFingerprint(url: prefixURL, identity: Self.formatIdentity(metadata), device: metadata.st_dev))
        }
        guard let targetMetadata else {
            throw CloudSafetyError.itemNotFound(target)
        }
        return TargetChainResult(fingerprints: fingerprints, targetMetadata: targetMetadata)
    }

    func mapAncestorError(_ error: CloudSafetyError, restore: Bool, url: URL) -> CloudSafetyError {
        guard restore else {
            return error
        }
        switch error {
        case .itemExcluded, .itemNotSynced, .notFullyMaterialized, .cloudStateUnclear:
            return .parentNotInICloud(url)
        default:
            return error
        }
    }

    func requireParentStillSynced(_ target: URL) throws {
        let parent = target.deletingLastPathComponent()
        let state: CloudItemState
        do {
            state = try backend.attributes(for: parent)
        } catch {
            throw CloudSafetyError.parentNotInICloud(parent)
        }
        if state.isShared == true {
            throw CloudSafetyError.itemShared(parent)
        }
        guard state.isShared == false else {
            throw CloudSafetyError.parentNotInICloud(parent)
        }
        if state.hasUnresolvedConflicts == true {
            throw CloudSafetyError.unresolvedConflict(parent)
        }
        guard state.isUbiquitous == true,
              state.isExcludedFromSync != true,
              state.downloadingStatus != .notDownloaded,
              state.downloadingStatus != .other else {
            throw CloudSafetyError.parentNotInICloud(parent)
        }
    }

    func classifyTarget(_ url: URL, state: CloudItemState) throws -> TargetClassification {
        if state.isShared == true {
            throw CloudSafetyError.itemShared(url)
        }
        if state.hasUnresolvedConflicts == true {
            throw CloudSafetyError.unresolvedConflict(url)
        }
        if state.isUbiquitous == true {
            if state.isExcludedFromSync == true {
                return .unclear
            }
            return .active
        }
        if state.isUbiquitous == false {
            if state.isExcludedFromSync == true {
                return .excludedLocal
            }
            return .unclear
        }
        return .unclear
    }

    static func isFinalState(_ state: CloudItemState, excluding: Bool) -> Bool {
        if state.isShared == true || state.hasUnresolvedConflicts == true {
            return false
        }
        if excluding {
            return state.isUbiquitous == false && state.isExcludedFromSync == true
        }
        return state.isUbiquitous == true && state.isExcludedFromSync != true
    }

    func matchBase(_ components: [String], originalURL: URL) throws -> MatchedBase {
        let mobileComponents = Self.lexicalComponents(bases.mobileDocuments)
        let cloudComponents = Self.lexicalComponents(bases.cloudDocs)
        let documentsComponents = Self.lexicalComponents(bases.documents)
        let desktopComponents = Self.lexicalComponents(bases.desktop)
        if components == mobileComponents || components == cloudComponents || components == documentsComponents || components == desktopComponents {
            throw CloudSafetyError.rootIsContainer(originalURL)
        }
        let candidates: [(URL, BaseKind, [String])] = [
            (Self.url(components: cloudComponents), .cloudDocs, cloudComponents),
            (Self.url(components: documentsComponents), .documents, documentsComponents),
            (Self.url(components: desktopComponents), .desktop, desktopComponents),
        ]
        var best: MatchedBase?
        for (candidateURL, kind, candidateComponents) in candidates {
            guard components.count > candidateComponents.count, components.starts(with: candidateComponents) else {
                continue
            }
            if let currentBest = best, currentBest.components.count >= candidateComponents.count {
                continue
            }
            best = MatchedBase(url: candidateURL, kind: kind, components: candidateComponents)
        }
        if let best {
            return best
        }
        if components.starts(with: mobileComponents) {
            if components.count == mobileComponents.count + 1 {
                throw CloudSafetyError.rootIsContainer(originalURL)
            }
            throw CloudSafetyError.rootOutsideICloudDrive(originalURL)
        }
        throw CloudSafetyError.rootOutsideICloudDrive(originalURL)
    }

    func scanTree(targetURL: URL, targetMetadata: stat, mode: TreeValidationMode, rootContext: RootContext) throws -> TreeSnapshot {
        var entries: [TreeEntry] = [TreeEntry(relativePath: "", metadata: targetMetadata, linkTarget: nil)]
        if mode == .manualExclude || mode == .automaticExclude {
            try validateCloudState(targetURL, mode: mode)
        }
        let targetCanonical: String
        do {
            targetCanonical = try backend.resolvedPath(for: targetURL)
        } catch let error as CloudSafetyError {
            throw error
        } catch {
            throw CloudSafetyError.invalidSymbolicLink(targetURL)
        }
        try visitDirectory(
            targetURL,
            prefix: "",
            entries: &entries,
            mode: mode,
            rootContext: rootContext,
            targetURL: targetURL,
            targetCanonical: targetCanonical
        )
        return TreeSnapshot(entries: entries)
    }

    func visitDirectory(
        _ directoryURL: URL,
        prefix: String,
        entries: inout [TreeEntry],
        mode: TreeValidationMode,
        rootContext: RootContext,
        targetURL: URL,
        targetCanonical: String
    ) throws {
        let names = try directoryNames(directoryURL)
        for name in names {
            let relativePath = prefix.isEmpty ? name : prefix + "/" + name
            let childURL = URL(fileURLWithPath: (directoryURL.path as NSString).appendingPathComponent(name))
            let metadata = try backend.metadata(for: childURL)
            let fileType = metadata.st_mode & S_IFMT
            if fileType != S_IFLNK {
                guard metadata.st_dev == rootContext.device else {
                    throw CloudSafetyError.deviceMismatch(root: rootContext.url, target: childURL)
                }
            }
            guard !Self.hasDatalessFlag(metadata) else {
                throw CloudSafetyError.datalessItem(childURL)
            }
            if Self.isSensitiveName(name) {
                throw CloudSafetyError.sensitiveContent(childURL)
            }
            if Self.isPackageName(name) {
                throw CloudSafetyError.packageNotAllowed(childURL)
            }
            switch fileType {
            case S_IFDIR:
                if backend.isPackage(at: childURL, metadata: metadata) {
                    throw CloudSafetyError.packageNotAllowed(childURL)
                }
                try validateCloudState(childURL, mode: mode)
                entries.append(TreeEntry(relativePath: relativePath, metadata: metadata, linkTarget: nil))
                try visitDirectory(
                    childURL,
                    prefix: relativePath + "/",
                    entries: &entries,
                    mode: mode,
                    rootContext: rootContext,
                    targetURL: targetURL,
                    targetCanonical: targetCanonical
                )
            case S_IFREG:
                guard metadata.st_nlink == 1 else {
                    throw CloudSafetyError.hardLinkNotAllowed(childURL)
                }
                try validateCloudState(childURL, mode: mode, finderMetadata: name == ".DS_Store")
                entries.append(TreeEntry(relativePath: relativePath, metadata: metadata, linkTarget: nil))
            case S_IFLNK:
                let rawTarget: String
                do {
                    rawTarget = try backend.readSymbolicLink(at: childURL)
                } catch {
                    throw CloudSafetyError.invalidSymbolicLink(childURL)
                }
                try validateSymbolicLink(at: childURL, rawTarget: rawTarget, targetURL: targetURL, targetCanonical: targetCanonical)
                entries.append(TreeEntry(relativePath: relativePath, metadata: metadata, linkTarget: rawTarget))
            default:
                throw CloudSafetyError.specialFileNotAllowed(childURL)
            }
        }
    }

    func directoryNames(_ url: URL) throws -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
        } catch {
            let nsError = error as NSError
            switch nsError.code {
            case NSFileReadNoPermissionError, NSFileWriteNoPermissionError:
                throw CloudSafetyError.permissionDenied(url)
            case NSFileReadNoSuchFileError, NSFileNoSuchFileError:
                throw CloudSafetyError.itemNotFound(url)
            default:
                throw CloudSafetyError.systemCallFailed(url, code: Int32(nsError.code))
            }
        }
    }

    func validateCloudState(_ url: URL, mode: TreeValidationMode, finderMetadata: Bool = false) throws {
        if mode == .structureOnly {
            return
        }
        let state = try backend.attributes(for: url)
        if state.isShared == true {
            throw CloudSafetyError.itemShared(url)
        }
        if state.hasUnresolvedConflicts == true {
            throw CloudSafetyError.unresolvedConflict(url)
        }
        // The target must be active. Its descendants can already be local-only.
        // Keep checking every entry and both snapshots, even inside a local subtree.
        if mode == .manualExclude, state.isUbiquitous == false,
           state.isExcludedFromSync == true || (finderMetadata && state.isExcludedFromSync == false && state.isShared == false) {
            guard state.downloadingStatus != .notDownloaded, state.downloadingStatus != .other,
                  state.isDownloading != true, state.isUploading != true else {
                throw CloudSafetyError.cloudStateUnclear(url)
            }
            return
        }
        if (mode == .automaticExclude || mode == .manualExclude) && state.isShared != false {
            throw CloudSafetyError.cloudStateUnclear(url)
        }
        switch mode {
        case .manualExclude:
            if state.isExcludedFromSync == true {
                throw CloudSafetyError.itemExcluded(url)
            }
            guard state.isUbiquitous == true else {
                throw CloudSafetyError.itemNotSynced(url)
            }
            if state.downloadingStatus == .notDownloaded {
                throw CloudSafetyError.notFullyMaterialized(url)
            }
            if state.downloadingStatus == .other {
                throw CloudSafetyError.cloudStateUnclear(url)
            }
        case .automaticExclude:
            if state.isExcludedFromSync == true {
                throw CloudSafetyError.itemExcluded(url)
            }
            guard state.isUbiquitous == true else {
                throw CloudSafetyError.itemNotSynced(url)
            }
            if state.downloadingStatus == .notDownloaded {
                throw CloudSafetyError.notFullyMaterialized(url)
            }
            if state.downloadingStatus == .other {
                throw CloudSafetyError.cloudStateUnclear(url)
            }
            switch state.isUploaded {
            case .some(true):
                throw CloudSafetyError.cloudCopyExists(url)
            case .none:
                throw CloudSafetyError.cloudStateUnclear(url)
            case .some(false):
                break
            }
            if state.isDownloading == true {
                throw CloudSafetyError.downloadingInProgress(url)
            }
        case .restore:
            if state.isUbiquitous == true {
                throw CloudSafetyError.cloudStateUnclear(url)
            }
            if state.downloadingStatus == .notDownloaded {
                throw CloudSafetyError.notFullyMaterialized(url)
            }
            if state.downloadingStatus == .other {
                throw CloudSafetyError.cloudStateUnclear(url)
            }
        case .structureOnly:
            break
        }
    }

    func validateSymbolicLink(at linkURL: URL, rawTarget: String, targetURL: URL, targetCanonical: String) throws {
        guard !rawTarget.isEmpty, !rawTarget.hasPrefix("/") else {
            throw CloudSafetyError.externalSymbolicLink(linkURL)
        }
        let targetComponents = Self.lexicalComponents(targetURL)
        let parentComponents = Self.lexicalComponents(linkURL.deletingLastPathComponent())
        guard parentComponents.count >= targetComponents.count, parentComponents.starts(with: targetComponents) else {
            throw CloudSafetyError.externalSymbolicLink(linkURL)
        }
        var resolvedComponents = parentComponents
        for part in rawTarget.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." {
                continue
            }
            if part == ".." {
                guard resolvedComponents.count > targetComponents.count else {
                    throw CloudSafetyError.externalSymbolicLink(linkURL)
                }
                resolvedComponents.removeLast()
            } else {
                resolvedComponents.append(String(part))
            }
        }
        guard resolvedComponents.count >= targetComponents.count, resolvedComponents.starts(with: targetComponents) else {
            throw CloudSafetyError.externalSymbolicLink(linkURL)
        }
        let canonicalLinkTarget: String
        do {
            canonicalLinkTarget = try backend.resolvedPath(for: linkURL)
        } catch {
            throw CloudSafetyError.invalidSymbolicLink(linkURL)
        }
        let canonicalComponents = URL(fileURLWithPath: canonicalLinkTarget).pathComponents
        let canonicalRootComponents = URL(fileURLWithPath: targetCanonical).pathComponents
        guard canonicalComponents.count >= canonicalRootComponents.count,
              canonicalComponents.starts(with: canonicalRootComponents) else {
            throw CloudSafetyError.externalSymbolicLink(linkURL)
        }
    }

    static func sameContentsAfterChange(_ original: TreeSnapshot, _ current: TreeSnapshot) -> Bool {
        guard original.entries.count == current.entries.count else {
            return false
        }
        for (before, after) in zip(original.entries, current.entries) {
            guard before.relativePath == after.relativePath,
                  before.mode == after.mode,
                  before.device == after.device,
                  before.inode == after.inode else {
                return false
            }
            switch before.fileType {
            case UInt16(S_IFREG):
                guard before.size == after.size,
                      before.modificationSeconds == after.modificationSeconds,
                      before.modificationNanoseconds == after.modificationNanoseconds else {
                    return false
                }
            case UInt16(S_IFLNK):
                guard before.linkTarget == after.linkTarget else {
                    return false
                }
            default:
                break
            }
        }
        return true
    }

    static let sensitiveNames: Set<String> = [
        ".git", ".svn", ".hg", ".bzr",
        ".ssh", ".gnupg", ".aws", ".kube",
        ".env", ".envrc", ".npmrc", ".netrc", ".pypirc",
        ".git-credentials", ".htpasswd", ".pgpass", ".password-store",
        "id_rsa", "id_dsa", "id_ecdsa", "id_ed25519",
        "credentials.json", "secrets.json", "secrets.yml", "secrets.yaml",
    ]

    static let sensitiveExtensions: Set<String> = [
        "pem", "key", "p12", "pfx", "p8", "mobileprovision", "provisionprofile",
        "keychain", "keychain-db", "jks", "keystore", "ppk", "gpg", "kdbx", "ovpn",
        "db", "db3", "db-wal", "db-shm", "sqlite", "sqlite3", "sqlite-wal", "sqlite-shm",
        "sqlite-journal", "mdb", "accdb", "ldb", "mdf", "ldf", "dbf", "realm", "parquet",
    ]

    static let packageExtensions: Set<String> = [
        "app", "framework", "bundle", "plugin", "appex", "xpc", "kext",
        "prefpane", "qlgenerator", "saver", "workflow", "scptd",
        "xcodeproj", "xcworkspace", "playground", "rtfd",
        "pages", "numbers", "key", "photoslibrary", "tvlibrary", "musiclibrary",
        "fcpbundle", "logicx", "band",
    ]

    static func isSensitiveName(_ name: String) -> Bool {
        let lower = name.lowercased()
        if sensitiveNames.contains(lower) || CacheScanner.isProtectedName(name) {
            return true
        }
        if lower.hasPrefix(".env.") {
            return true
        }
        if lower.hasPrefix("id_rsa") || lower.hasPrefix("id_dsa") || lower.hasPrefix("id_ecdsa") || lower.hasPrefix("id_ed25519") {
            return true
        }
        let fileExtension = (lower as NSString).pathExtension
        return sensitiveExtensions.contains(fileExtension)
    }

    static func isPackageName(_ name: String) -> Bool {
        let fileExtension = (name.lowercased() as NSString).pathExtension
        return packageExtensions.contains(fileExtension) || CacheScanner.isBundleName(name)
    }
}

public enum CloudSafety {
    public static func identity(_ url: URL) throws -> String {
        let backend = CloudSafetyTestHooks.backend ?? LiveCloudSafetyBackend.shared
        return try CloudSafetyEngine(backend: backend).identity(for: url)
    }

    public static func validateRoot(_ root: URL) throws {
        let backend = CloudSafetyTestHooks.backend ?? LiveCloudSafetyBackend.shared
        _ = try CloudSafetyEngine(backend: backend).validateRoot(root)
    }

    public static func isExcluded(_ url: URL) -> Bool? {
        let backend = CloudSafetyTestHooks.backend ?? LiveCloudSafetyBackend.shared
        return CloudSafetyEngine(backend: backend).isExcluded(url)
    }

    public static func change(
        root: URL,
        target: URL,
        identity: String,
        excluding: Bool,
        automatic: Bool,
        backup: BackupMode
    ) throws -> URL? {
        let backend = CloudSafetyTestHooks.backend ?? LiveCloudSafetyBackend.shared
        return try CloudSafetyEngine(backend: backend).change(
            root: root,
            target: target,
            identity: identity,
            excluding: excluding,
            automatic: automatic,
            backup: backup
        )
    }
}
