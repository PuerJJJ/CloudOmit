import Foundation
import XCTest
@testable import CloudOmitCore

private final class UserInfoOnlyProgress: Progress, @unchecked Sendable {
    override var fileOperationKind: Progress.FileOperationKind? {
        get {
            nil
        }
        set {
        }
    }
}

final class ProgressTests: XCTestCase {
    func testTransferReadingMemberwiseInitializer() {
        let fileURL = URL(fileURLWithPath: "/tmp/cloudomit/sample.bin")
        let reading = TransferReading(
            id: "file:upload:/tmp/cloudomit/sample.bin",
            url: fileURL,
            uploading: true,
            completed: 25,
            total: 100,
            itemCount: 4,
            bytesPerSecond: 12.5,
            stalled: true,
            status: "waiting"
        )
        XCTAssertEqual(reading.id, "file:upload:/tmp/cloudomit/sample.bin")
        XCTAssertEqual(reading.url, fileURL)
        XCTAssertTrue(reading.uploading)
        XCTAssertEqual(reading.completed, 25)
        XCTAssertEqual(reading.total, 100)
        XCTAssertEqual(reading.itemCount, 4)
        XCTAssertEqual(reading.bytesPerSecond, 12.5)
        XCTAssertTrue(reading.stalled)
        XCTAssertEqual(reading.status, "waiting")
    }

    func testOperationKindClassification() {
        XCTAssertEqual(
            TransferClassification.direction(operationKind: Progress.FileOperationKind.uploading),
            .upload
        )
        XCTAssertEqual(
            TransferClassification.direction(operationKind: Progress.FileOperationKind.uploading.rawValue),
            .upload
        )
        XCTAssertEqual(
            TransferClassification.direction(operationKind: Progress.FileOperationKind.downloading.rawValue),
            .download
        )
        XCTAssertEqual(
            TransferClassification.direction(operationKind: Progress.FileOperationKind.receiving.rawValue),
            .download
        )
        XCTAssertEqual(
            TransferClassification.direction(
                operationKind: Progress.FileOperationKind.decompressingAfterDownloading.rawValue
            ),
            .download
        )
        XCTAssertNil(
            TransferClassification.direction(operationKind: Progress.FileOperationKind.copying.rawValue)
        )
        XCTAssertEqual(
            TransferClassification.direction(
                operationKind: Progress.FileOperationKind.copying.rawValue,
                uploadingHint: true
            ),
            .upload
        )
        XCTAssertEqual(
            TransferClassification.direction(
                operationKind: Progress.FileOperationKind.copying.rawValue,
                downloadingHint: true
            ),
            .download
        )
    }

    func testProgressUserInfoKindFallback() {
        let progress = UserInfoOnlyProgress(
            parent: nil,
            userInfo: [
                ProgressUserInfoKey.fileOperationKindKey: Progress.FileOperationKind.uploading.rawValue
            ]
        )
        progress.totalUnitCount = 4096
        progress.completedUnitCount = 1024
        progress.setUserInfoObject(NSNumber(value: 7), forKey: .fileTotalCountKey)
        progress.setUserInfoObject(NSNumber(value: 3), forKey: .fileCompletedCountKey)
        let snapshot = ProgressSnapshot(progress: progress)
        XCTAssertNil(progress.fileOperationKind)
        XCTAssertEqual(snapshot.operationKind, Progress.FileOperationKind.uploading.rawValue)
        XCTAssertEqual(
            TransferClassification.direction(operationKind: snapshot.operationKind),
            .upload
        )
        XCTAssertEqual(snapshot.completedUnitCount, 1024)
        XCTAssertEqual(snapshot.totalUnitCount, 4096)
        XCTAssertEqual(snapshot.fileCompletedCount, 3)
        XCTAssertEqual(snapshot.fileTotalCount, 7)

        let directProgress = Progress.discreteProgress(totalUnitCount: 2048)
        directProgress.fileOperationKind = .downloading
        let directSnapshot = ProgressSnapshot(progress: directProgress)
        XCTAssertEqual(
            TransferClassification.direction(operationKind: directSnapshot.operationKind),
            .download
        )
    }

