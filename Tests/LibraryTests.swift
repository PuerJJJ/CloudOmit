import XCTest
@testable import CloudOmitCore

final class LibraryTests: XCTestCase {
    func testRestoreWinsAcrossRestart() throws {
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let file = temporary.appendingPathComponent("local.json")
        var library = Library()
        XCTAssertTrue(library.projects.isEmpty)
        XCTAssertEqual(library.backup, .off)
        var project = Project(url: temporary, id: "test")
        XCTAssertFalse(project.automatic)
        project.record("client/node_modules", identity: "one", excluding: true)
        XCTAssertNotNil(project.managed["client/node_modules"])
        project.record("client/node_modules", identity: "one", excluding: false)
        library.projects = [project]
        try library.save(to: file)
        let restored = try XCTUnwrap(Library.load(from: file).projects.first)
        XCTAssertTrue(restored.managed.isEmpty)
        XCTAssertTrue(restored.exempts("client/node_modules"))
        XCTAssertTrue(restored.exempts("client/node_modules/sub"))
        XCTAssertTrue(restored.exempts("client"))
        XCTAssertFalse(restored.exempts("client2"))
        XCTAssertNil(restored.key(for: temporary.deletingLastPathComponent()))
    }

    func testLogLimit() {
        var library = Library()
        for index in 1...305 { library.append(LogEntry(String(index))) }
        XCTAssertEqual(library.entries.count, 300)
        XCTAssertEqual(library.entries.first?.message, "305")
    }

