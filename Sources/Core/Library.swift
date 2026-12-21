import Darwin
import Foundation

public struct Project: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let url: URL
    public var rules = CacheRules.defaults
    public var custom: [String] = []
    public var specifiedFolders: Set<String>?
    public var automatic = false
    public var seen: Set<String> = []
    public var knownIdentities: Set<String> = []
    public var managed: [String: String] = [:]
    public var exceptions: Set<String> = []

    public init(url: URL, id: String) {
        self.url = url.standardizedFileURL
        self.id = id
    }

    public func key(for target: URL) -> String? {
        guard Containment.child(target, of: url) else { return nil }
        let relative = target.standardizedFileURL.pathComponents.dropFirst(url.pathComponents.count)
        guard !relative.isEmpty, !relative.contains("..") else { return nil }
        return relative.joined(separator: "/")
    }

    public func exempts(_ key: String) -> Bool {
        exceptions.contains { key == $0 || key.hasPrefix($0 + "/") || $0.hasPrefix(key + "/") }
    }

    public mutating func record(_ key: String, identity: String, excluding: Bool) {
        seen.insert(key)
        knownIdentities.insert(identity)
        managed = managed.filter { !$0.key.hasPrefix(key + "/") }
        if excluding {
            managed[key] = identity
            exceptions.remove(key)
        } else {
            managed.removeValue(forKey: key)
            exceptions.insert(key)
        }
    }
}

public struct LogEntry: Identifiable, Codable, Sendable {
    public var id = UUID()
    public var date = Date()
    public let message: String
    public let failed: Bool
    public let backup: URL?

    public init(_ message: String, failed: Bool = false, backup: URL? = nil) {
        self.message = message
        self.failed = failed
        self.backup = backup
    }
}

public struct FolderFailure: Codable, Equatable, Sendable {
    public let projectID: String
    public let key: String
    public let rule: String?
    public let excluding: Bool? // Earlier logs did not record the operation.
    public let message: String
    public let date: Date
    public var preflight: Bool? = nil

    // Older activity records only contain localized text followed by a file path.
    public var reason: String {
        for delimiter in ["：/", ": /"] {
            if let range = message.range(of: delimiter) { return String(message[..<range.lowerBound]) }
        }
        return message
    }
}

