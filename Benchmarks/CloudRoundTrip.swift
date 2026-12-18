import Foundation
import Darwin

@main struct CloudRoundTrip {
    struct CheckError: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    static func require(_ condition: Bool, _ reason: String) throws {
        if !condition { throw CheckError(reason: reason) }
    }

    static func main() {
        do { try run() }
        catch { print("STOP:", error.localizedDescription); exit(1) }
    }

    static func run() throws {
        let manager = FileManager.default
        let documents = manager.homeDirectoryForCurrentUser.appendingPathComponent("Documents", isDirectory: true)
        try require(CommandLine.arguments.dropFirst().first == "--use-disposable-icloud-folder", "Explicit opt-in required")
        let parent = try documents.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemIsSharedKey])
        try require(parent.isUbiquitousItem == true && parent.ubiquitousItemIsShared == false, "Documents must be a private iCloud folder")
        let root = documents.appendingPathComponent("CloudOmit-Check-" + UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        let identifier = try CloudSafety.identity(root)
        let cache = root.appendingPathComponent("node_modules", isDirectory: true)
        let metadata = root.appendingPathComponent("package.json")
        let payload = cache.appendingPathComponent("example.txt")
        let marker = Data("{}\n".utf8)
        let content = Data("CloudOmit disposable acceptance check\n".utf8)
        var targetID: String?
        defer {
            if (try? CloudSafety.identity(root)) == identifier {
                if let targetID, (try? CloudSafety.identity(cache)) == targetID {
                    if (try? Data(contentsOf: payload)) == content { try? manager.removeItem(at: payload) }
                    _ = rmdir(cache.path)
                }
                if (try? Data(contentsOf: metadata)) == marker { try? manager.removeItem(at: metadata) }
                _ = rmdir(root.path)
            }
            if manager.fileExists(atPath: root.path) { print("Check fixture remains:", root.lastPathComponent) }
            else { print("Temporary source removed") }
        }
        try marker.write(to: metadata, options: .withoutOverwriting)
        try manager.createDirectory(at: cache, withIntermediateDirectories: false)
        let identity = try CloudSafety.identity(cache)
        targetID = identity
        try content.write(to: payload, options: .withoutOverwriting)
        for _ in 0..<30 {
            if CloudSafety.isExcluded(cache) == false && CloudSafety.isExcluded(payload) == false { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        try CloudSafety.validateRoot(root)
        let hits = try CacheScanner.scan(root: root, enabled: CacheRules.defaults, custom: [])
        try require(hits.count == 1 && hits[0].fileCount == 1 && hits[0].bytes == content.count, "Scan mismatch")
        print("Scan OK, 1 cache, 1 file")
        let auto = CommandLine.arguments.contains("--automatic")
        for excluding in [true, false] {
            _ = try CloudSafety.change(root: root, target: cache, identity: identity, excluding: excluding, automatic: excluding && auto, backup: .off)
            try require(try CloudSafety.identity(cache) == identity, "Directory replaced")
            try require(try Data(contentsOf: payload) == content, "Contents changed")
            try require(CloudSafety.isExcluded(cache) == excluding, "Unexpected cloud state")
            try require(CloudSafety.isExcluded(root) == false, "Unexpected parent state")
            print(excluding ? "Excluded" : "Rejoined", "same identity, data and parent verified")
        }
    }
}
