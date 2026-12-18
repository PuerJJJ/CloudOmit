import Darwin
import Foundation

public enum BackupMode: String, Codable, CaseIterable, Sendable {
    case off
    case manual
    case always
}

public enum BackupError: LocalizedError, Equatable, Sendable {
    case failed(chinese: String, english: String)

    public var errorDescription: String? {
        switch self {
        case .failed(let chinese, let english):
            return "\(chinese)\n\(english)"
        }
    }
}

public enum BackupStore {
    private enum EntryKind: Equatable, Sendable {
        case directory
        case regularFile
        case symbolicLink
    }

    private enum TreeRole {
        case source
        case destination
    }

    private enum DestinationPolicy {
        case managed
        case injected
    }

    private struct Entry: Equatable, Sendable {
        let relativePath: String
        let kind: EntryKind
        let permissions: UInt16
        let size: Int64?
        let linkTarget: String?
    }

    private struct FileState: Equatable, Sendable {
        let kind: EntryKind
        let permissions: UInt16
        let device: UInt64
        let inode: UInt64
        let referenceCount: UInt64
        let flags: UInt32
        let size: Int64
        let modificationSeconds: Int64
        let modificationNanoseconds: Int64
        let changeSeconds: Int64
        let changeNanoseconds: Int64
    }

    private struct SourceRecord: Equatable, Sendable {
        let entry: Entry
        let state: FileState
    }

    private struct TreeSnapshot: Equatable, Sendable {
        let rootState: FileState
        let records: [SourceRecord]
    }