    func testStatusClassification() {
        XCTAssertEqual(
            TransferClassification.status(
                completed: 50,
                total: 100,
                isFinished: false,
                isCancelled: false,
                isPaused: false,
                hasError: false,
                waiting: false
            ),
            "active"
        )
        XCTAssertEqual(
            TransferClassification.status(
                completed: 50,
                total: 100,
                isFinished: false,
                isCancelled: false,
                isPaused: true,
                hasError: false,
                waiting: false
            ),
            "waiting"
        )
        XCTAssertEqual(
            TransferClassification.status(
                completed: 100,
                total: 100,
                isFinished: false,
                isCancelled: false,
                isPaused: false,
                hasError: false,
                waiting: false
            ),
            "completed"
        )
        XCTAssertEqual(
            TransferClassification.status(
                completed: 10,
                total: 100,
                isFinished: false,
                isCancelled: false,
                isPaused: false,
                hasError: false,
                waiting: true
            ),
            "waiting"
        )
        XCTAssertEqual(
            TransferClassification.status(
                completed: 100,
                total: 100,
                isFinished: true,
                isCancelled: true,
                isPaused: false,
                hasError: false,
                waiting: false
            ),
            "error"
        )
        XCTAssertEqual(
            TransferClassification.status(
                completed: 0,
                total: 0,
                isFinished: true,
                isCancelled: false,
                isPaused: false,
                hasError: false,
                waiting: false
            ),
            "completed"
        )
        XCTAssertEqual(
            TransferClassification.status(
                completed: 0,
                total: 0,
                isFinished: false,
                isCancelled: false,
                isPaused: false,
                hasError: true,
                waiting: false
            ),
            "error"
        )
    }