public struct Library: Codable, Sendable {
    public var projects: [Project] = []
    public var entries: [LogEntry] = []
    public private(set) var folderFailures: [String: FolderFailure] = [:]
    public var paused = false
    public var backup = BackupMode.off
    public init() {}

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        projects = try values.decode([Project].self, forKey: .projects)
        entries = try values.decode([LogEntry].self, forKey: .entries)
        paused = try values.decode(Bool.self, forKey: .paused)
        backup = try values.decode(BackupMode.self, forKey: .backup)
        if let saved = try values.decodeIfPresent([String: FolderFailure].self, forKey: .folderFailures) {
            folderFailures = saved.filter { path, failure in
                guard let project = projects.first(where: { $0.id == failure.projectID }) else { return false }
                return Self.path(for: failure.key, in: project) == path
            }
        } else {
            migrateFailureHistory()
        }
    }

    public func failure(for row: FolderRecord) -> FolderFailure? {
        guard let failure = folderFailures[row.id], failure.projectID == row.projectID,
              failure.key == row.key else { return nil }
        return failure
    }

    public mutating func recordFailure(for row: FolderRecord, excluding: Bool, message: String) {
        guard let project = projects.first(where: { $0.id == row.projectID }),
              Self.path(for: row.key, in: project) == row.id else { return }
        folderFailures[row.id] = FolderFailure(projectID: row.projectID, key: row.key, rule: row.rule,
                                               excluding: excluding, message: message, date: Date())
    }

    public mutating func recordFailure(project: Project, url: URL, excluding: Bool, message: String, preflight: Bool = false) {
        guard projects.contains(where: { $0.id == project.id && $0.url == project.url }),
              let key = project.key(for: url), let path = Self.path(for: key, in: project) else { return }
        if preflight, let existing = folderFailures[path], existing.preflight != true { return }
        let rule = project.specifiedFolders?.contains(key) == true ? "/" + key : nil
        folderFailures[path] = FolderFailure(projectID: project.id, key: key, rule: rule,
                                            excluding: excluding, message: message, date: Date(), preflight: preflight)
    }

    public mutating func clearFailure(for row: FolderRecord) {
        guard failure(for: row) != nil else { return }
        folderFailures.removeValue(forKey: row.id)
    }

    public mutating func clearFailures(projectID: String) {
        folderFailures = folderFailures.filter { $0.value.projectID != projectID }
    }

    /// Drop failure diagnostics whose target is definitely gone. Any other
    /// lstat error keeps the record because an unreadable path is not proof
    /// that the user removed it.
    @discardableResult
    public mutating func pruneMissingFailures(for projectID: String? = nil) -> Int {
        let before = folderFailures.count
        folderFailures = folderFailures.filter { path, failure in
            if let projectID, failure.projectID != projectID { return true }
            var info = stat()
            if lstat(path, &info) == 0 { return true }
            return errno != ENOENT && errno != ENOTDIR
        }
        return before - folderFailures.count
    }

    public mutating func removeSpecifiedFolder(_ key: String, from projectID: String) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }),
              let path = Self.path(for: key, in: projects[index]) else { return }
        projects[index].specifiedFolders?.remove(key)
        if folderFailures[path]?.rule == "/" + key { folderFailures.removeValue(forKey: path) }
    }

    private static func path(for key: String, in project: Project) -> String? {
        let parts = key.split(separator: "/", omittingEmptySubsequences: false)
        guard !key.isEmpty, !key.contains("\0"),
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return project.url.appendingPathComponent(key, isDirectory: true).path
    }

    // Replay the bounded, newest-first log once. An explicitly empty failure map must
    // stay empty after a successful retry, even if an older error is still in history.
    private mutating func migrateFailureHistory() {
        let successPrefixes = ["已排除：", "已重新加入同步：", "Excluded: ", "Rejoined iCloud: "]
        for entry in entries.reversed() {
            if entry.failed {
                for separator in entry.message.ranges(of: ": ").reversed() {
                    let key = String(entry.message[..<separator.lowerBound])
                    let reason = String(entry.message[separator.upperBound...])
                    let candidates = legacyProjects(for: key)
                    guard !candidates.isEmpty else { continue }
                    guard let project = legacyProject(in: candidates, key: key, reason: reason),
                          let path = Self.path(for: key, in: project) else { break }
                    folderFailures[path] = FolderFailure(projectID: project.id, key: key, rule: nil,
                                                         excluding: nil, message: reason, date: entry.date)
                    break
                }
            } else if let prefix = successPrefixes.first(where: { entry.message.hasPrefix($0) }) {
                let key = String(entry.message.dropFirst(prefix.count))
                let candidates = legacyProjects(for: key)
                guard candidates.count == 1, let project = candidates.first,
                      let path = Self.path(for: key, in: project) else { continue }
                folderFailures.removeValue(forKey: path)
            }
        }
    }

    private func legacyProjects(for key: String) -> [Project] {
        projects.filter { $0.seen.contains(key) || $0.managed[key] != nil || $0.exceptions.contains(key) }
    }

    private func legacyProject(in candidates: [Project], key: String, reason: String) -> Project? {
        // Several projects can have the same relative cache path. Use the error's
        // absolute target or descendant path to disambiguate, never the first root.
        if reason.contains(": /") || reason.contains("：/") {
            return candidates.first { project in
                guard let path = Self.path(for: key, in: project) else { return false }
                return reason.hasSuffix(path) || reason.contains(path + "/")
            }
        }
        return candidates.count == 1 ? candidates.first : nil
    }

    public mutating func append(_ entry: LogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > 300 { entries.removeLast(entries.count - 300) }
    }

    public static var location: URL {
        URL.applicationSupportDirectory.appending(path: "CloudOmit/Library.json")
    }

    public static func load(from url: URL = location) throws -> Library {
        if !FileManager.default.fileExists(atPath: url.path) { return Library() }
        guard url.resolvingSymlinksInPath().path == url.path else { throw CocoaError(.fileReadNoPermission) }
        return try JSONDecoder().decode(Library.self, from: Data(contentsOf: url))
    }

    public func save(to url: URL = location) throws {
        let parent = url.deletingLastPathComponent()
        let manager = FileManager.default
        guard parent.resolvingSymlinksInPath().path == parent.path else { throw CocoaError(.fileWriteNoPermission) }
        try manager.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard url.resolvingSymlinksInPath().path == url.path,
              try parent.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem != true else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

public struct FolderRecord: Identifiable, Equatable, Sendable {
    public let projectID: String
    public let url: URL
    public let key: String
    public let identity: String
    public let birth: Date?
    public let rule: String
    public let eligible: Bool
    public var excluded: Bool
    public let files: Int
    public let bytes: Int64
    public var id: String { url.path }

    #if DEBUG
    public static func sample(project: Project, path: String, count: Int, size: Int64, excluded: Bool, rule: String? = nil) -> FolderRecord {
        let url = project.url.appendingPathComponent(path)
        return FolderRecord(projectID: project.id, url: url, key: path, identity: "preview", birth: nil,
                            rule: rule ?? url.lastPathComponent, eligible: false, excluded: excluded, files: count, bytes: size)
    }
    #endif

    public static func read(_ url: URL, project: Project, hit: CacheHit? = nil) throws -> FolderRecord {
        guard let key = project.key(for: url), url.resolvingSymlinksInPath().path == url.path,
              try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileReadNoPermission)
        }
        let identity = try CloudSafety.identity(url)
        let metric: (files: Int, bytes: Int64)
        if let hit { metric = (hit.fileCount, hit.bytes) }
        else { metric = try CacheScanner.measure(url) }
        guard let excluded = CloudSafety.isExcluded(url), try CloudSafety.identity(url) == identity else {
            throw CocoaError(.fileReadUnknown)
        }
        let birth = try url.resourceValues(forKeys: [.creationDateKey]).creationDate
        return FolderRecord(projectID: project.id, url: url, key: key, identity: identity, birth: birth,
                            rule: hit?.rule.pattern ?? url.lastPathComponent,
                            eligible: hit?.rule.requiresConfirmation == false && hit?.rule.enabledByDefault == true, excluded: excluded,
                            files: metric.files, bytes: metric.bytes)
    }
}

