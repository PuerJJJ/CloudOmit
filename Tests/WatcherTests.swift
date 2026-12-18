import XCTest
@testable import CloudOmitCore

final class WatcherTests: XCTestCase {
    func testRejectsInvalidAndMissingRoots() throws {
        let watcher = FolderWatcher()
        let root = try makeTemporaryRoot()
        let file = root.appendingPathComponent("not-a-directory.txt")
        try Data("value".utf8).write(to: file)

        XCTAssertThrowsError(try watcher.start(roots: [], handler: { _, _, _ in }))
        XCTAssertThrowsError(
            try watcher.start(
                roots: [URL(string: "https://example.com")!],
                handler: { _, _, _ in }
            )
        )
        XCTAssertThrowsError(try watcher.start(roots: [file], handler: { _, _, _ in }))
        XCTAssertThrowsError(
            try watcher.start(
                roots: [root.appendingPathComponent("missing", isDirectory: true)],
                handler: { _, _, _ in }
            )
        )
    }

    func testBatchesFileChangesAndDeliversOnMainQueue() throws {
        let root = try makeTemporaryRoot()
        let targets = (0..<8).map { root.appendingPathComponent("file-\($0).txt") }
        let expectation = expectation(description: "batched file changes")
        let watcher = FolderWatcher()
        var observedPaths: Set<String> = []
        var batchSizes: [Int] = []
        var deliveredOnMainThread = true
        var completed = false

        try watcher.start(roots: [root]) { paths, _, _ in
            deliveredOnMainThread = deliveredOnMainThread && Thread.isMainThread
            batchSizes.append(paths.count)
            for path in paths {
                observedPaths.insert(path.path)
            }
            if !completed && targets.allSatisfy({ observedPaths.contains($0.path) }) {
                completed = true
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        for (index, target) in targets.enumerated() {
            try Data("value-\(index)".utf8).write(to: target)
        }

        wait(for: [expectation], timeout: 4)
        XCTAssertTrue(deliveredOnMainThread)
        XCTAssertTrue(batchSizes.contains { $0 >= 2 })
        XCTAssertTrue(targets.allSatisfy { observedPaths.contains($0.path) })
    }

    func testMultipleRootsReportPathsInCallerForm() throws {
        let firstRoot = try makeTemporaryRoot()
        let secondRoot = try makeTemporaryRoot()
        let firstFile = firstRoot.appendingPathComponent("first.txt")
        let secondFile = secondRoot.appendingPathComponent("second.txt")
        let expectation = expectation(description: "multiple roots")
        let watcher = FolderWatcher()
        var observedPaths: Set<String> = []

        try watcher.start(roots: [firstRoot, secondRoot]) { paths, _, _ in
            for path in paths {
                observedPaths.insert(path.path)
            }
            if observedPaths.contains(firstFile.path) &&
                observedPaths.contains(secondFile.path) {
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try Data("first".utf8).write(to: firstFile)
        try Data("second".utf8).write(to: secondFile)

        wait(for: [expectation], timeout: 4)
        XCTAssertTrue(observedPaths.contains(firstFile.path))
        XCTAssertTrue(observedPaths.contains(secondFile.path))
        XCTAssertTrue(observedPaths.allSatisfy {
            $0.hasPrefix(firstRoot.path + "/") || $0.hasPrefix(secondRoot.path + "/") ||
                $0 == firstRoot.path || $0 == secondRoot.path
        })
    }

    func testReportsOnlyExplicitlyCreatedDirectory() throws {
        let root = try makeTemporaryRoot()
        let directory = root.appendingPathComponent("fresh-directory", isDirectory: true)
        let child = directory.appendingPathComponent("child.txt")
        let expectation = expectation(description: "created directory")
        let watcher = FolderWatcher()
        var matchingChangedPaths: [URL] = []
        var matchingNewDirectories: Set<URL> = []
        var received = false

        try watcher.start(roots: [root]) { paths, newDirectories, requiresRescan in
            if !received && paths.contains(where: { $0.path == directory.path }) {
                received = true
                matchingChangedPaths = paths
                matchingNewDirectories = newDirectories
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        try Data("child".utf8).write(to: child)

        wait(for: [expectation], timeout: 4)
        XCTAssertTrue(matchingChangedPaths.contains { $0.path == directory.path })
        XCTAssertTrue(matchingChangedPaths.contains { $0.path == child.path })
        XCTAssertEqual(
            Set(matchingNewDirectories.map(\.path)),
            Set([directory.path])
        )
        XCTAssertFalse(matchingNewDirectories.contains { $0.path == root.path })
    }

    func testRenamedDirectoryIsNotReportedAsNew() throws {
        let root = try makeTemporaryRoot()
        let original = root.appendingPathComponent("original-directory", isDirectory: true)
        let renamed = root.appendingPathComponent("renamed-directory", isDirectory: true)
        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: false)
        Thread.sleep(forTimeInterval: 0.4)

        let expectation = expectation(description: "renamed directory")
        let watcher = FolderWatcher()
        var renamedBatchNewDirectories: Set<URL> = []
        var renamedBatchPaths: [URL] = []
        var received = false

        try watcher.start(roots: [root]) { paths, newDirectories, _ in
            if !received && paths.contains(where: { $0.path == renamed.path }) {
                received = true
                renamedBatchNewDirectories = newDirectories
                renamedBatchPaths = paths
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try FileManager.default.moveItem(at: original, to: renamed)

        wait(for: [expectation], timeout: 4)
        XCTAssertTrue(renamedBatchPaths.contains { $0.path == renamed.path })
        XCTAssertTrue(renamedBatchNewDirectories.isEmpty)
    }

    func testStopSuppressesQueuedAndFutureCallbacksAndRestartReplacesHandler() throws {
        let root = try makeTemporaryRoot()
        let queuedFile = root.appendingPathComponent("queued.txt")
        let stoppedFile = root.appendingPathComponent("stopped.txt")
        let restartedFile = root.appendingPathComponent("restarted.txt")
        let watcher = FolderWatcher()
        var firstHandlerCount = 0

        try watcher.start(roots: [root]) { _, _, _ in
            firstHandlerCount += 1
        }
        try Data("queued".utf8).write(to: queuedFile)
        Thread.sleep(forTimeInterval: 0.6)
        watcher.stop()

        try Data("stopped".utf8).write(to: stoppedFile)
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        XCTAssertEqual(firstHandlerCount, 0)

        let expectation = expectation(description: "restarted watcher")
        var secondHandlerPaths: Set<String> = []
        var secondHandlerWasMainThread = true
        try watcher.start(roots: [root]) { paths, _, _ in
            secondHandlerWasMainThread = secondHandlerWasMainThread && Thread.isMainThread
            for path in paths {
                secondHandlerPaths.insert(path.path)
            }
            if secondHandlerPaths.contains(restartedFile.path) {
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try Data("restarted".utf8).write(to: restartedFile)

        wait(for: [expectation], timeout: 4)
        XCTAssertEqual(firstHandlerCount, 0)
        XCTAssertTrue(secondHandlerWasMainThread)
        XCTAssertTrue(secondHandlerPaths.contains(restartedFile.path))
    }

    func testDeinitStopsWatcherWithoutRetainCycle() throws {
        let root = try makeTemporaryRoot()
        weak var weakWatcher: FolderWatcher?

        autoreleasepool {
            let watcher = FolderWatcher()
            weakWatcher = watcher
            try? watcher.start(roots: [root]) { _, _, _ in }
        }

        XCTAssertNil(weakWatcher)
    }

    func testActualRootChangeRequestsFullRescan() throws {
        let root = try makeTemporaryRoot()
        let expectation = expectation(description: "root changed")
        let watcher = FolderWatcher()
        var receivedRescan = false
        var receivedNewDirectories: Set<URL> = []

        try watcher.start(roots: [root]) { _, newDirectories, requiresFullRescan in
            if requiresFullRescan && !receivedRescan {
                receivedRescan = true
                receivedNewDirectories = newDirectories
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try FileManager.default.removeItem(at: root)

        wait(for: [expectation], timeout: 4)
        XCTAssertTrue(receivedRescan)
        XCTAssertTrue(receivedNewDirectories.isEmpty)
    }

    func testSymlinkRootMapsPhysicalEventsToLogicalRoot() throws {
        let base = try makeTemporaryRoot()
        let target = base.appendingPathComponent("physical-target", isDirectory: true)
        let link = base.appendingPathComponent("logical-link")
        let physicalFile = target.appendingPathComponent("file.txt")
        let logicalFile = link.appendingPathComponent("file.txt")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        Thread.sleep(forTimeInterval: 0.4)

        let expectation = expectation(description: "symlink root event mapping")
        let watcher = FolderWatcher()
        var observedPaths: Set<String> = []

        try watcher.start(roots: [link]) { paths, _, _ in
            for path in paths {
                observedPaths.insert(path.path)
            }
            if observedPaths.contains(logicalFile.path) {
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try Data("mapped".utf8).write(to: physicalFile)

        wait(for: [expectation], timeout: 4)
        XCTAssertTrue(observedPaths.contains(logicalFile.path))
        XCTAssertFalse(observedPaths.contains(physicalFile.path))
    }

    func testPreexistingDirectoryFlushedAtStartIsNotReportedAsNew() throws {
        let root = try makeTemporaryRoot()
        let existingDirectory = root.appendingPathComponent("already-existing", isDirectory: true)
        let newDirectory = root.appendingPathComponent("created-after-start", isDirectory: true)
        try FileManager.default.createDirectory(
            at: existingDirectory,
            withIntermediateDirectories: false
        )

        let expectation = expectation(description: "new directory after start")
        let watcher = FolderWatcher()
        var observedNewDirectories: Set<String> = []

        try watcher.start(roots: [root]) { paths, newDirectories, _ in
            for directory in newDirectories {
                observedNewDirectories.insert(directory.path)
            }
            if paths.contains(where: { $0.path == newDirectory.path }) &&
                observedNewDirectories.contains(newDirectory.path) {
                expectation.fulfill()
            }
        }
        addTeardownBlock {
            watcher.stop()
        }

        try FileManager.default.createDirectory(at: newDirectory, withIntermediateDirectories: false)

        wait(for: [expectation], timeout: 4)
        XCTAssertFalse(observedNewDirectories.contains(existingDirectory.path))
        XCTAssertTrue(observedNewDirectories.contains(newDirectory.path))
    }

    func testClassifierMapsPhysicalRootAndClassifiesNewDirectories() throws {
        let rootURL = try makeTemporaryRoot()
        let targetURL = rootURL.appendingPathComponent("target-directory", isDirectory: true)
        let linkURL = rootURL.appendingPathComponent("linked-root")
        try FileManager.default.createDirectory(at: targetURL, withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: targetURL)

        let root = try WatcherRoot(url: linkURL)
        guard let physicalRoot = (try targetURL.resourceValues(
            forKeys: [.canonicalPathKey]
        )).canonicalPath else {
            XCTFail("Expected a physical watch root mapping")
            return
        }
        XCTAssertTrue(root.matchingPaths.contains(physicalRoot))

        let createdDirectory = root.logicalPath + "/created"
        let batch = WatcherEventClassifier.classify(
            events: [
                RawWatcherEvent(
                    path: physicalRoot + "/created",
                    flags: WatcherEventClassifier.itemCreated |
                        WatcherEventClassifier.itemIsDir |
                        FSEventStreamEventFlags(kFSEventStreamEventFlagItemXattrMod)
                )
            ],
            roots: [root]
        )

        XCTAssertEqual(batch.changedPaths.map(\.path), [createdDirectory])
        XCTAssertEqual(Set(batch.newDirectories.map(\.path)), Set([createdDirectory]))
        XCTAssertFalse(batch.requiresFullRescan)
    }

    func testClassifierRejectsRenamesClonesRemovalsAndLinksAsNewDirectories() throws {
        let rootURL = try makeTemporaryRoot()
        let root = try WatcherRoot(url: rootURL)
        let baseFlags = WatcherEventClassifier.itemCreated | WatcherEventClassifier.itemIsDir
        let disallowedFlags: [FSEventStreamEventFlags] = [
            WatcherEventClassifier.itemRemoved,
            WatcherEventClassifier.itemRenamed,
            WatcherEventClassifier.itemCloned,
            WatcherEventClassifier.itemIsSymlink,
            WatcherEventClassifier.itemIsHardlink,
            WatcherEventClassifier.itemIsLastHardlink
        ]

        for (index, flag) in disallowedFlags.enumerated() {
            let batch = WatcherEventClassifier.classify(
                events: [
                    RawWatcherEvent(
                        path: root.logicalPath + "/directory-\(index)",
                        flags: baseFlags | flag
                    )
                ],
                roots: [root]
            )
            XCTAssertTrue(batch.newDirectories.isEmpty)
        }

        let fileBatch = WatcherEventClassifier.classify(
            events: [
                RawWatcherEvent(
                    path: root.logicalPath + "/file.txt",
                    flags: WatcherEventClassifier.itemCreated |
                        FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile)
                )
            ],
            roots: [root]
        )
        XCTAssertTrue(fileBatch.newDirectories.isEmpty)

        let rootEvent = WatcherEventClassifier.classify(
            events: [
                RawWatcherEvent(path: root.logicalPath, flags: baseFlags)
            ],
            roots: [root]
        )
        XCTAssertTrue(rootEvent.newDirectories.isEmpty)
    }

    func testClassifierSafeOverflowAndOverloadHandling() throws {
        let rootURL = try makeTemporaryRoot()
        let root = try WatcherRoot(url: rootURL)
        let createdDirectory = WatcherEventClassifier.itemCreated |
            WatcherEventClassifier.itemIsDir
        let rescanFlags: [FSEventStreamEventFlags] = [
            FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs),
            FSEventStreamEventFlags(kFSEventStreamEventFlagUserDropped),
            FSEventStreamEventFlags(kFSEventStreamEventFlagKernelDropped),
            FSEventStreamEventFlags(kFSEventStreamEventFlagEventIdsWrapped),
            FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged),
            FSEventStreamEventFlags(kFSEventStreamEventFlagMount),
            FSEventStreamEventFlags(kFSEventStreamEventFlagUnmount)
        ]

        for (index, flag) in rescanFlags.enumerated() {
            let batch = WatcherEventClassifier.classify(
                events: [
                    RawWatcherEvent(
                        path: root.logicalPath + "/directory-\(index)",
                        flags: createdDirectory | flag
                    )
                ],
                roots: [root]
            )
            XCTAssertTrue(batch.requiresFullRescan)
            XCTAssertTrue(batch.newDirectories.isEmpty)
            XCTAssertEqual(batch.changedPaths.count, 1)
        }

        let droppedOutsideRoot = WatcherEventClassifier.classify(
            events: [
                RawWatcherEvent(
                    path: "/",
                    flags: FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs) |
                        FSEventStreamEventFlags(kFSEventStreamEventFlagUserDropped)
                )
            ],
            roots: [root]
        )
        XCTAssertTrue(droppedOutsideRoot.requiresFullRescan)
        XCTAssertTrue(droppedOutsideRoot.changedPaths.isEmpty)
        XCTAssertTrue(droppedOutsideRoot.newDirectories.isEmpty)

        let rawOverloadEvents = Array(
            repeating: RawWatcherEvent(
                path: root.logicalPath + "/same-directory",
                flags: createdDirectory
            ),
            count: WatcherEventClassifier.maxRawEventsPerBatch + 1
        )
        let rawOverload = WatcherEventClassifier.classify(
            events: rawOverloadEvents,
            roots: [root]
        )
        XCTAssertTrue(rawOverload.requiresFullRescan)
        XCTAssertTrue(rawOverload.newDirectories.isEmpty)
        XCTAssertEqual(rawOverload.changedPaths.count, 1)

        let manyNewDirectories = (0...WatcherEventClassifier.maxNewDirectoriesPerBatch).map {
            RawWatcherEvent(
                path: root.logicalPath + "/directory-\($0)",
                flags: createdDirectory
            )
        }
        let directoryOverload = WatcherEventClassifier.classify(
            events: manyNewDirectories,
            roots: [root]
        )
        XCTAssertTrue(directoryOverload.requiresFullRescan)
        XCTAssertTrue(directoryOverload.newDirectories.isEmpty)
        XCTAssertEqual(
            directoryOverload.changedPaths.count,
            WatcherEventClassifier.maxNewDirectoriesPerBatch + 1
        )
    }

    func testClassifierExcludesSiblingPrefixAndHistorySentinel() throws {
        let rootURL = try makeTemporaryRoot()
        let root = try WatcherRoot(url: rootURL)
        let sibling = root.logicalPath + "-sibling/file.txt"
        let historyBatch = WatcherEventClassifier.classify(
            events: [
                RawWatcherEvent(
                    path: root.logicalPath,
                    flags: FSEventStreamEventFlags(kFSEventStreamEventFlagHistoryDone)
                )
            ],
            roots: [root]
        )
        XCTAssertTrue(historyBatch.changedPaths.isEmpty)
        XCTAssertFalse(historyBatch.requiresFullRescan)

        let siblingBatch = WatcherEventClassifier.classify(
            events: [
                RawWatcherEvent(
                    path: sibling,
                    flags: WatcherEventClassifier.itemCreated |
                        FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile)
                )
            ],
            roots: [root]
        )
        XCTAssertTrue(siblingBatch.changedPaths.isEmpty)
        XCTAssertTrue(siblingBatch.newDirectories.isEmpty)
    }

    private func makeTemporaryRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CloudOmitWatcherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
        }
        Thread.sleep(forTimeInterval: 0.4)
        return root
    }
}
