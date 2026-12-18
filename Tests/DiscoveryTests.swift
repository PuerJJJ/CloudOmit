import XCTest
@testable import CloudOmitCore

final class DiscoveryTests: XCTestCase {
    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .resolvingSymlinksInPath()
            .appendingPathComponent("CloudOmitDiscoveryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func testConfiguredLocationsIncludeOnlyActiveNonExcludedDirectories() {
        let root = URL(fileURLWithPath: "/Examples")
        let probes = [
            ICloudLocationProbe(kind: .iCloudDrive, url: root.appendingPathComponent("CloudDocs"), isDirectory: true, isSymbolicLink: false, isPackage: false, isUbiquitous: true, isExcludedFromSync: false),
            ICloudLocationProbe(kind: .documents, url: root.appendingPathComponent("Documents"), isDirectory: true, isSymbolicLink: false, isPackage: false, isUbiquitous: true, isExcludedFromSync: false),
            ICloudLocationProbe(kind: .desktop, url: root.appendingPathComponent("Desktop"), isDirectory: true, isSymbolicLink: false, isPackage: false, isUbiquitous: false, isExcludedFromSync: false),
            ICloudLocationProbe(kind: .desktop, url: root.appendingPathComponent("ExcludedDesktop"), isDirectory: true, isSymbolicLink: false, isPackage: false, isUbiquitous: true, isExcludedFromSync: true),
            ICloudLocationProbe(kind: .documents, url: root.appendingPathComponent("SymlinkDocuments"), isDirectory: true, isSymbolicLink: true, isPackage: false, isUbiquitous: true, isExcludedFromSync: false),
            ICloudLocationProbe(kind: .documents, url: root.appendingPathComponent("CloudDocs"), isDirectory: true, isSymbolicLink: false, isPackage: false, isUbiquitous: true, isExcludedFromSync: false),
            ICloudLocationProbe(kind: .iCloudDrive, url: root.appendingPathComponent("Package"), isDirectory: true, isSymbolicLink: false, isPackage: true, isUbiquitous: true, isExcludedFromSync: false)
        ]
        let locations = ICloudDiscovery.activeLocations(from: probes)
        XCTAssertEqual(locations.map(\.kind), [.iCloudDrive, .documents])
        XCTAssertEqual(locations.map(\.url.lastPathComponent), ["CloudDocs", "Documents"])
    }

    func testDiscoveryReportsOnlyAlreadyExcludedKnownCaches() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("{}", to: root.appendingPathComponent("Alpha/package.json"))
        try write("const a = 1\n", to: root.appendingPathComponent("Alpha/node_modules/a.js"))
        try write("1234", to: root.appendingPathComponent("Alpha/node_modules/b.bin"))
        try write("", to: root.appendingPathComponent("Beta/pyproject.toml"))
        try write("python", to: root.appendingPathComponent("Beta/.venv/pyvenv.cfg"))
        try write("{}", to: root.appendingPathComponent("Gamma/package.json"))
        try write("active", to: root.appendingPathComponent("Gamma/node_modules/live.js"))
        try write("{}", to: root.appendingPathComponent("Gamma/.git/package.json"))
        try write("secret", to: root.appendingPathComponent("Gamma/.git/node_modules/blob"))

        let excludedPaths: Set<String> = [
            root.appendingPathComponent("Alpha/node_modules").standardizedFileURL.path,
            root.appendingPathComponent("Beta/.venv").standardizedFileURL.path,
            root.appendingPathComponent("Gamma/.git/node_modules").standardizedFileURL.path
        ]
        let location = ICloudLocation(kind: .iCloudDrive, url: root)
        let report = try ICloudDiscovery.discover(
            locations: [location],
            enabledRuleIDs: Set(CacheRules.all.map(\.id)),
            maximumEntriesPerLocation: 1_000,
            isExcluded: { excludedPaths.contains($0.standardizedFileURL.path) }
        )

        XCTAssertEqual(report.locations, [location])
        XCTAssertEqual(report.exclusions.map(\.url.lastPathComponent), ["node_modules", ".venv"])
        let modules = try XCTUnwrap(report.exclusions.first)
        XCTAssertEqual(modules.fileCount, 2)
        XCTAssertEqual(modules.bytes, 16)
        XCTAssertEqual(modules.rule.id, "node.node-modules")
        XCTAssertEqual(report.exclusions.last?.fileCount, 1)
        XCTAssertTrue(report.isComplete)
        XCTAssertGreaterThan(report.inspectedEntries, 0)
    }

    func testDiscoveryStopsAtEntryBudgetAndMarksReportIncomplete() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("{}", to: root.appendingPathComponent("Alpha/package.json"))
        try write("one", to: root.appendingPathComponent("Alpha/node_modules/a.js"))
        try write("two", to: root.appendingPathComponent("Alpha/node_modules/nested/b.js"))
        let modules = root.appendingPathComponent("Alpha/node_modules").standardizedFileURL
        let location = ICloudLocation(kind: .documents, url: root)
        let report = try ICloudDiscovery.discover(
            locations: [location],
            enabledRuleIDs: Set(CacheRules.all.map(\.id)),
            maximumEntriesPerLocation: 1,
            isExcluded: { $0.standardizedFileURL == modules ? true : false }
        )
        XCTAssertEqual(report.truncatedLocationCount, 1)
        XCTAssertFalse(report.isComplete)
        XCTAssertTrue(report.exclusions.isEmpty)
        XCTAssertEqual(report.inspectedEntries, 1)
    }
}