    public static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("CloudOmit", isDirectory: true)
            .appendingPathComponent("Backups", isDirectory: true)
            .standardizedFileURL
    }

    public static func copy(_ source: URL) throws -> URL {
        try performCopy(source: source, backupRoot: directory, policy: .managed, afterCopy: nil)
    }

    static func copy(_ source: URL, into backupRoot: URL) throws -> URL {
        try performCopy(source: source, backupRoot: backupRoot, policy: .injected, afterCopy: nil)
    }

    static func copy(
        _ source: URL,
        into backupRoot: URL,
        afterCopy: ((_ source: URL, _ destination: URL) throws -> Void)?
    ) throws -> URL {
        try performCopy(source: source, backupRoot: backupRoot, policy: .injected, afterCopy: afterCopy)
    }

    private static func performCopy(
        source: URL,
        backupRoot: URL,
        policy: DestinationPolicy,
        afterCopy: ((_ source: URL, _ destination: URL) throws -> Void)?
    ) throws -> URL {
        let sourceURL = try validateSourceRoot(source)
        let requestedBackupRoot = backupRoot.standardizedFileURL
        guard requestedBackupRoot.isFileURL, requestedBackupRoot.path.hasPrefix("/") else {
            throw failure(
                chinese: "备份失败：备份目标必须是绝对文件 URL。",
                english: "Backup failed: the backup destination must be an absolute file URL."
            )
        }
        try rejectDestinationInsideSource(source: sourceURL, backupRoot: requestedBackupRoot)
        let sourceSnapshot = try buildTreeSnapshot(root: sourceURL, role: .source)
        let preparedBackupRoot = try prepareDestinationRoot(requestedBackupRoot, policy: policy)
        let destinationURL = try createUniqueBackupDirectory(in: preparedBackupRoot)
        try copyEntries(from: sourceURL, to: destinationURL, snapshot: sourceSnapshot)
        if let afterCopy {
            try afterCopy(sourceURL, destinationURL)
        }
        let sourceAfter: TreeSnapshot
        do {
            sourceAfter = try buildTreeSnapshot(root: sourceURL, role: .source)
        } catch {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "复制期间源文件夹发生变化或无法继续验证",
                englishDetail: "the source folder changed or could not be revalidated during copy"
            )
        }
        guard sourceAfter == sourceSnapshot else {
            let changedPath = firstChangedPath(before: sourceSnapshot, after: sourceAfter, rootPath: sourceURL.path)
            throw sourceChangedError(
                path: changedPath,
                chineseDetail: "源文件夹在复制期间发生了变化",
                englishDetail: "the source folder changed during copy"
            )
        }
        let destinationSnapshot = try buildTreeSnapshot(root: destinationURL, role: .destination)
        guard destinationSnapshot.rootState.kind == .directory,
              destinationSnapshot.rootState.permissions == 0o700 else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "备份根目录必须是非符号链接的 0700 文件夹",
                englishDetail: "the backup root must be a non-symlink directory with permissions 0700"
            )
        }
        let expectedEntries = sourceSnapshot.records.map { record in record.entry }
        let actualEntries = destinationSnapshot.records.map { record in record.entry }
        guard actualEntries == expectedEntries else {
            let detail = manifestDifference(expected: expectedEntries, actual: actualEntries)
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "相对路径清单、权限、大小或符号链接目标不一致（\(detail)）",
                englishDetail: "the relative manifest, permissions, sizes, or symbolic-link targets differ (\(detail))"
            )
        }
        for record in sourceSnapshot.records where record.entry.kind == .regularFile {
            let sourceFileURL = urlForRelativePath(record.entry.relativePath, root: sourceURL)
            let destinationFileURL = urlForRelativePath(record.entry.relativePath, root: destinationURL)
            try compareRegularFile(
                sourceURL: sourceFileURL,
                destinationURL: destinationFileURL,
                record: record
            )
        }
        try validateDestinationDirectory(destinationURL)
        let finalRawInfo = rawLinkInfo(at: destinationURL)
        guard let finalInfo = finalRawInfo.info,
              let finalKind = entryKind(from: finalInfo.st_mode),
              finalKind == .directory,
              permissions(from: finalInfo.st_mode) == 0o700 else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "备份完成后的目标根目录状态无效",
                englishDetail: "the destination root state is invalid after verification"
            )
        }
        return destinationURL
    }

    private static func validateSourceRoot(_ requestedURL: URL) throws -> URL {
        guard requestedURL.isFileURL, requestedURL.path.hasPrefix("/") else {
            throw failure(
                chinese: "备份失败：备份源必须是本地文件 URL。",
                english: "Backup failed: the source must be a local file URL."
            )
        }
        let sourceURL = requestedURL.standardizedFileURL
        let rawRootInfo = rawLinkInfo(at: sourceURL)
        guard let rootInfo = rawRootInfo.info else {
            let systemMessage = errorText(for: rawRootInfo.code)
            throw failure(
                chinese: "备份失败：备份源“\(sourceURL.path)”不存在或无法访问（\(systemMessage)）。",
                english: "Backup failed: source “\(sourceURL.path)” is missing or inaccessible (\(systemMessage))."
            )
        }
        guard let rootKind = entryKind(from: rootInfo.st_mode) else {
            throw failure(
                chinese: "备份失败：备份源“\(sourceURL.path)”不是受支持的普通文件夹。",
                english: "Backup failed: source “\(sourceURL.path)” is not a supported regular folder."
            )
        }
        if rootKind == .symbolicLink {
            throw failure(
                chinese: "备份失败：备份源根目录不能是符号链接：“\(sourceURL.path)”。",
                english: "Backup failed: the source root must not be a symbolic link: “\(sourceURL.path)”."
            )
        }
        guard rootKind == .directory else {
            throw failure(
                chinese: "备份失败：备份源必须是文件夹：“\(sourceURL.path)”。",
                english: "Backup failed: the source must be a folder: “\(sourceURL.path)”."
            )
        }
        if isDatalessItem(at: sourceURL, info: rootInfo) {
            throw failure(
                chinese: "备份失败：备份源根目录尚未完整下载到本地（dataless）：“\(sourceURL.path)”。",
                english: "Backup failed: the source root is dataless or not fully downloaded: “\(sourceURL.path)”."
            )
        }
        let values: URLResourceValues
        do {
            values = try sourceURL.resourceValues(forKeys: [.volumeIsLocalKey])
        } catch {
            throw failure(
                chinese: "备份失败：无法确认备份源位于本地卷：“\(sourceURL.path)”（\(error.localizedDescription)）。",
                english: "Backup failed: cannot confirm that the source is on a local volume: “\(sourceURL.path)” (\(error.localizedDescription))."
            )
        }
        guard values.volumeIsLocal == true else {
            throw failure(
                chinese: "备份失败：备份源必须位于本地磁盘卷：“\(sourceURL.path)”。",
                english: "Backup failed: the source must be on a local disk volume: “\(sourceURL.path)”."
            )
        }
        return sourceURL
    }

    private static func rejectDestinationInsideSource(source: URL, backupRoot: URL) throws {
        let sourceStandardized = source.standardizedFileURL
        let backupStandardized = backupRoot.standardizedFileURL
        let lexicalOverlap = isSameOrDescendant(backupStandardized, of: sourceStandardized)
        let resolvedSource = URL(fileURLWithPath: canonicalPath(for: sourceStandardized))
        let resolvedBackup = URL(fileURLWithPath: canonicalPath(for: backupStandardized))
        let resolvedOverlap = isSameOrDescendant(resolvedBackup, of: resolvedSource)
        if lexicalOverlap || resolvedOverlap {
            throw failure(
                chinese: "备份失败：备份目标不能位于备份源内部或与其相同：“\(backupRoot.path)”。",
                english: "Backup failed: the backup destination must not be inside or equal to the source: “\(backupRoot.path)”."
            )
        }
    }

    private static func canonicalPath(for itemURL: URL) -> String {
        var existingURL = itemURL.standardizedFileURL
        var missingComponents: [String] = []
        while rawLinkInfo(at: existingURL).info == nil {
            let parentURL = existingURL.deletingLastPathComponent().standardizedFileURL
            if parentURL.path == existingURL.path {
                break
            }
            missingComponents.insert(existingURL.lastPathComponent, at: 0)
            existingURL = parentURL
        }
        var resolvedURL = existingURL.resolvingSymlinksInPath().standardizedFileURL
        for component in missingComponents {
            resolvedURL.appendPathComponent(component, isDirectory: false)
        }
        return resolvedURL.standardizedFileURL.path
    }

    private static func prepareDestinationRoot(
        _ requestedRoot: URL,
        policy: DestinationPolicy
    ) throws -> URL {
        let backupRoot = requestedRoot.standardizedFileURL
        guard backupRoot.isFileURL, backupRoot.path.hasPrefix("/"), backupRoot.path != "/" else {
            throw failure(
                chinese: "备份失败：备份根目录不能是文件系统根目录或非绝对路径。",
                english: "Backup failed: the backup root cannot be the filesystem root or a non-absolute path."
            )
        }
        try validateNoSymlinksInPath(to: backupRoot)
        try rejectKnownCloudLocation(backupRoot)
        let preparedRoot: URL
        switch policy {
        case .managed:
            preparedRoot = try prepareManagedBackupRoot(backupRoot)
        case .injected:
            preparedRoot = try prepareInjectedBackupRoot(backupRoot)
        }
        try validateDestinationDirectory(preparedRoot)
        return preparedRoot
    }

    private static func prepareManagedBackupRoot(_ backupRoot: URL) throws -> URL {
        let expectedRoot = directory.standardizedFileURL
        guard backupRoot.path == expectedRoot.path else {
            throw failure(
                chinese: "备份失败：受管备份根目录路径不匹配。",
                english: "Backup failed: the managed backup root path does not match."
            )
        }
        let fileManager = FileManager.default
        let homeURL = fileManager.homeDirectoryForCurrentUser.standardizedFileURL
        try validateDestinationDirectory(homeURL)
        let components: [(name: String, enforcePrivate: Bool)] = [
            ("Library", false),
            ("Application Support", false),
            ("CloudOmit", true),
            ("Backups", true)
        ]
        var currentURL = homeURL
        for component in components {
            currentURL = currentURL.appendingPathComponent(component.name, isDirectory: true)
            let rawInfo = rawLinkInfo(at: currentURL)
            if let info = rawInfo.info {
                guard let kind = entryKind(from: info.st_mode) else {
                    throw failure(
                        chinese: "备份失败：备份目标路径“\(currentURL.path)”不是受支持的文件夹。",
                        english: "Backup failed: destination path “\(currentURL.path)” is not a supported folder."
                    )
                }
                if kind == .symbolicLink {
                    throw destinationPathSymlinkError(path: currentURL.path)
                }
                guard kind == .directory else {
                    throw failure(
                        chinese: "备份失败：备份目标路径“\(currentURL.path)”不是文件夹。",
                        english: "Backup failed: destination path “\(currentURL.path)” is not a folder."
                    )
                }
                try validateDestinationDirectory(currentURL)
            } else if rawInfo.code == ENOENT {
                try createDirectoryExclusive(at: currentURL, permissions: 0o700)
                try validateDestinationDirectory(currentURL)
            } else {
                throw posixFailure(
                    chineseAction: "检查目标目录",
                    englishAction: "inspecting destination directory",
                    path: currentURL.path,
                    code: rawInfo.code
                )
            }
            if component.enforcePrivate {
                try setDirectoryPermissions(0o700, at: currentURL)
            }
        }
        return currentURL.standardizedFileURL
    }

    private static func prepareInjectedBackupRoot(_ backupRoot: URL) throws -> URL {
        let rawInfo = rawLinkInfo(at: backupRoot)
        if let info = rawInfo.info {
            guard let kind = entryKind(from: info.st_mode) else {
                throw failure(
                    chinese: "备份失败：备份根目录“\(backupRoot.path)”不是受支持的文件夹。",
                    english: "Backup failed: backup root “\(backupRoot.path)” is not a supported folder."
                )
            }
            if kind == .symbolicLink {
                throw destinationPathSymlinkError(path: backupRoot.path)
            }
            guard kind == .directory else {
                throw failure(
                    chinese: "备份失败：备份根目录“\(backupRoot.path)”不是文件夹。",
                    english: "Backup failed: backup root “\(backupRoot.path)” is not a folder."
                )
            }
        } else if rawInfo.code == ENOENT {
            try createDirectoryExclusive(at: backupRoot, permissions: 0o700)
        } else {
            throw posixFailure(
                chineseAction: "检查目标根目录",
                englishAction: "inspecting destination root",
                path: backupRoot.path,
                code: rawInfo.code
            )
        }
        try validateDestinationDirectory(backupRoot)
        return backupRoot
    }

    private static func createUniqueBackupDirectory(in backupRoot: URL) throws -> URL {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let identifier = UUID().uuidString.lowercased()
        let directoryName = "Backup-\(timestamp)-\(identifier)"
        let destinationURL = backupRoot.appendingPathComponent(directoryName, isDirectory: true)
        try createDirectoryExclusive(at: destinationURL, permissions: 0o700)
        try setDirectoryPermissions(0o700, at: destinationURL)
        try validateDestinationDirectory(destinationURL)
        let rawInfo = rawLinkInfo(at: destinationURL)
        guard let info = rawInfo.info,
              let kind = entryKind(from: info.st_mode),
              kind == .directory,
              permissions(from: info.st_mode) == 0o700 else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "新备份目录不是非符号链接的 0700 文件夹",
                englishDetail: "the new backup directory is not a non-symlink 0700 folder"
            )
        }
        return destinationURL
    }

    private static func createDirectoryExclusive(at directoryURL: URL, permissions: UInt16) throws {
        let existing = rawLinkInfo(at: directoryURL)
        if existing.info != nil {
            throw destinationExistsError(path: directoryURL.path)
        }
        if existing.code != ENOENT {
            throw posixFailure(
                chineseAction: "检查目标目录",
                englishAction: "inspecting destination directory",
                path: directoryURL.path,
                code: existing.code
            )
        }
        do {
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: false,
                attributes: [.posixPermissions: NSNumber(value: permissions)]
            )
        } catch {
            throw failure(
                chinese: "备份失败：无法创建目标目录“\(directoryURL.path)”（\(error.localizedDescription)）。",
                english: "Backup failed: cannot create destination directory “\(directoryURL.path)” (\(error.localizedDescription))."
            )
        }
    }

    private static func validateNoSymlinksInPath(to itemURL: URL) throws {
        let standardizedURL = itemURL.standardizedFileURL
        guard standardizedURL.isFileURL, standardizedURL.path.hasPrefix("/") else {
            throw failure(
                chinese: "备份失败：目标路径必须是绝对文件 URL。",
                english: "Backup failed: the destination path must be an absolute file URL."
            )
        }
        let components = standardizedURL.pathComponents
        guard components.first == "/" else {
            throw failure(
                chinese: "备份失败：目标路径必须从文件系统根目录开始。",
                english: "Backup failed: the destination path must start at the filesystem root."
            )
        }
        var currentURL = URL(fileURLWithPath: "/", isDirectory: true)
        for index in 1..<components.count {
            currentURL.appendPathComponent(components[index], isDirectory: true)
            let rawInfo = rawLinkInfo(at: currentURL)
            guard let info = rawInfo.info else {
                if rawInfo.code == ENOENT {
                    break
                }
                throw posixFailure(
                    chineseAction: "检查目标路径",
                    englishAction: "inspecting destination path",
                    path: currentURL.path,
                    code: rawInfo.code
                )
            }
            guard let kind = entryKind(from: info.st_mode) else {
                throw failure(
                    chinese: "备份失败：目标路径中包含不受支持的项目“\(currentURL.path)”。",
                    english: "Backup failed: the destination path contains an unsupported item: “\(currentURL.path)”."
                )
            }
            if kind == .symbolicLink {
                if isAllowedSystemSymlink(currentURL) {
                    continue
                }
                throw destinationPathSymlinkError(path: currentURL.path)
            }
            if index < components.count - 1 && kind != .directory {
                throw failure(
                    chinese: "备份失败：目标路径中的父级项目“\(currentURL.path)”不是文件夹。",
                    english: "Backup failed: parent item “\(currentURL.path)” in the destination path is not a folder."
                )
            }
        }
    }

    private static func isAllowedSystemSymlink(_ itemURL: URL) -> Bool {
        let path = itemURL.standardizedFileURL.path
        return path == "/var" || path == "/tmp" || path == "/etc" || path == "/home"
    }

    private static func validateDestinationDirectory(_ directoryURL: URL) throws {
        let rawInfo = rawLinkInfo(at: directoryURL)
        guard let info = rawInfo.info else {
            throw failure(
                chinese: "备份失败：目标目录“\(directoryURL.path)”不存在或无法访问（\(errorText(for: rawInfo.code))）。",
                english: "Backup failed: destination directory “\(directoryURL.path)” is missing or inaccessible (\(errorText(for: rawInfo.code)))."
            )
        }
        guard let kind = entryKind(from: info.st_mode) else {
            throw failure(
                chinese: "备份失败：目标目录“\(directoryURL.path)”不是受支持的文件夹。",
                english: "Backup failed: destination directory “\(directoryURL.path)” is not a supported folder."
            )
        }
        if kind == .symbolicLink {
            throw destinationPathSymlinkError(path: directoryURL.path)
        }
        guard kind == .directory else {
            throw failure(
                chinese: "备份失败：目标路径“\(directoryURL.path)”不是文件夹。",
                english: "Backup failed: destination path “\(directoryURL.path)” is not a folder."
            )
        }
        if (info.st_flags & UInt32(SF_DATALESS)) != 0 {
            throw failure(
                chinese: "备份失败：目标目录“\(directoryURL.path)”位于 dataless 存储中。",
                english: "Backup failed: destination directory “\(directoryURL.path)” is dataless."
            )
        }
        try rejectKnownCloudLocation(directoryURL)
        if isUbiquitousItem(at: directoryURL) {
            throw failure(
                chinese: "备份失败：目标目录“\(directoryURL.path)”不能位于 iCloud 或其他云同步位置。",
                english: "Backup failed: destination directory “\(directoryURL.path)” must not be in iCloud or another cloud-synced location."
            )
        }
        let values: URLResourceValues
        do {
            values = try directoryURL.resourceValues(forKeys: [.volumeIsLocalKey])
        } catch {
            throw failure(
                chinese: "备份失败：无法确认目标目录位于本地卷：“\(directoryURL.path)”（\(error.localizedDescription)）。",
                english: "Backup failed: cannot confirm that the destination is on a local volume: “\(directoryURL.path)” (\(error.localizedDescription))."
            )
        }
        guard values.volumeIsLocal == true else {
            throw failure(
                chinese: "备份失败：目标目录必须位于本地磁盘卷：“\(directoryURL.path)”。",
                english: "Backup failed: the destination must be on a local disk volume: “\(directoryURL.path)”."
            )
        }
    }

    private static func rejectKnownCloudLocation(_ itemURL: URL) throws {
        if isInsideKnownCloudLocation(itemURL) {
            throw failure(
                chinese: "备份失败：目标不能位于 iCloud 云同步目录：“\(itemURL.path)”。",
                english: "Backup failed: the destination must not be inside an iCloud-synced directory: “\(itemURL.path)”."
            )
        }
    }

    private static func isInsideKnownCloudLocation(_ itemURL: URL) -> Bool {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let mobileDocumentsURL = homeURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Mobile Documents", isDirectory: true)
        let cloudStorageURL = homeURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("CloudStorage", isDirectory: true)
        let candidateURL = itemURL.standardizedFileURL
        let resolvedCandidateURL = candidateURL.resolvingSymlinksInPath().standardizedFileURL
        let cloudLocations = [
            mobileDocumentsURL,
            cloudStorageURL,
            mobileDocumentsURL.resolvingSymlinksInPath().standardizedFileURL,
            cloudStorageURL.resolvingSymlinksInPath().standardizedFileURL
        ]
        return cloudLocations.contains { cloudURL in
            isSameOrDescendant(candidateURL, of: cloudURL) || isSameOrDescendant(resolvedCandidateURL, of: cloudURL)
        }
    }

    private static func isSameOrDescendant(_ candidate: URL, of ancestor: URL) -> Bool {
        let candidateComponents = candidate.standardizedFileURL.pathComponents.map { component in
            component.lowercased()
        }
        let ancestorComponents = ancestor.standardizedFileURL.pathComponents.map { component in
            component.lowercased()
        }
        guard candidateComponents.count >= ancestorComponents.count else {
            return false
        }
        return Array(candidateComponents.prefix(ancestorComponents.count)) == ancestorComponents
    }

    private static func buildTreeSnapshot(root: URL, role: TreeRole) throws -> TreeSnapshot {
        let rawRootInfo = rawLinkInfo(at: root)
        guard let rootInfo = rawRootInfo.info else {
            throw treeFailure(
                role: role,
                path: root.path,
                chineseDetail: "不存在或无法访问（\(errorText(for: rawRootInfo.code))）",
                englishDetail: "is missing or inaccessible (\(errorText(for: rawRootInfo.code)))"
            )
        }
        guard let rootKind = entryKind(from: rootInfo.st_mode) else {
            throw treeFailure(
                role: role,
                path: root.path,
                chineseDetail: "不是受支持的文件夹",
                englishDetail: "is not a supported folder"
            )
        }
        if rootKind == .symbolicLink {
            throw treeFailure(
                role: role,
                path: root.path,
                chineseDetail: "根目录不能是符号链接",
                englishDetail: "the root must not be a symbolic link"
            )
        }
        guard rootKind == .directory else {
            throw treeFailure(
                role: role,
                path: root.path,
                chineseDetail: "根项目不是文件夹",
                englishDetail: "the root item is not a folder"
            )
        }
        try validateTreeEntry(
            info: rootInfo,
            kind: rootKind,
            itemURL: root,
            relativePath: ".",
            role: role
        )
        if role == .source {
            let values: URLResourceValues
            do {
                values = try root.resourceValues(forKeys: [.volumeIsLocalKey])
            } catch {
                throw treeFailure(
                    role: role,
                    path: root.path,
                    chineseDetail: "无法确认本地卷（\(error.localizedDescription)）",
                    englishDetail: "local volume could not be confirmed (\(error.localizedDescription))"
                )
            }
            guard values.volumeIsLocal == true else {
                throw treeFailure(
                    role: role,
                    path: root.path,
                    chineseDetail: "不在本地磁盘卷上",
                    englishDetail: "is not on a local disk volume"
                )
            }
        }
        let rootState = makeFileState(from: rootInfo, kind: rootKind)
        var records: [SourceRecord] = []
        try scanDirectory(
            directoryURL: root,
            relativePath: "",
            directoryState: rootState,
            expectedDevice: rootState.device,
            records: &records,
            role: role
        )
        try validateInternalSymbolicLinks(records: records, rootPath: root.path, role: role)
        records.sort { leftRecord, rightRecord in
            leftRecord.entry.relativePath < rightRecord.entry.relativePath
        }
        return TreeSnapshot(rootState: rootState, records: records)
    }

    private static func scanDirectory(
        directoryURL: URL,
        relativePath: String,
        directoryState: FileState,
        expectedDevice: UInt64,
        records: inout [SourceRecord],
        role: TreeRole
    ) throws {
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: nil,
                options: []
            )
        } catch {
            throw treeFailure(
                role: role,
                path: directoryURL.path,
                chineseDetail: "无法枚举目录内容（\(error.localizedDescription)）",
                englishDetail: "cannot enumerate directory contents (\(error.localizedDescription))"
            )
        }
        let sortedContents = contents.sorted { leftURL, rightURL in
            leftURL.lastPathComponent < rightURL.lastPathComponent
        }
        for childURL in sortedContents {
            let childName = childURL.lastPathComponent
            guard !childName.isEmpty, childName != ".", childName != "..", !childName.contains("/") else {
                throw treeFailure(
                    role: role,
                    path: childURL.path,
                    chineseDetail: "包含无效条目名称",
                    englishDetail: "contains an invalid entry name"
                )
            }
            let childRelativePath = relativePath.isEmpty ? childName : "\(relativePath)/\(childName)"
            let rawChildInfo = rawLinkInfo(at: childURL)
            guard let childInfo = rawChildInfo.info else {
                if role == .source {
                    throw sourceChangedError(
                        path: childURL.path,
                        chineseDetail: "扫描期间条目消失或无法访问",
                        englishDetail: "an entry disappeared or became inaccessible during scanning"
                    )
                }
                throw treeFailure(
                    role: role,
                    path: childURL.path,
                    chineseDetail: "条目不存在或无法访问（\(errorText(for: rawChildInfo.code))）",
                    englishDetail: "entry is missing or inaccessible (\(errorText(for: rawChildInfo.code)))"
                )
            }
            guard let childKind = entryKind(from: childInfo.st_mode) else {
                throw treeFailure(
                    role: role,
                    path: childURL.path,
                    chineseDetail: "包含不支持的文件类型",
                    englishDetail: "contains an unsupported file type"
                )
            }
            let childState = makeFileState(from: childInfo, kind: childKind)
            guard childState.device == expectedDevice else {
                throw treeFailure(
                    role: role,
                    path: childURL.path,
                    chineseDetail: "跨越了卷或挂载点边界",
                    englishDetail: "crosses a volume or mount-point boundary"
                )
            }
            try validateTreeEntry(
                info: childInfo,
                kind: childKind,
                itemURL: childURL,
                relativePath: childRelativePath,
                role: role
            )
            var linkTarget: String?
            if childKind == .symbolicLink {
                linkTarget = try readSymbolicLink(at: childURL, role: role)
                guard let target = linkTarget, !target.isEmpty else {
                    throw treeFailure(
                        role: role,
                        path: childURL.path,
                        chineseDetail: "符号链接目标为空",
                        englishDetail: "the symbolic-link target is empty"
                    )
                }
            }
            let entry = Entry(
                relativePath: childRelativePath,
                kind: childKind,
                permissions: childState.permissions,
                size: childKind == .regularFile ? childState.size : nil,
                linkTarget: linkTarget
            )
            records.append(SourceRecord(entry: entry, state: childState))
            if childKind == .directory {
                try scanDirectory(
                    directoryURL: childURL,
                    relativePath: childRelativePath,
                    directoryState: childState,
                    expectedDevice: expectedDevice,
                    records: &records,
                    role: role
                )
            }
        }
        let rawAfterInfo = rawLinkInfo(at: directoryURL)
        guard let afterInfo = rawAfterInfo.info,
              let afterKind = entryKind(from: afterInfo.st_mode),
              afterKind == .directory else {
            throw treeFailure(
                role: role,
                path: directoryURL.path,
                chineseDetail: "扫描期间目录被删除或替换",
                englishDetail: "the directory was removed or replaced during scanning"
            )
        }
        let afterState = makeFileState(from: afterInfo, kind: afterKind)
        guard afterState == directoryState else {
            if role == .source {
                throw sourceChangedError(
                    path: directoryURL.path,
                    chineseDetail: "扫描期间目录元数据或内容发生变化",
                    englishDetail: "directory metadata or contents changed during scanning"
                )
            }
            throw treeFailure(
                role: role,
                path: directoryURL.path,
                chineseDetail: "扫描期间目录元数据或内容发生变化",
                englishDetail: "directory metadata or contents changed during scanning"
            )
        }
    }

    private static func validateTreeEntry(
        info: Darwin.stat,
        kind: EntryKind,
        itemURL: URL,
        relativePath: String,
        role: TreeRole
    ) throws {
        if kind != .directory {
            let referenceCount = UInt64(info.st_nlink)
            if referenceCount != 1 {
                throw treeFailure(
                    role: role,
                    path: itemURL.path,
                    chineseDetail: "包含硬链接“\(relativePath)”",
                    englishDetail: "contains a hard link at “\(relativePath)”"
                )
            }
        }
        if (info.st_flags & UInt32(SF_DATALESS)) != 0 {
            throw treeFailure(
                role: role,
                path: itemURL.path,
                chineseDetail: "包含尚未完整下载到本地的 dataless 项目",
                englishDetail: "contains a dataless item"
            )
        }
        if kind != .symbolicLink {
            if isDatalessItem(at: itemURL, info: info) {
                throw treeFailure(
                    role: role,
                    path: itemURL.path,
                    chineseDetail: "包含尚未完整下载到本地的 dataless 项目",
                    englishDetail: "contains a dataless item"
                )
            }
            if role == .destination, isUbiquitousItem(at: itemURL) {
                throw treeFailure(
                    role: role,
                    path: itemURL.path,
                    chineseDetail: "位于 iCloud 或其他云同步位置",
                    englishDetail: "is inside iCloud or another cloud-synced location"
                )
            }
        }
    }

    private static func validateInternalSymbolicLinks(
        records: [SourceRecord],
        rootPath: String,
        role: TreeRole
    ) throws {
        var recordsByPath: [String: SourceRecord] = [:]
        for record in records {
            if recordsByPath[record.entry.relativePath] != nil {
                throw treeFailure(
                    role: role,
                    path: rootPath,
                    chineseDetail: "包含重复的相对路径“\(record.entry.relativePath)”",
                    englishDetail: "contains a duplicate relative path “\(record.entry.relativePath)”"
                )
            }
            recordsByPath[record.entry.relativePath] = record
        }
        for record in records where record.entry.kind == .symbolicLink {
            guard let target = record.entry.linkTarget, !target.isEmpty else {
                throw treeFailure(
                    role: role,
                    path: urlForRelativePath(record.entry.relativePath, root: URL(fileURLWithPath: rootPath)).path,
                    chineseDetail: "符号链接目标为空",
                    englishDetail: "contains an empty symbolic-link target"
                )
            }
            if target.hasPrefix("/") {
                throw treeFailure(
                    role: role,
                    path: urlForRelativePath(record.entry.relativePath, root: URL(fileURLWithPath: rootPath)).path,
                    chineseDetail: "包含绝对符号链接“\(target)”",
                    englishDetail: "contains an absolute symbolic link “\(target)”"
                )
            }
            if !symbolicLinkResolvesInsideRoot(
                linkPath: record.entry.relativePath,
                target: target,
                recordsByPath: recordsByPath
            ) {
                throw treeFailure(
                    role: role,
                    path: urlForRelativePath(record.entry.relativePath, root: URL(fileURLWithPath: rootPath)).path,
                    chineseDetail: "符号链接“\(target)”指向根目录之外、为失效链接或形成无法解析的循环",
                    englishDetail: "symbolic link “\(target)” escapes the root, is dangling, or forms an unresolvable cycle"
                )
            }
        }
    }

    private static func symbolicLinkResolvesInsideRoot(
        linkPath: String,
        target: String,
        recordsByPath: [String: SourceRecord]
    ) -> Bool {
        let maximumExpansions = 256
        let maximumComponents = 4096
        var resolvedComponents = linkPath.split(separator: "/").dropLast().map { component in
            String(component)
        }
        var pendingComponents = Array(pathSegments(of: target).reversed())
        var expansionCount = 0
        while let component = pendingComponents.popLast() {
            if component.isEmpty || component == "." {
                continue
            }
            if component == ".." {
                guard !resolvedComponents.isEmpty else {
                    return false
                }
                resolvedComponents.removeLast()
                continue
            }
            let candidateComponents = resolvedComponents + [component]
            let candidatePath = candidateComponents.joined(separator: "/")
            guard let candidateRecord = recordsByPath[candidatePath] else {
                return false
            }
            switch candidateRecord.entry.kind {
            case .symbolicLink:
                expansionCount += 1
                guard expansionCount <= maximumExpansions,
                      let nestedTarget = candidateRecord.entry.linkTarget,
                      !nestedTarget.isEmpty,
                      !nestedTarget.hasPrefix("/") else {
                    return false
                }
                let nestedComponents = pathSegments(of: nestedTarget)
                for nestedComponent in nestedComponents.reversed() {
                    pendingComponents.append(nestedComponent)
                }
            case .regularFile:
                guard pendingComponents.isEmpty else {
                    return false
                }
                resolvedComponents = candidateComponents
            case .directory:
                resolvedComponents = candidateComponents
            }
            if resolvedComponents.count > maximumComponents {
                return false
            }
        }
        if target.hasSuffix("/"), !resolvedComponents.isEmpty {
            let resolvedPath = resolvedComponents.joined(separator: "/")
            guard let resolvedRecord = recordsByPath[resolvedPath],
                  resolvedRecord.entry.kind == .directory else {
                return false
            }
        }
        return true
    }

    private static func pathSegments(of path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map { component in
            String(component)
        }
    }

    private static func copyEntries(
        from sourceRoot: URL,
        to destinationRoot: URL,
        snapshot: TreeSnapshot
    ) throws {
        let directoryRecords = snapshot.records
            .filter { record in record.entry.kind == .directory }
            .sorted { leftRecord, rightRecord in
                let leftDepth = pathDepth(leftRecord.entry.relativePath)
                let rightDepth = pathDepth(rightRecord.entry.relativePath)
                if leftDepth != rightDepth {
                    return leftDepth < rightDepth
                }
                return leftRecord.entry.relativePath < rightRecord.entry.relativePath
            }
        for record in directoryRecords {
            let destinationURL = urlForRelativePath(record.entry.relativePath, root: destinationRoot)
            try createDirectoryExclusive(at: destinationURL, permissions: 0o700)
        }
        let leafRecords = snapshot.records
            .filter { record in record.entry.kind != .directory }
            .sorted { leftRecord, rightRecord in
                leftRecord.entry.relativePath < rightRecord.entry.relativePath
            }
        for record in leafRecords {
            let sourceURL = urlForRelativePath(record.entry.relativePath, root: sourceRoot)
            let destinationURL = urlForRelativePath(record.entry.relativePath, root: destinationRoot)
            switch record.entry.kind {
            case .regularFile:
                try copyRegularFile(sourceURL: sourceURL, destinationURL: destinationURL, record: record)
            case .symbolicLink:
                try copySymbolicLink(sourceURL: sourceURL, destinationURL: destinationURL, record: record)
            case .directory:
                continue
            }
        }
        let permissionRecords = directoryRecords.sorted { leftRecord, rightRecord in
            let leftDepth = pathDepth(leftRecord.entry.relativePath)
            let rightDepth = pathDepth(rightRecord.entry.relativePath)
            if leftDepth != rightDepth {
                return leftDepth > rightDepth
            }
            return leftRecord.entry.relativePath > rightRecord.entry.relativePath
        }
        for record in permissionRecords {
            let destinationURL = urlForRelativePath(record.entry.relativePath, root: destinationRoot)
            try setDirectoryPermissions(record.entry.permissions, at: destinationURL)
        }
    }

    private static func copyRegularFile(
        sourceURL: URL,
        destinationURL: URL,
        record: SourceRecord
    ) throws {
        let sourceDescriptor: Int32
        do {
            sourceDescriptor = try openExistingDescriptor(
                at: sourceURL,
                flags: O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK,
                chineseAction: "读取备份源文件",
                englishAction: "opening source file"
            )
        } catch {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "复制前无法以只读且不跟随符号链接的方式打开文件",
                englishDetail: "the file could not be opened read-only without following symbolic links"
            )
        }
        defer {
            _ = Darwin.close(sourceDescriptor)
        }
        let openedSourceState = try descriptorState(
            for: sourceDescriptor,
            expectedKind: .regularFile,
            path: sourceURL.path,
            role: .source
        )
        guard openedSourceState == record.state else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "文件在复制前发生了变化",
                englishDetail: "the file changed before copying"
            )
        }
        let destinationDescriptor = try createExclusiveFileDescriptor(
            at: destinationURL,
            permissions: 0o600
        )
        defer {
            _ = Darwin.close(destinationDescriptor)
        }
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let bytesRead = try readIntoBuffer(
                descriptor: sourceDescriptor,
                buffer: &buffer,
                path: sourceURL.path,
                role: .source
            )
            if bytesRead == 0 {
                break
            }
            try writeBuffer(
                descriptor: destinationDescriptor,
                buffer: buffer,
                count: bytesRead,
                path: destinationURL.path
            )
        }
        let sourceStateAfter = try descriptorState(
            for: sourceDescriptor,
            expectedKind: .regularFile,
            path: sourceURL.path,
            role: .source
        )
        guard sourceStateAfter == record.state else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "文件在复制过程中发生了变化",
                englishDetail: "the file changed while being copied"
            )
        }
        guard Darwin.fchmod(destinationDescriptor, mode_t(record.entry.permissions)) == 0 else {
            let code = errno
            throw posixFailure(
                chineseAction: "设置目标文件权限",
                englishAction: "setting destination file permissions",
                path: destinationURL.path,
                code: code
            )
        }
        let destinationState = try descriptorState(
            for: destinationDescriptor,
            expectedKind: .regularFile,
            path: destinationURL.path,
            role: .destination
        )
        guard destinationState.permissions == record.entry.permissions,
              destinationState.referenceCount == 1,
              destinationState.size == record.state.size,
              (destinationState.flags & UInt32(SF_DATALESS)) == 0 else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "复制后的文件权限、大小、链接计数或 dataless 状态异常",
                englishDetail: "the copied file has invalid permissions, size, link count, or dataless state"
            )
        }
    }

    private static func copySymbolicLink(
        sourceURL: URL,
        destinationURL: URL,
        record: SourceRecord
    ) throws {
        let rawSourceInfo = rawLinkInfo(at: sourceURL)
        guard let sourceInfo = rawSourceInfo.info else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "复制前符号链接不存在或无法访问",
                englishDetail: "the symbolic link disappeared or became inaccessible before copying"
            )
        }
        guard let sourceKind = entryKind(from: sourceInfo.st_mode),
              sourceKind == .symbolicLink else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "条目在复制前不再是符号链接",
                englishDetail: "the entry is no longer a symbolic link"
            )
        }
        let sourceState = makeFileState(from: sourceInfo, kind: sourceKind)
        guard sourceState == record.state,
              let expectedTarget = record.entry.linkTarget else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "符号链接在复制前发生了变化",
                englishDetail: "the symbolic link changed before copying"
            )
        }
        let currentTarget = try readSymbolicLink(at: sourceURL, role: .source)
        guard currentTarget == expectedTarget else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "符号链接目标在复制前发生了变化",
                englishDetail: "the symbolic-link target changed before copying"
            )
        }
        let existingDestination = rawLinkInfo(at: destinationURL)
        if existingDestination.info != nil {
            throw destinationExistsError(path: destinationURL.path)
        }
        let symlinkResult = expectedTarget.withCString { targetPointer -> Int32 in
            destinationURL.withUnsafeFileSystemRepresentation { rawPath -> Int32 in
                guard let rawPath else {
                    return -1
                }
                return Darwin.symlink(targetPointer, rawPath)
            }
        }
        if symlinkResult != 0 {
            let code = errno
            if code == EEXIST {
                throw destinationExistsError(path: destinationURL.path)
            }
            throw posixFailure(
                chineseAction: "创建目标符号链接",
                englishAction: "creating destination symbolic link",
                path: destinationURL.path,
                code: code
            )
        }
        let destinationTarget = try readSymbolicLink(at: destinationURL, role: .destination)
        guard destinationTarget == expectedTarget else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "符号链接目标与源不一致",
                englishDetail: "the symbolic-link target does not match the source"
            )
        }
    }

    private static func compareRegularFile(
        sourceURL: URL,
        destinationURL: URL,
        record: SourceRecord
    ) throws {
        let sourceDescriptor: Int32
        do {
            sourceDescriptor = try openExistingDescriptor(
                at: sourceURL,
                flags: O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK,
                chineseAction: "校验时读取备份源文件",
                englishAction: "opening source file for verification"
            )
        } catch {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "校验时无法以只读且不跟随符号链接的方式打开文件",
                englishDetail: "the file could not be opened read-only without following symbolic links during verification"
            )
        }
        defer {
            _ = Darwin.close(sourceDescriptor)
        }
        let destinationDescriptor: Int32
        do {
            destinationDescriptor = try openExistingDescriptor(
                at: destinationURL,
                flags: O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK,
                chineseAction: "读取备份目标文件",
                englishAction: "opening destination file for verification"
            )
        } catch {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "无法以只读且不跟随符号链接的方式打开目标文件",
                englishDetail: "the destination file could not be opened read-only without following symbolic links"
            )
        }
        defer {
            _ = Darwin.close(destinationDescriptor)
        }
        let sourceState = try descriptorState(
            for: sourceDescriptor,
            expectedKind: .regularFile,
            path: sourceURL.path,
            role: .source
        )
        guard sourceState == record.state else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "校验前源文件发生了变化",
                englishDetail: "the source file changed before verification"
            )
        }
        let initialDestinationState = try descriptorState(
            for: destinationDescriptor,
            expectedKind: .regularFile,
            path: destinationURL.path,
            role: .destination
        )
        guard initialDestinationState.permissions == record.entry.permissions,
              initialDestinationState.referenceCount == 1,
              initialDestinationState.size == record.state.size,
              (initialDestinationState.flags & UInt32(SF_DATALESS)) == 0 else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "目标文件的大小、权限、链接计数或 dataless 状态不一致",
                englishDetail: "the destination file has mismatched size, permissions, link count, or dataless state"
            )
        }
        var sourceBuffer = [UInt8](repeating: 0, count: 64 * 1024)
        var destinationBuffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let sourceCount = try readIntoBuffer(
                descriptor: sourceDescriptor,
                buffer: &sourceBuffer,
                path: sourceURL.path,
                role: .source
            )
            let destinationCount = try readIntoBuffer(
                descriptor: destinationDescriptor,
                buffer: &destinationBuffer,
                path: destinationURL.path,
                role: .destination
            )
            guard sourceCount == destinationCount else {
                throw verificationError(
                    path: destinationURL.path,
                    chineseDetail: "文件内容字节数与源不一致",
                    englishDetail: "the file content length does not match the source byte for byte"
                )
            }
            if sourceCount == 0 {
                break
            }
            let buffersMatch = sourceBuffer.withUnsafeBytes { sourceBytes in
                destinationBuffer.withUnsafeBytes { destinationBytes in
                    guard let sourceAddress = sourceBytes.baseAddress,
                          let destinationAddress = destinationBytes.baseAddress else {
                        return false
                    }
                    return Darwin.memcmp(sourceAddress, destinationAddress, sourceCount) == 0
                }
            }
            guard buffersMatch else {
                throw verificationError(
                    path: destinationURL.path,
                    chineseDetail: "文件内容与源不是逐字节一致",
                    englishDetail: "the file content does not match the source byte for byte"
                )
            }
        }
        let sourceStateAfter = try descriptorState(
            for: sourceDescriptor,
            expectedKind: .regularFile,
            path: sourceURL.path,
            role: .source
        )
        guard sourceStateAfter == record.state else {
            throw sourceChangedError(
                path: sourceURL.path,
                chineseDetail: "逐字节校验期间源文件发生变化",
                englishDetail: "the source file changed during byte-for-byte verification"
            )
        }
        let destinationStateAfter = try descriptorState(
            for: destinationDescriptor,
            expectedKind: .regularFile,
            path: destinationURL.path,
            role: .destination
        )
        guard destinationStateAfter == initialDestinationState else {
            throw verificationError(
                path: destinationURL.path,
                chineseDetail: "逐字节校验期间目标文件发生变化",
                englishDetail: "the destination file changed during byte-for-byte verification"
            )
        }
    }

    private static func descriptorState(
        for descriptor: Int32,
        expectedKind: EntryKind,
        path: String,
        role: TreeRole
    ) throws -> FileState {
        var info = Darwin.stat()
        guard Darwin.fstat(descriptor, &info) == 0 else {
            let code = errno
            throw posixFailure(
                chineseAction: "读取文件描述符状态",
                englishAction: "reading file descriptor state",
                path: path,
                code: code
            )
        }
        guard let kind = entryKind(from: info.st_mode) else {
            throw treeFailure(
                role: role,
                path: path,
                chineseDetail: "不是受支持的文件类型",
                englishDetail: "has an unsupported file type"
            )
        }
        guard kind == expectedKind else {
            throw treeFailure(
                role: role,
                path: path,
                chineseDetail: "文件类型与预期不符",
                englishDetail: "the file type does not match the expected type"
            )
        }
        return makeFileState(from: info, kind: kind)
    }

    private static func openExistingDescriptor(
        at itemURL: URL,
        flags: Int32,
        chineseAction: String,
        englishAction: String
    ) throws -> Int32 {
        let descriptor = itemURL.withUnsafeFileSystemRepresentation { rawPath -> Int32 in
            guard let rawPath else {
                errno = EINVAL
                return -1
            }
            return Darwin.open(rawPath, flags, 0)
        }
        guard descriptor >= 0 else {
            let code = errno
            throw posixFailure(
                chineseAction: chineseAction,
                englishAction: englishAction,
                path: itemURL.path,
                code: code
            )
        }
        return descriptor
    }

    private static func createExclusiveFileDescriptor(
        at itemURL: URL,
        permissions: mode_t
    ) throws -> Int32 {
        let descriptor = itemURL.withUnsafeFileSystemRepresentation { rawPath -> Int32 in
            guard let rawPath else {
                errno = EINVAL
                return -1
            }
            return Darwin.open(
                rawPath,
                O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
                permissions
            )
        }
        guard descriptor >= 0 else {
            let code = errno
            if code == EEXIST {
                throw destinationExistsError(path: itemURL.path)
            }
            throw posixFailure(
                chineseAction: "创建目标文件",
                englishAction: "creating destination file",
                path: itemURL.path,
                code: code
            )
        }
        return descriptor
    }

    private static func readIntoBuffer(
        descriptor: Int32,
        buffer: inout [UInt8],
        path: String,
        role: TreeRole
    ) throws -> Int {
        var totalRead = 0
        while totalRead < buffer.count {
            let bytesRead = buffer.withUnsafeMutableBytes { rawBuffer -> Int in
                guard let baseAddress = rawBuffer.baseAddress else {
                    return 0
                }
                return Darwin.read(
                    descriptor,
                    baseAddress.advanced(by: totalRead),
                    rawBuffer.count - totalRead
                )
            }
            if bytesRead == 0 {
                return totalRead
            }
            if bytesRead > 0 {
                totalRead += bytesRead
                continue
            }
            let code = errno
            if code == EINTR {
                continue
            }
            if role == .source {
                throw sourceChangedError(
                    path: path,
                    chineseDetail: "读取源文件失败（\(errorText(for: code))）",
                    englishDetail: "reading the source file failed (\(errorText(for: code)))"
                )
            }
            throw verificationError(
                path: path,
                chineseDetail: "读取目标文件失败（\(errorText(for: code))）",
                englishDetail: "reading the destination file failed (\(errorText(for: code)))"
            )
        }
        return totalRead
    }

    private static func writeBuffer(
        descriptor: Int32,
        buffer: [UInt8],
        count: Int,
        path: String
    ) throws {
        try buffer.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else {
                throw posixFailure(
                    chineseAction: "写入目标文件",
                    englishAction: "writing destination file",
                    path: path,
                    code: EIO
                )
            }
            var written = 0
            while written < count {
                let result = Darwin.write(
                    descriptor,
                    baseAddress.advanced(by: written),
                    count - written
                )
                if result < 0 {
                    let code = errno
                    if code == EINTR {
                        continue
                    }
                    throw posixFailure(
                        chineseAction: "写入目标文件",
                        englishAction: "writing destination file",
                        path: path,
                        code: code
                    )
                }
                if result == 0 {
                    throw posixFailure(
                        chineseAction: "写入目标文件",
                        englishAction: "writing destination file",
                        path: path,
                        code: EIO
                    )
                }
                written += result
            }
        }
    }

    private static func setDirectoryPermissions(_ expectedPermissions: UInt16, at directoryURL: URL) throws {
        let rawInfo = rawLinkInfo(at: directoryURL)
        guard let info = rawInfo.info,
              let kind = entryKind(from: info.st_mode),
              kind == .directory else {
            throw verificationError(
                path: directoryURL.path,
                chineseDetail: "无法在设置权限前确认目标是非符号链接文件夹",
                englishDetail: "the destination is not a non-symlink directory before setting permissions"
            )
        }
        let descriptor = try openExistingDescriptor(
            at: directoryURL,
            flags: O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC,
            chineseAction: "打开目标目录以设置权限",
            englishAction: "opening destination directory to set permissions"
        )
        defer {
            _ = Darwin.close(descriptor)
        }
        guard Darwin.fchmod(descriptor, mode_t(expectedPermissions)) == 0 else {
            let code = errno
            throw posixFailure(
                chineseAction: "设置目标目录权限",
                englishAction: "setting destination directory permissions",
                path: directoryURL.path,
                code: code
            )
        }
        var afterInfo = Darwin.stat()
        guard Darwin.fstat(descriptor, &afterInfo) == 0 else {
            let code = errno
            throw posixFailure(
                chineseAction: "验证目标目录权限",
                englishAction: "verifying destination directory permissions",
                path: directoryURL.path,
                code: code
            )
        }
        guard permissions(from: afterInfo.st_mode) == expectedPermissions else {
            throw verificationError(
                path: directoryURL.path,
                chineseDetail: "目标目录权限与预期不一致",
                englishDetail: "the destination directory permissions do not match the expected value"
            )
        }
    }

    private static func readSymbolicLink(at itemURL: URL, role: TreeRole) throws -> String {
        do {
            return try FileManager.default.destinationOfSymbolicLink(atPath: itemURL.path)
        } catch {
            throw treeFailure(
                role: role,
                path: itemURL.path,
                chineseDetail: "无法读取符号链接目标（\(error.localizedDescription)）",
                englishDetail: "cannot read the symbolic-link target (\(error.localizedDescription))"
            )
        }
    }

    private static func entryKind(from mode: mode_t) -> EntryKind? {
        switch mode & mode_t(S_IFMT) {
        case mode_t(S_IFDIR):
            return .directory
        case mode_t(S_IFREG):
            return .regularFile
        case mode_t(S_IFLNK):
            return .symbolicLink
        default:
            return nil
        }
    }

    private static func permissions(from mode: mode_t) -> UInt16 {
        UInt16(mode & mode_t(0o7777))
    }

    private static func makeFileState(from info: Darwin.stat, kind: EntryKind) -> FileState {
        FileState(
            kind: kind,
            permissions: permissions(from: info.st_mode),
            device: UInt64(info.st_dev),
            inode: UInt64(info.st_ino),
            referenceCount: UInt64(info.st_nlink),
            flags: UInt32(info.st_flags),
            size: Int64(info.st_size),
            modificationSeconds: Int64(info.st_mtimespec.tv_sec),
            modificationNanoseconds: Int64(info.st_mtimespec.tv_nsec),
            changeSeconds: Int64(info.st_ctimespec.tv_sec),
            changeNanoseconds: Int64(info.st_ctimespec.tv_nsec)
        )
    }

    private static func rawLinkInfo(at itemURL: URL) -> (info: Darwin.stat?, code: Int32) {
        var info = Darwin.stat()
        var failureCode: Int32 = 0
        let succeeded: Bool = itemURL.withUnsafeFileSystemRepresentation { rawPath in
            guard let rawPath else {
                failureCode = EINVAL
                return false
            }
            if Darwin.lstat(rawPath, &info) == 0 {
                return true
            }
            failureCode = errno
            return false
        }
        if succeeded {
            return (info, 0)
        }
        return (nil, failureCode)
    }

    private static func isDatalessItem(at itemURL: URL, info: Darwin.stat) -> Bool {
        if (info.st_flags & UInt32(SF_DATALESS)) != 0 {
            return true
        }
        guard isUbiquitousItem(at: itemURL) else {
            return false
        }
        let values = try? itemURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        guard let status = values?.ubiquitousItemDownloadingStatus else {
            return true
        }
        return status != .current && status != .downloaded
    }

    private static func isUbiquitousItem(at itemURL: URL) -> Bool {
        if let values = try? itemURL.resourceValues(forKeys: [.isUbiquitousItemKey]),
           values.isUbiquitousItem == true {
            return true
        }
        return FileManager.default.isUbiquitousItem(at: itemURL)
    }

    private static func pathDepth(_ relativePath: String) -> Int {
        relativePath.split(separator: "/").count
    }

    private static func urlForRelativePath(_ relativePath: String, root: URL) -> URL {
        var resultURL = root
        for component in relativePath.split(separator: "/", omittingEmptySubsequences: true) {
            resultURL.appendPathComponent(String(component), isDirectory: false)
        }
        return resultURL
    }

    private static func firstChangedPath(
        before: TreeSnapshot,
        after: TreeSnapshot,
        rootPath: String
    ) -> String {
        if before.rootState != after.rootState {
            return rootPath
        }
        let sharedCount = min(before.records.count, after.records.count)
        for index in 0..<sharedCount {
            let beforeRecord = before.records[index]
            let afterRecord = after.records[index]
            if beforeRecord != afterRecord {
                if beforeRecord.entry.relativePath == afterRecord.entry.relativePath {
                    return (rootPath as NSString)
                        .appendingPathComponent(beforeRecord.entry.relativePath)
                }
                return rootPath
            }
        }
        if before.records.count != after.records.count {
            let largerRecords: [SourceRecord]
            let smallerRecords: [SourceRecord]
            if after.records.count > before.records.count {
                largerRecords = after.records
                smallerRecords = before.records
            } else {
                largerRecords = before.records
                smallerRecords = after.records
            }
            let smallerPaths = Set(smallerRecords.map { record in record.entry.relativePath })
            for record in largerRecords where !smallerPaths.contains(record.entry.relativePath) {
                return (rootPath as NSString).appendingPathComponent(record.entry.relativePath)
            }
        }
        return rootPath
    }

    private static func manifestDifference(
        expected: [Entry],
        actual: [Entry]
    ) -> String {
        if expected.count != actual.count {
            return "entry count \(expected.count) != \(actual.count)"
        }
        let sharedCount = min(expected.count, actual.count)
        for index in 0..<sharedCount where expected[index] != actual[index] {
            return "path \(expected[index].relativePath) / \(actual[index].relativePath)"
        }
        return "manifest order"
    }

    private static func treeFailure(
        role: TreeRole,
        path: String,
        chineseDetail: String,
        englishDetail: String
    ) -> BackupError {
        switch role {
        case .source:
            return failure(
                chinese: "备份源无效：“\(path)”\(chineseDetail)。",
                english: "Backup source is invalid at “\(path)”: \(englishDetail)."
            )
        case .destination:
            return verificationError(
                path: path,
                chineseDetail: chineseDetail,
                englishDetail: englishDetail
            )
        }
    }

    private static func failure(chinese: String, english: String) -> BackupError {
        BackupError.failed(chinese: chinese, english: english)
    }

    private static func sourceChangedError(
        path: String,
        chineseDetail: String,
        englishDetail: String
    ) -> BackupError {
        failure(
            chinese: "备份已取消：源项目“\(path)”发生变化（\(chineseDetail)）。",
            english: "Backup cancelled: source item “\(path)” changed (\(englishDetail))."
        )
    }

    private static func verificationError(
        path: String,
        chineseDetail: String,
        englishDetail: String
    ) -> BackupError {
        failure(
            chinese: "备份校验失败：“\(path)”\(chineseDetail)。",
            english: "Backup verification failed at “\(path)”: \(englishDetail)."
        )
    }

    private static func destinationExistsError(path: String) -> BackupError {
        failure(
            chinese: "备份已停止：目标已存在，拒绝覆盖“\(path)”。",
            english: "Backup stopped: destination already exists; refusing to overwrite “\(path)”."
        )
    }

    private static func destinationPathSymlinkError(path: String) -> BackupError {
        failure(
            chinese: "备份失败：目标根目录路径不得包含符号链接：“\(path)”。",
            english: "Backup failed: the destination root path must not contain a symbolic link: “\(path)”."
        )
    }

    private static func posixFailure(
        chineseAction: String,
        englishAction: String,
        path: String,
        code: Int32
    ) -> BackupError {
        let systemMessage = errorText(for: code)
        return failure(
            chinese: "备份失败：\(chineseAction)“\(path)”时出错（\(code)：\(systemMessage)）。",
            english: "Backup failed: \(englishAction) “\(path)” (error \(code): \(systemMessage))."
        )
    }

    private static func errorText(for code: Int32) -> String {
        guard let pointer = strerror(code) else {
            return "error \(code)"
        }
        return String(cString: pointer)
    }
}