public struct ScanResult: Sendable {
    public let rows: [FolderRecord]
    public let issues: Int
    public let specifiedFailures: [String: String]

    public static func checkRoot(_ project: Project) throws {
        try CloudSafety.validateRoot(project.url)
        guard try CloudSafety.identity(project.url) == project.id else { throw CocoaError(.fileReadNoPermission) }
    }

    public static func inspect(_ project: Project, under scopes: [URL] = []) throws -> ScanResult {
        try checkRoot(project)
        var records: [String: FolderRecord] = [:]
        var failures = 0
        var specifiedFailures: [String: String] = [:]
        let specified = project.specifiedFolders ?? []
        var excludedPrefixes: [String] = []
        var specifiedPaths: Set<String> = []
        // Inspect explicit selections first. An active parent can still contain
        // independent cache candidates, but a local-only parent covers its tree.
        for key in specified.sorted() {
            try Task.checkCancellation()
            let url = project.url.appendingPathComponent(key, isDirectory: true).standardizedFileURL
            guard project.key(for: url) == key,
                  scopes.isEmpty || scopes.contains(where: { Containment.overlaps(url, $0) }),
                  !excludedPrefixes.contains(where: { url.path.hasPrefix($0) }) else { continue }
            specifiedPaths.insert(url.path)
            do {
                guard let hit = try CacheScanner.specifiedFolder(url, project: project.url) else {
                    throw CocoaError(.fileReadNoPermission)
                }
                let row = try FolderRecord.read(url, project: project, hit: hit)
                records[url.path] = row
                if row.excluded {
                    excludedPrefixes.append(url.path + "/")
                } else if let blocked = hit.blockedItem {
                    specifiedFailures[key] = CloudSafetyError.sensitiveContent(blocked).localizedDescription
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                specifiedFailures[key] = error.localizedDescription
            }
        }
        let searches: [URL?] = scopes.isEmpty ? [nil] : scopes.map { $0 }
        for scope in searches {
            try Task.checkCancellation()
            if let scope, !FileManager.default.fileExists(atPath: scope.path)
                || excludedPrefixes.contains(where: { scope.path.hasPrefix($0) || scope.path + "/" == $0 }) { continue }
            let hits = try CacheScanner.scan(root: project.url, enabled: project.rules, custom: project.custom, under: scope)
            for hit in hits where records[hit.url.path] == nil {
                guard !specifiedPaths.contains(hit.url.path),
                      !excludedPrefixes.contains(where: { hit.url.path.hasPrefix($0) }) else { continue }
                do { records[hit.url.path] = try FolderRecord.read(hit.url, project: project, hit: hit) }
                catch { failures += 1 }
            }
        }
        for key in Set(project.managed.keys).union(project.exceptions).subtracting(specified) {
            let url = project.url.appendingPathComponent(key, isDirectory: true).standardizedFileURL
            guard project.key(for: url) == key, records[url.path] == nil,
                  !excludedPrefixes.contains(where: { url.path.hasPrefix($0) }),
                  scopes.isEmpty || scopes.contains(where: { Containment.overlaps(url, $0) }),
                  FileManager.default.fileExists(atPath: url.path) else { continue }
            do { records[url.path] = try FolderRecord.read(url, project: project) }
            catch { failures += 1 }
        }
        try checkRoot(project)
        let unreadable = specifiedFailures.keys.filter { key in
            records[project.url.appendingPathComponent(key, isDirectory: true).path] == nil
        }
        return ScanResult(rows: records.values.sorted { $0.key < $1.key },
                          issues: failures + unreadable.count, specifiedFailures: specifiedFailures)
    }
}
