import AppKit
import CloudOmitCore
import Darwin

@main @MainActor struct Automation {
    enum Failure: Error {
        case optInRequired, unsafeParent, baseline, event, restore, persistedException
    }

    static func waitFor(_ predicate: () -> Bool) async throws -> Bool {
        for _ in 0..<130 {
            if predicate() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return predicate()
    }

    static func main() async {
        do { try await run() }
        catch { print("Not verified:", error); exit(1) }
    }

    static func run() async throws {
        guard CommandLine.arguments.dropFirst().first == "--use-disposable-icloud-folder" else { throw Failure.optInRequired }
        let manager = FileManager.default
        let documents = manager.homeDirectoryForCurrentUser.appendingPathComponent("Documents", isDirectory: true)
        let parent = try documents.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemIsSharedKey])
        guard parent.isUbiquitousItem == true, parent.ubiquitousItemIsShared == false,
              documents.resolvingSymlinksInPath().path == documents.path else { throw Failure.unsafeParent }
        let name = "CloudOmit-Check-" + UUID().uuidString
        let root = documents.appendingPathComponent(name, isDirectory: true)
        let state = URL.cachesDirectory.appendingPathComponent(name, isDirectory: true)
        let libraryURL = state.appendingPathComponent("Library.json")
        try manager.createDirectory(at: state, withIntermediateDirectories: false)
        let stateID = try CloudSafety.identity(state)
        defer {
            if (try? CloudSafety.identity(state)) == stateID {
                _ = unlink(libraryURL.path)
                _ = rmdir(state.path)
            }
        }
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        let identifier = try CloudSafety.identity(root)
        let cache = root.appendingPathComponent("node_modules", isDirectory: true)
        let marker = root.appendingPathComponent("package.json")
        let file = cache.appendingPathComponent("fixture.js")
        let payload = Data("export default 42;\n".utf8)
        let manifest = Data("{}\n".utf8)
        var targetID: String?
        let workspace = Workspace(libraryURL: libraryURL, discoveryEnabled: false)
        defer {
            workspace.stop()
            if (try? CloudSafety.identity(root)) == identifier {
                if let targetID, (try? CloudSafety.identity(cache)) == targetID {
                    if (try? Data(contentsOf: file)) == payload { _ = unlink(file.path) }
                    _ = rmdir(cache.path)
                }
                if (try? Data(contentsOf: marker)) == manifest { _ = unlink(marker.path) }
                _ = rmdir(root.path)
            }
            if manager.fileExists(atPath: root.path) { print("Check fixture remains:", name); exit(2) }
            print("Temporary project removed")
        }
        try manifest.write(to: marker, options: .withoutOverwriting)
        guard try await waitFor({ CloudSafety.isExcluded(root) == false }) else { throw Failure.unsafeParent }
        var initial = Library()
        let project = Project(url: root, id: identifier)
        initial.projects = [project]
        try initial.save(to: libraryURL)
        workspace.start()
        guard try await waitFor({ !workspace.busy }), workspace.watching, workspace.rows.isEmpty,
              workspace.problem == nil else { throw Failure.baseline }
        workspace.updateProject(identifier) { $0.automatic = true }
        guard try await waitFor({ !workspace.busy }), workspace.problem == nil else { throw Failure.baseline }
        print("Read-only baseline and explicit opt-in OK")
        try await Task.sleep(for: .milliseconds(550))
        try manager.createDirectory(at: cache, withIntermediateDirectories: false)
        let identity = try CloudSafety.identity(cache)
        targetID = identity
        try payload.write(to: file, options: .withoutOverwriting)
        guard try await waitFor({ !workspace.busy && workspace.excluded.count == 1 }),
              let row = workspace.excluded.first, row.identity == identity,
              workspace.selected?.managed["node_modules"] == identity,
              CloudSafety.isExcluded(cache) == true, try Data(contentsOf: file) == payload else {
            print("No automatic change confirmed. Rows:", workspace.rows.count, "watching:", workspace.watching,
                  "issue:", workspace.problem ?? "none")
            throw Failure.event
        }
        print("FSEvents > discovery > automatic exclusion verified")
        workspace.busy = true
        await workspace.perform(row, excluding: false, automatic: false)
        workspace.stop()
        guard CloudSafety.isExcluded(cache) == false, try CloudSafety.identity(cache) == identity,
              try Data(contentsOf: file) == payload, CloudSafety.isExcluded(root) == false else { throw Failure.restore }
        let reloaded = Workspace(libraryURL: libraryURL, discoveryEnabled: false)
        reloaded.start()
        defer { reloaded.stop() }
        guard try await waitFor({ !reloaded.busy }), reloaded.selected?.exempts(row.key) == true,
              reloaded.selected?.managed.isEmpty == true, reloaded.excluded.isEmpty,
              CloudSafety.isExcluded(cache) == false else { throw Failure.persistedException }
        print("Restore, local contents, parent and exception after reload verified")
    }
}