    func testObservedResourceClassification() {
        var values = ObservedResourceState()
        values.isUbiquitous = true
        values.isUploading = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: values, previousDirection: nil),
            ObservedTransferOutcome(direction: .upload, state: .active)
        )

        values.isUploading = false
        values.isDownloading = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: values, previousDirection: nil),
            ObservedTransferOutcome(direction: .download, state: .active)
        )

        values.isDownloading = false
        values.isUploaded = false
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: values, previousDirection: nil),
            ObservedTransferOutcome(direction: .upload, state: .waiting)
        )

        values.uploadExcluded = true
        XCTAssertNil(
            TransferClassification.observedOutcome(values: values, previousDirection: nil)
        )

        values.uploadExcluded = false
        values.isUploaded = true
        values.downloadRequested = true
        values.downloadNotDownloaded = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: values, previousDirection: nil),
            ObservedTransferOutcome(direction: .download, state: .waiting)
        )

        values.downloadRequested = false
        values.downloadNotDownloaded = false
        values.downloadIsCurrent = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: values, previousDirection: .download),
            ObservedTransferOutcome(direction: .download, state: .completed)
        )
        XCTAssertNil(
            TransferClassification.observedOutcome(values: values, previousDirection: nil)
        )

        values.downloadIsCurrent = false
        values.isUploaded = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: values, previousDirection: .upload),
            ObservedTransferOutcome(direction: .upload, state: .completed)
        )

        var errorValues = ObservedResourceState()
        errorValues.isUbiquitous = true
        errorValues.isDownloading = true
        errorValues.uploadError = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: errorValues, previousDirection: nil),
            ObservedTransferOutcome(direction: .upload, state: .error)
        )

        errorValues.downloadError = true
        XCTAssertEqual(
            TransferClassification.observedOutcome(values: errorValues, previousDirection: .download),
            ObservedTransferOutcome(direction: .download, state: .error)
        )
    }

    func testGlobalProgressDeduplicatesPerDirection() {
        let olderUpload = TransferReadingCandidate(
            reading: TransferReading(
                id: "unstable-upload-a",
                url: nil,
                uploading: true,
                completed: 10,
                total: 100,
                status: "active"
            ),
            updatedAt: 10
        )
        let newerUpload = TransferReadingCandidate(
            reading: TransferReading(
                id: "unstable-upload-b",
                url: nil,
                uploading: true,
                completed: 55,
                total: 100,
                status: "active"
            ),
            updatedAt: 20
        )
        let download = TransferReadingCandidate(
            reading: TransferReading(
                id: "unstable-download",
                url: nil,
                uploading: false,
                completed: 30,
                total: 100,
                status: "active"
            ),
            updatedAt: 15
        )
        let fileURL = URL(fileURLWithPath: "/tmp/cloudomit/project/file.bin")
        let fileUpload = TransferReadingCandidate(
            reading: TransferReading(
                id: "unstable-file",
                url: fileURL,
                uploading: true,
                completed: 20,
                total: 40,
                status: "active"
            ),
            updatedAt: 12
        )
        let candidates = [olderUpload, newerUpload, download, fileUpload]
        let reduced = TransferReadingReducer.deduplicate(candidates)
        XCTAssertEqual(reduced.count, 3)
        let globalUploads = reduced.filter { reading in
            reading.url == nil && reading.uploading
        }
        XCTAssertEqual(globalUploads.count, 1)
        XCTAssertEqual(globalUploads.first?.completed, 55)
        XCTAssertEqual(globalUploads.first?.id, "global:upload")
        XCTAssertNil(globalUploads.first?.url)

        let globalDownloads = reduced.filter { reading in
            reading.url == nil && !reading.uploading
        }
        XCTAssertEqual(globalDownloads.count, 1)
        XCTAssertEqual(globalDownloads.first?.id, "global:download")
        XCTAssertNotEqual(globalUploads.first?.id, globalDownloads.first?.id)
        XCTAssertEqual(Set(reduced.map { reading in reading.id }).count, 3)

        let reversedReduced = TransferReadingReducer.deduplicate(candidates.reversed())
        XCTAssertEqual(reduced.map { reading in reading.id }, reversedReduced.map { reading in reading.id })
        XCTAssertEqual(TransferReadingReducer.sortedUniqueReadings(Array(reduced.reversed())), reduced)
    }

    func testFileDeduplicationUsesCanonicalStableIdentifiers() {
        let canonicalURL = URL(fileURLWithPath: "/tmp/cloudomit/project/data.bin")
        let lexicalURL = URL(fileURLWithPath: "/tmp/cloudomit/project/../project/data.bin")
        let first = TransferReadingCandidate(
            reading: TransferReading(
                id: "first",
                url: lexicalURL,
                uploading: true,
                completed: 10,
                total: 100,
                status: "active"
            ),
            updatedAt: 1
        )
        let second = TransferReadingCandidate(
            reading: TransferReading(
                id: "second",
                url: canonicalURL,
                uploading: true,
                completed: 75,
                total: 100,
                status: "active"
            ),
            updatedAt: 2
        )
        let download = TransferReadingCandidate(
            reading: TransferReading(
                id: "download",
                url: canonicalURL,
                uploading: false,
                completed: 20,
                total: 100,
                status: "active"
            ),
            updatedAt: 3
        )
        let reduced = TransferReadingReducer.deduplicate([first, second, download])
        XCTAssertEqual(reduced.count, 2)
        let upload = reduced.first { reading in reading.uploading }
        let downloadReading = reduced.first { reading in !reading.uploading }
        XCTAssertEqual(upload?.completed, 75)
        XCTAssertEqual(upload?.url?.path, canonicalURL.path)
        XCTAssertEqual(
            upload?.id,
            TransferClassification.identifier(url: canonicalURL, uploading: true)
        )
        XCTAssertEqual(
            downloadReading?.id,
            TransferClassification.identifier(url: canonicalURL, uploading: false)
        )
        XCTAssertNotEqual(upload?.id, downloadReading?.id)
        XCTAssertEqual(
            TransferClassification.identifier(url: nil, uploading: true),
            "global:upload"
        )
        XCTAssertEqual(
            TransferClassification.identifier(url: nil, uploading: false),
            "global:download"
        )
    }

    func testRateTrackerDecaysAndDetectsStall() {
        var tracker = TransferRateTracker(startedAt: 0)
        XCTAssertNil(
            tracker.record(
                completed: 0,
                at: 0,
                reportedThroughput: nil,
                activity: true
            )
        )
        let measured = tracker.record(
            completed: 1024,
            at: 1,
            reportedThroughput: nil,
            activity: true
        )
        XCTAssertEqual(measured ?? -1, 1024, accuracy: 0.001)
        XCTAssertEqual(tracker.currentRate(at: 3) ?? -1, 1024, accuracy: 0.001)
        XCTAssertEqual(tracker.currentRate(at: 12) ?? -1, 0, accuracy: 0.001)
        XCTAssertFalse(tracker.isStalled(at: 12, stallInterval: 12))
        XCTAssertTrue(tracker.isStalled(at: 13, stallInterval: 12))
        let reset = tracker.record(
            completed: 0,
            at: 14,
            reportedThroughput: nil,
            activity: true
        )
        XCTAssertNil(reset)
        XCTAssertFalse(tracker.isStalled(at: 15, stallInterval: 12))

        var reportedTracker = TransferRateTracker(startedAt: 0)
        XCTAssertEqual(
            reportedTracker.record(
                completed: 0,
                at: 0,
                reportedThroughput: 250.5,
                activity: true
            ) ?? -1,
            250.5,
            accuracy: 0.001
        )
        XCTAssertEqual(reportedTracker.currentRate(at: 9) ?? -1, 250.5, accuracy: 0.001)
        XCTAssertEqual(reportedTracker.currentRate(at: 11) ?? -1, 0, accuracy: 0.001)
    }

    func testFileMonitoringRequiresProjectAndRejectsSensitivePaths() {
        let root = URL(fileURLWithPath: "/Examples/Studio", isDirectory: true)
        let file = root.appendingPathComponent("test.swift", isDirectory: false)
        let projects = [root: "sample"]
        XCTAssertFalse(TransferFileScanner.allows(file, in: [:]))
        XCTAssertTrue(TransferFileScanner.allows(file, in: projects))
        for name in [".git/config", ".env", "data.sqlite", "Example.app/Info.plist", "../StudioTwo/file.swift"] {
            XCTAssertFalse(TransferFileScanner.allows(root.appendingPathComponent(name, isDirectory: false), in: projects))
        }
        XCTAssertFalse(TransferFileScanner.allows(root.appendingPathComponent("cache", isDirectory: true), in: projects))
    }

    func testSingleFileTargetsAndIncrementalFolderCache() throws {
        let folderURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CloudOmitProgressTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: folderURL)
        }
        let fileURL = folderURL.appendingPathComponent("recent.part")
        try Data("payload".utf8).write(to: fileURL)

        let supplied = TransferFileScanner.suppliedTargets([folderURL, fileURL, fileURL])
        XCTAssertEqual(supplied.map { url in url.path }, [folderURL.path, fileURL.path])
        let directoryRoots = TransferFileScanner.authorizedRoots([folderURL, fileURL])
        XCTAssertEqual(directoryRoots.map { url in url.path }, [folderURL.path])

        let firstDate = Date()
        let first = TransferFileScanner.scan(
            TransferScanRequest(
                roots: [folderURL],
                tracked: [:],
                knownFingerprints: [:],
                now: firstDate
            )
        )
        XCTAssertTrue(first.files.isEmpty)
        XCTAssertEqual(first.fingerprints.count, 1)
        XCTAssertEqual(first.fingerprints.values.first?.lastSeenAt, firstDate)

        let secondDate = firstDate.addingTimeInterval(1)
        let cached = TransferFileScanner.scan(
            TransferScanRequest(
                roots: [folderURL],
                tracked: [:],
                knownFingerprints: first.fingerprints,
                now: secondDate
            )
        )
        XCTAssertTrue(cached.files.isEmpty)
        XCTAssertFalse(cached.fingerprints.values.contains { fingerprint in
            fingerprint.lastSeenAt == secondDate
        })

        let thirdDate = firstDate.addingTimeInterval(2)
        let explicitFile = TransferFileScanner.scan(
            TransferScanRequest(
                roots: [fileURL],
                tracked: [:],
                knownFingerprints: first.fingerprints,
                now: thirdDate
            )
        )
        XCTAssertTrue(explicitFile.files.isEmpty)
        XCTAssertTrue(explicitFile.fingerprints.values.contains { fingerprint in
            fingerprint.lastSeenAt == thirdDate
        })
    }

    func testMonitorInjectedReadingsHaveNoInitialSideEffects() async {
        let injected = [
            TransferReading(
                id: "global:upload",
                url: nil,
                uploading: true,
                completed: 50,
                total: 100,
                itemCount: 2,
                bytesPerSecond: 15,
                stalled: false,
                status: "active"
            )
        ]
        await MainActor.run {
            let monitor = TransferMonitor(readings: injected)
            XCTAssertEqual(monitor.readings, injected)
            monitor.observe([])
            monitor.stop()
            XCTAssertEqual(monitor.readings, injected)

            let defaultMonitor = TransferMonitor()
            XCTAssertTrue(defaultMonitor.readings.isEmpty)
            defaultMonitor.stop()
        }
    }

    func testMenuSummaryCombinesDirectionSpeedsAndProgress() throws {
        let readings = [
            TransferReading(
                id: "global:upload",
                url: nil,
                uploading: true,
                completed: 50,
                total: 100,
                itemCount: 12,
                bytesPerSecond: 2_000,
                status: "active"
            ),
            TransferReading(
                id: "global:download",
                url: nil,
                uploading: false,
                completed: 25,
                total: 100,
                itemCount: 3,
                bytesPerSecond: 500,
                status: "active"
            ),
            TransferReading(
                id: "file:upload:/tmp/example.bin",
                url: URL(fileURLWithPath: "/tmp/example.bin"),
                uploading: true,
                completed: 99,
                total: 100,
                itemCount: 99,
                bytesPerSecond: 99_000,
                status: "active"
            )
        ]
        let summary = try XCTUnwrap(TransferMenuSummary(readings: readings))
        XCTAssertEqual(summary.uploadBytesPerSecond, 2_000)
        XCTAssertEqual(summary.downloadBytesPerSecond, 500)
        XCTAssertEqual(summary.completedBytes, 75)
        XCTAssertEqual(summary.totalBytes, 200)
        XCTAssertEqual(summary.itemCount, 15)
        XCTAssertEqual(try XCTUnwrap(summary.progressFraction), 0.375, accuracy: 0.0001)
        XCTAssertTrue(summary.isUploading)
        XCTAssertTrue(summary.isDownloading)
    }

    func testMenuSummaryUsesActiveReadingsAndFallsBackWhenIdle() throws {
        let completed = TransferReading(
            id: "global:upload",
            url: nil,
            uploading: true,
            completed: 100,
            total: 100,
            itemCount: 8,
            bytesPerSecond: 9_999,
            status: "completed"
        )
        let activeDownload = TransferReading(
            id: "global:download",
            url: nil,
            uploading: false,
            completed: 40,
            total: 80,
            itemCount: 4,
            bytesPerSecond: 750,
            status: "active"
        )
        let active = try XCTUnwrap(TransferMenuSummary(readings: [completed, activeDownload]))
        XCTAssertNil(active.uploadBytesPerSecond)
        XCTAssertEqual(active.downloadBytesPerSecond, 750)
        XCTAssertEqual(active.itemCount, 4)
        XCTAssertEqual(try XCTUnwrap(active.progressFraction), 0.5, accuracy: 0.0001)
        XCTAssertFalse(active.isUploading)
        XCTAssertTrue(active.isDownloading)

        let finished = try XCTUnwrap(TransferMenuSummary(readings: [completed]))
        XCTAssertNil(finished.uploadBytesPerSecond)
        XCTAssertEqual(finished.progressFraction, 1)
        XCTAssertEqual(finished.itemCount, 8)
        XCTAssertTrue(finished.isUploading)
        XCTAssertNil(TransferMenuSummary(readings: []))
    }

    func testProgressRelayCoalescesSnapshotsAndDeliversOnMain() async {
        final class Box: @unchecked Sendable {
            var received: [ProgressSnapshot] = []
            var deliveredOnMain = false
            var relay: ProgressRelay?
        }
        let box = Box()
        let delivered = expectation(description: "coalesced snapshot delivered")
        await MainActor.run {
            let first = Progress.discreteProgress(totalUnitCount: 100)
            first.completedUnitCount = 10
            let second = Progress.discreteProgress(totalUnitCount: 100)
            second.completedUnitCount = 70
            let relay = ProgressRelay(minimumInterval: 0.2) { snapshot in
                box.deliveredOnMain = Thread.isMainThread
                box.received.append(snapshot)
                delivered.fulfill()
            }
            box.relay = relay
            relay.submit(ProgressSnapshot(progress: first))
            relay.submit(ProgressSnapshot(progress: second))
        }
        await fulfillment(of: [delivered], timeout: 2)
        let result = await MainActor.run { () -> ([ProgressSnapshot], Bool) in
            let output = (box.received, box.deliveredOnMain)
            box.relay = nil
            return output
        }
        XCTAssertTrue(result.1)
        XCTAssertEqual(result.0.count, 1)
        XCTAssertEqual(result.0.first?.completedUnitCount, 70)
    }
}
