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
}
