import XCTest
@testable import CloudOmitCore

final class BackupTests: XCTestCase {
    private struct TempCase {
        let base: URL
        let source: URL
        let backups: URL
    }

    func testBackupModeAndDirectoryContract() throws {
        XCTAssertEqual(BackupMode.allCases.map { mode in mode.rawValue }, ["off", "manual", "always"])
        let encoded = try JSONEncoder().encode(BackupMode.manual)
        XCTAssertEqual(String(data: encoded, encoding: .utf8), "\"manual\"")
        let decoded = try JSONDecoder().decode(BackupMode.self, from: encoded)
        XCTAssertEqual(decoded.rawValue, BackupMode.manual.rawValue)
        let expectedDirectory = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("CloudOmit", isDirectory: true)
            .appendingPathComponent("Backups", isDirectory: true)
            .standardizedFileURL
        XCTAssertEqual(BackupStore.directory.standardizedFileURL.path, expectedDirectory.path)
        XCTAssertFalse(BackupStore.directory.path.contains("Mobile Documents"))
        XCTAssertFalse(BackupStore.directory.path.contains("CloudStorage"))
    }

    func testCopiesContentsAndPreservesPermissionsInUnique0700Backup() throws {
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let nestedDirectory = tempCase.source.appendingPathComponent("Nested", isDirectory: true)
            try createDirectory(nestedDirectory, permissions: 0o750)
            let executableURL = nestedDirectory.appendingPathComponent("tool.sh")
            let dataURL = nestedDirectory.appendingPathComponent("data.bin")
            let executableBytes = Data([0, 1, 2, 3, 254, 255])
            let dataBytes = Data([255, 254, 10, 13, 0, 1, 2])
            try executableBytes.write(to: executableURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o751)],
                ofItemAtPath: executableURL.path
            )
            try dataBytes.write(to: dataURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o640)],
                ofItemAtPath: dataURL.path
            )
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o555)],
                ofItemAtPath: nestedDirectory.path
            )
            let firstBackup = try BackupStore.copy(tempCase.source, into: tempCase.backups)
            let secondBackup = try BackupStore.copy(tempCase.source, into: tempCase.backups)
            XCTAssertNotEqual(firstBackup.standardizedFileURL.path, secondBackup.standardizedFileURL.path)
            XCTAssertEqual(firstBackup.deletingLastPathComponent().standardizedFileURL.path, tempCase.backups.standardizedFileURL.path)
            XCTAssertEqual(try posixPermissions(of: tempCase.backups), 0o700)
            XCTAssertEqual(try posixPermissions(of: firstBackup), 0o700)
            XCTAssertEqual(try posixPermissions(of: secondBackup), 0o700)
            let backupEntries = try fileManager.contentsOfDirectory(atPath: firstBackup.path)
            XCTAssertEqual(backupEntries, ["Nested"])
            let copiedNestedDirectory = firstBackup.appendingPathComponent("Nested", isDirectory: true)
            let copiedExecutableURL = copiedNestedDirectory.appendingPathComponent("tool.sh")
            let copiedDataURL = copiedNestedDirectory.appendingPathComponent("data.bin")
            XCTAssertEqual(try posixPermissions(of: copiedNestedDirectory), 0o555)
            XCTAssertEqual(try posixPermissions(of: copiedExecutableURL), 0o751)
            XCTAssertEqual(try posixPermissions(of: copiedDataURL), 0o640)
            XCTAssertEqual(try Data(contentsOf: copiedExecutableURL), executableBytes)
            XCTAssertEqual(try Data(contentsOf: copiedDataURL), dataBytes)
        }
    }

    func testAllowsInternalRelativeLinksAndRejectsRootSymlinks() throws {
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let dataDirectory = tempCase.source.appendingPathComponent("Data", isDirectory: true)
            let linksDirectory = tempCase.source.appendingPathComponent("Links", isDirectory: true)
            try createDirectory(dataDirectory, permissions: 0o750)
            try createDirectory(linksDirectory, permissions: 0o750)
            let dataURL = dataDirectory.appendingPathComponent("value.txt")
            let expectedBytes = Data("linked-value".utf8)
            try expectedBytes.write(to: dataURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o640)],
                ofItemAtPath: dataURL.path
            )
            let forwardLink = linksDirectory.appendingPathComponent("forward")
            let parentLink = linksDirectory.appendingPathComponent("to-root")
            let rootLink = tempCase.source.appendingPathComponent("root-link")
            try fileManager.createSymbolicLink(
                atPath: forwardLink.path,
                withDestinationPath: "../Data/value.txt"
            )
            try fileManager.createSymbolicLink(
                atPath: parentLink.path,
                withDestinationPath: ".."
            )
            try fileManager.createSymbolicLink(
                atPath: rootLink.path,
                withDestinationPath: "Data/value.txt"
            )
            let backup = try BackupStore.copy(tempCase.source, into: tempCase.backups)
            let copiedForwardLink = backup
                .appendingPathComponent("Links", isDirectory: true)
                .appendingPathComponent("forward")
            let copiedParentLink = backup
                .appendingPathComponent("Links", isDirectory: true)
                .appendingPathComponent("to-root")
            let copiedRootLink = backup.appendingPathComponent("root-link")
            XCTAssertEqual(
                try fileManager.destinationOfSymbolicLink(atPath: copiedForwardLink.path),
                "../Data/value.txt"
            )
            XCTAssertEqual(
                try fileManager.destinationOfSymbolicLink(atPath: copiedParentLink.path),
                ".."
            )
            XCTAssertEqual(
                try fileManager.destinationOfSymbolicLink(atPath: copiedRootLink.path),
                "Data/value.txt"
            )
            let linkAttributes = try fileManager.attributesOfItem(atPath: copiedForwardLink.path)
            XCTAssertEqual(linkAttributes[.type] as? FileAttributeType, .typeSymbolicLink)
            let copiedDataURL = backup
                .appendingPathComponent("Data", isDirectory: true)
                .appendingPathComponent("value.txt")
            XCTAssertEqual(try Data(contentsOf: copiedDataURL), expectedBytes)
            XCTAssertEqual(try posixPermissions(of: copiedDataURL), 0o640)
            let sourceLink = tempCase.base.appendingPathComponent("SourceLink")
            try fileManager.createSymbolicLink(
                atPath: sourceLink.path,
                withDestinationPath: tempCase.source.lastPathComponent
            )
            let sourceLinkBackups = tempCase.base.appendingPathComponent("SourceLinkBackups", isDirectory: true)
            XCTAssertThrowsError(try BackupStore.copy(sourceLink, into: sourceLinkBackups)) { error in
                assertBilingualError(error)
            }
            XCTAssertFalse(fileManager.fileExists(atPath: sourceLinkBackups.path))
            let realBackups = tempCase.base.appendingPathComponent("RealBackups", isDirectory: true)
            try createDirectory(realBackups, permissions: 0o700)
            let linkedBackups = tempCase.base.appendingPathComponent("LinkedBackups")
            try fileManager.createSymbolicLink(
                atPath: linkedBackups.path,
                withDestinationPath: realBackups.lastPathComponent
            )
            XCTAssertThrowsError(try BackupStore.copy(tempCase.source, into: linkedBackups)) { error in
                assertBilingualError(error)
            }
            XCTAssertTrue(try fileManager.contentsOfDirectory(atPath: realBackups.path).isEmpty)
        }
    }

    func testRejectsExternalAbsoluteAndHardLinks() throws {
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let nestedDirectory = tempCase.source.appendingPathComponent("Nested", isDirectory: true)
            try createDirectory(nestedDirectory, permissions: 0o750)
            let outsideURL = tempCase.base.appendingPathComponent("outside.txt")
            try Data("outside".utf8).write(to: outsideURL)
            let escapeLink = nestedDirectory.appendingPathComponent("escape")
            try fileManager.createSymbolicLink(
                atPath: escapeLink.path,
                withDestinationPath: "../../outside.txt"
            )
            XCTAssertThrowsError(try BackupStore.copy(tempCase.source, into: tempCase.backups)) { error in
                assertBilingualError(error)
            }
            XCTAssertFalse(fileManager.fileExists(atPath: tempCase.backups.path))
        }
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let absoluteLink = tempCase.source.appendingPathComponent("absolute")
            try fileManager.createSymbolicLink(
                atPath: absoluteLink.path,
                withDestinationPath: "/etc/hosts"
            )
            XCTAssertThrowsError(try BackupStore.copy(tempCase.source, into: tempCase.backups)) { error in
                assertBilingualError(error)
            }
            XCTAssertFalse(fileManager.fileExists(atPath: tempCase.backups.path))
        }
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let danglingLink = tempCase.source.appendingPathComponent("dangling")
            try fileManager.createSymbolicLink(
                atPath: danglingLink.path,
                withDestinationPath: "missing.txt"
            )
            XCTAssertThrowsError(try BackupStore.copy(tempCase.source, into: tempCase.backups)) { error in
                assertBilingualError(error)
            }
            XCTAssertFalse(fileManager.fileExists(atPath: tempCase.backups.path))
        }
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let originalURL = tempCase.source.appendingPathComponent("original.txt")
            let hardLinkURL = tempCase.source.appendingPathComponent("hard-link.txt")
            try Data("shared".utf8).write(to: originalURL)
            try fileManager.linkItem(at: originalURL, to: hardLinkURL)
            XCTAssertThrowsError(try BackupStore.copy(tempCase.source, into: tempCase.backups)) { error in
                assertBilingualError(error)
            }
            XCTAssertFalse(fileManager.fileExists(atPath: tempCase.backups.path))
        }
    }

    func testRejectsSourceChangesAndDestinationTampering() throws {
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let valueURL = tempCase.source.appendingPathComponent("value.txt")
            try Data("before".utf8).write(to: valueURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o644)],
                ofItemAtPath: valueURL.path
            )
            XCTAssertThrowsError(
                try BackupStore.copy(tempCase.source, into: tempCase.backups) { copiedSource, _ in
                    try Data("after!".utf8).write(
                        to: copiedSource.appendingPathComponent("value.txt")
                    )
                }
            ) { error in
                assertBilingualError(error)
            }
        }
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let valueURL = tempCase.source.appendingPathComponent("value.txt")
            try Data("stable".utf8).write(to: valueURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o644)],
                ofItemAtPath: valueURL.path
            )
            XCTAssertThrowsError(
                try BackupStore.copy(tempCase.source, into: tempCase.backups) { copiedSource, _ in
                    try Data("added".utf8).write(
                        to: copiedSource.appendingPathComponent("added.txt")
                    )
                }
            ) { error in
                assertBilingualError(error)
            }
        }
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let valueURL = tempCase.source.appendingPathComponent("value.txt")
            try Data("before".utf8).write(to: valueURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o644)],
                ofItemAtPath: valueURL.path
            )
            XCTAssertThrowsError(
                try BackupStore.copy(tempCase.source, into: tempCase.backups) { _, copiedDestination in
                    try Data("after!".utf8).write(
                        to: copiedDestination.appendingPathComponent("value.txt")
                    )
                }
            ) { error in
                assertBilingualError(error)
            }
        }
        try withTemporaryCase { tempCase in
            let fileManager = FileManager.default
            let valueURL = tempCase.source.appendingPathComponent("value.txt")
            try Data("before".utf8).write(to: valueURL)
            try fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o644)],
                ofItemAtPath: valueURL.path
            )
            XCTAssertThrowsError(
                try BackupStore.copy(tempCase.source, into: tempCase.backups) { copiedSource, _ in
                    try fileManager.setAttributes(
                        [.posixPermissions: NSNumber(value: 0o600)],
                        ofItemAtPath: copiedSource.appendingPathComponent("value.txt").path
                    )
                }
            ) { error in
                assertBilingualError(error)
            }
        }
    }

    private func withTemporaryCase(_ body: (TempCase) throws -> Void) throws {
        let tempCase = try makeTemporaryCase()
        defer {
            cleanup(tempCase.base)
        }
        try body(tempCase)
    }

    private func makeTemporaryCase() throws -> TempCase {
        let fileManager = FileManager.default
        let base = fileManager.temporaryDirectory
            .appendingPathComponent("CloudOmit-BackupTests-\(UUID().uuidString)", isDirectory: true)
        try createDirectory(base, permissions: 0o700)
        let source = base.appendingPathComponent("Source", isDirectory: true)
        try createDirectory(source, permissions: 0o750)
        let backups = base.appendingPathComponent("Backups", isDirectory: true)
        return TempCase(base: base, source: source, backups: backups)
    }

    private func createDirectory(_ directoryURL: URL, permissions: UInt16) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: NSNumber(value: permissions)]
        )
        try fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: permissions)],
            ofItemAtPath: directoryURL.path
        )
    }

    private func posixPermissions(of itemURL: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: itemURL.path)
        guard let permissions = attributes[.posixPermissions] as? NSNumber else {
            XCTFail("Missing POSIX permissions for \(itemURL.path)")
            return -1
        }
        return permissions.intValue & 0o7777
    }

    private func assertBilingualError(
        _ error: Error,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let message = error.localizedDescription
        XCTAssertTrue(message.contains("备份"), file: file, line: line)
        XCTAssertTrue(message.lowercased().contains("backup"), file: file, line: line)
    }

    private func cleanup(_ rootURL: URL) {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            try? fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o700)],
                ofItemAtPath: rootURL.path
            )
            try? fileManager.removeItem(at: rootURL)
            return
        }
        var directoryURLs: [URL] = [rootURL]
        for case let itemURL as URL in enumerator {
            let values = try? itemURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isDirectory == true, values?.isSymbolicLink != true {
                directoryURLs.append(itemURL)
            }
        }
        for directoryURL in directoryURLs.reversed() {
            try? fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: 0o700)],
                ofItemAtPath: directoryURL.path
            )
        }
        try? fileManager.removeItem(at: rootURL)
    }
}
