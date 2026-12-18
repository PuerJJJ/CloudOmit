import Foundation

public struct Project: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let url: URL
    public var rules = CacheRules.defaults
    public var custom: [String] = []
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

public struct Library: Codable, Sendable {
    public var projects: [Project] = []
    public var entries: [LogEntry] = []
    public var paused = false
    public var backup = BackupMode.off
    public init() {}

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

public struct FolderRecord: Identifiable, Sendable {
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
    public static func sample(project: Project, path: String, count: Int, size: Int64, excluded: Bool) -> FolderRecord {
        let url = project.url.appendingPathComponent(path)
        return FolderRecord(projectID: project.id, url: url, key: path, identity: "preview", birth: nil,
                            rule: url.lastPathComponent, eligible: false, excluded: excluded, files: count, bytes: size)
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

    public static func checkRoot(_ project: Project) throws {
        try CloudSafety.validateRoot(project.url)
        guard try CloudSafety.identity(project.url) == project.id else { throw CocoaError(.fileReadNoPermission) }
    }

    public static func inspect(_ project: Project, under scopes: [URL] = []) throws -> ScanResult {
        try checkRoot(project)
        var records: [String: FolderRecord] = [:]
        var failures = 0
        let searches: [URL?] = scopes.isEmpty ? [nil] : scopes.map { $0 }
        for scope in searches {
            try Task.checkCancellation()
            if let scope, !FileManager.default.fileExists(atPath: scope.path) { continue }
            let hits = try CacheScanner.scan(root: project.url, enabled: project.rules, custom: project.custom, under: scope)
            for hit in hits where records[hit.url.path] == nil {
                do { records[hit.url.path] = try FolderRecord.read(hit.url, project: project, hit: hit) }
                catch { failures += 1 }
            }
        }
        for key in Set(project.managed.keys).union(project.exceptions) {
            let url = project.url.appendingPathComponent(key, isDirectory: true).standardizedFileURL
            guard project.key(for: url) == key, records[url.path] == nil,
                  scopes.isEmpty || scopes.contains(where: { Containment.overlaps(url, $0) }),
                  FileManager.default.fileExists(atPath: url.path) else { continue }
            do { records[url.path] = try FolderRecord.read(url, project: project) }
            catch { failures += 1 }
        }
        try checkRoot(project)
        return ScanResult(rows: records.values.sorted { $0.key < $1.key }, issues: failures)
    }
}