    func testFailureStateSurvivesLogRotationAndClearsOnlyForSuccessfulFolder() throws {
        var library = Library()
        let one = Project(url: URL(fileURLWithPath: "/Projects/A"), id: "a")
        let two = Project(url: URL(fileURLWithPath: "/Projects/B"), id: "b")
        library.projects = [one, two]
        let a = FolderRecord.sample(project: one, path: "site/node_modules", count: 1, size: 1, excluded: false)
        let b = FolderRecord.sample(project: two, path: a.key, count: 1, size: 1, excluded: true)
        library.recordFailure(for: a, excluding: true, message: "initial")
        library.recordFailure(for: a, excluding: true, message: "retry")
        library.recordFailure(project: two, url: b.url, excluding: false, message: "restore")
        library.recordFailure(project: one, url: b.url, excluding: false, message: "outside")
        for index in 1...305 { library.append(LogEntry(String(index))) }
        var saved = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(library))
        XCTAssertEqual(saved.folderFailures.count, 2)
        XCTAssertEqual(saved.failure(for: a)?.message, "retry")
        XCTAssertEqual(saved.failure(for: a)?.rule, "node_modules")
        XCTAssertEqual(saved.failure(for: b)?.excluding, false)
        saved.clearFailure(for: a)
        XCTAssertNil(saved.failure(for: a))
        XCTAssertEqual(saved.failure(for: b)?.message, "restore")
        saved.clearFailures(projectID: two.id)
        XCTAssertTrue(saved.folderFailures.isEmpty)
    }

    func testLegacyFailureMigrationUsesAbsolutePathAndDoesNotReviveResolvedErrors() throws {
        var library = Library()
        let key = "site: demo/__pycache__"
        var one = Project(url: URL(fileURLWithPath: "/Projects/A"), id: "a")
        var two = Project(url: URL(fileURLWithPath: "/Projects/AB"), id: "b")
        one.seen = [key, "site", "old"]
        two.seen = [key]
        library.projects = [one, two]
        library.append(LogEntry("old: failure", failed: true))
        library.append(LogEntry("已排除：old"))
        library.append(LogEntry("\(key): ambiguous", failed: true))
        let reason = "包含尚未下载到本机的云端占位项目：/Projects/AB/\(key)/file.pyc"
        library.append(LogEntry("\(key): \(reason)", failed: true))
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(library)) as? [String: Any])
        legacy.removeValue(forKey: "folderFailures")
        var migrated = try JSONDecoder().decode(Library.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertNil(migrated.projects.first?.specifiedFolders)
        XCTAssertEqual(migrated.folderFailures.count, 1)
        let row = FolderRecord.sample(project: two, path: key, count: 1, size: 1, excluded: false)
        XCTAssertEqual(migrated.failure(for: row)?.message, reason)
        migrated.clearFailure(for: row)
        let saved = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(migrated))
        XCTAssertTrue(saved.folderFailures.isEmpty)
    }

    func testSpecifiedFoldersAreManualAndExcludedParentsCoverNestedCaches() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches", isDirectory: true)
            .appendingPathComponent("CloudOmitLibraryTests-\(UUID().uuidString)", isDirectory: true)
        defer {
            CloudSafetyTestHooks.reset()
            try? FileManager.default.removeItem(at: home)
        }
        let documents = home.appendingPathComponent("Documents")
        let root = documents.appendingPathComponent("Workspace")
        let folder = root.appendingPathComponent("App")
        let cache = folder.appendingPathComponent("node_modules")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("package.json"))
        let backend = SyntheticBackend(bases: ICloudSafetyBases(
            mobileDocuments: home.appendingPathComponent("Mobile Documents"),
            cloudDocs: home.appendingPathComponent("CloudDocs"), documents: documents,
            desktop: home.appendingPathComponent("Desktop")))
        CloudSafetyTestHooks.backend = backend
        var project = Project(url: root, id: try CloudSafety.identity(root))
        project.specifiedFolders = ["App", "App/node_modules"]
        let active = try ScanResult.inspect(project)
        XCTAssertEqual(active.rows.map(\.rule), ["/App", "/App/node_modules"])
        XCTAssertTrue(active.rows.allSatisfy { !$0.eligible && !$0.excluded })
        let protected = folder.appendingPathComponent("config.env")
        try Data().write(to: protected)
        let blocked = try ScanResult.inspect(project)
        XCTAssertTrue(blocked.specifiedFailures["App"]?.contains(protected.path) == true)
        XCTAssertEqual(blocked.issues, 0)
        XCTAssertEqual(blocked.rows.first?.excluded, false)
        var library = Library()
        library.projects = [project]
        library.recordFailure(project: project, url: folder, excluding: true, message: "受保护：/App/config.env", preflight: true)
        XCTAssertEqual(library.folderFailures[folder.path]?.preflight, true)
        XCTAssertEqual(library.folderFailures[folder.path]?.reason, "受保护")
        library.recordFailure(project: project, url: folder, excluding: true, message: "Blocked: /App/config.env")
        library.recordFailure(project: project, url: folder, excluding: true, message: "scan", preflight: true)
        XCTAssertEqual(library.folderFailures[folder.path]?.reason, "Blocked")
        library.removeSpecifiedFolder("App", from: project.id)
        XCTAssertTrue(library.folderFailures.isEmpty)
        XCTAssertEqual(library.projects.first?.specifiedFolders, ["App/node_modules"])
        project.specifiedFolders = ["App"]
        project.managed["App/node_modules"] = try CloudSafety.identity(cache)
        backend.states[folder.path] = CloudItemState(isUbiquitous: false, isExcludedFromSync: true)
        for scope in [[], [cache]] {
            let excluded = try ScanResult.inspect(project, under: scope)
            XCTAssertEqual(excluded.rows.map(\.rule), ["/App"])
            XCTAssertEqual(excluded.rows.first?.excluded, true)
        }
        project.specifiedFolders = ["App", "Missing"]
        let missing = try ScanResult.inspect(project)
        XCTAssertNotNil(missing.specifiedFailures["Missing"])
        XCTAssertEqual(missing.issues, 1)
        XCTAssertTrue(backend.writes.isEmpty)
    }
    func testMissingFailureRecordsArePrunedOnlyForDefinitelyMissingTargets() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches", isDirectory: true)
            .appendingPathComponent("CloudOmitFailurePrune-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let existing = home.appendingPathComponent("still-here", isDirectory: true)
        let removed = home.appendingPathComponent("removed", isDirectory: true)
        try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
        var project = Project(url: home, id: try CloudSafety.identity(home))
        var library = Library()
        library.projects = [project]
        library.recordFailure(project: project, url: existing, excluding: true, message: "still failing")
        library.recordFailure(project: project, url: removed, excluding: true, message: "gone")
        project.specifiedFolders = ["gone"]
        library.projects = [project]
        library.recordFailure(project: project, url: removed, excluding: true, message: "gone specified")
        XCTAssertEqual(library.pruneMissingFailures(for: project.id), 1)
        XCTAssertNotNil(library.folderFailures[existing.path])
        XCTAssertNil(library.folderFailures[removed.path])
        XCTAssertEqual(library.folderFailures.count, 1)
        XCTAssertEqual(library.pruneMissingFailures(for: "another-project"), 0)
        XCTAssertNotNil(library.folderFailures[existing.path])
        XCTAssertEqual(try Library.load(from: home.appendingPathComponent("state.json")).folderFailures.count, 0)
        try library.save(to: existing.appendingPathComponent("state.json"))
        XCTAssertEqual(try Library.load(from: existing.appendingPathComponent("state.json")).folderFailures.count, 1)
    }

}
