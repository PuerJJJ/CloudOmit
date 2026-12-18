import Darwin
import Foundation

private enum BenchmarkError: LocalizedError {
    case unsafeTemporaryRoot(String)
    case fileCreationFailed(String)
    case unexpectedHitCount(actual: Int, expected: Int)
    case unexpectedFileCount(actual: Int, expected: Int)
    case unexpectedByteCount(actual: Int64, expected: Int64)
    case duplicateHitPaths(unique: Int, expected: Int)
    case hitOutsideRoot(String)
    case cleanupFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsafeTemporaryRoot(let path):
            return "Refusing non-local or iCloud temporary root: \(path)"
        case .fileCreationFailed(let path):
            return "Could not create synthetic file: \(path)"
        case .unexpectedHitCount(let actual, let expected):
            return "Expected \(expected) cache hits, received \(actual)"
        case .unexpectedFileCount(let actual, let expected):
            return "Expected \(expected) scanned files, received \(actual)"
        case .unexpectedByteCount(let actual, let expected):
            return "Expected \(expected) scanned bytes, received \(actual)"
        case .duplicateHitPaths(let unique, let expected):
            return "Expected \(expected) unique hit paths, received \(unique)"
        case .hitOutsideRoot(let path):
            return "Cache hit escaped the synthetic temporary root: \(path)"
        case .cleanupFailed(let path):
            return "Could not remove synthetic temporary root: \(path)"
        }
    }
}

private struct TimedResult<Value> {
    let value: Value
    let milliseconds: Double
}

private func measure<Value>(_ operation: () throws -> Value) rethrows -> TimedResult<Value> {
    let start = DispatchTime.now().uptimeNanoseconds
    let value = try operation()
    let end = DispatchTime.now().uptimeNanoseconds
    return TimedResult(
        value: value,
        milliseconds: Double(end - start) / 1_000_000
    )
}

private func isInsideICloud(_ url: URL) -> Bool {
    let candidates = [
        url.standardizedFileURL,
        url.standardizedFileURL.resolvingSymlinksInPath()
    ]
    for candidate in candidates {
        let components = candidate.pathComponents
        guard components.count >= 2 else { continue }
        for index in 0..<(components.count - 1) {
            let first = components[index]
            let second = components[index + 1]
            if first == "Library" && (second == "Mobile Documents" || second == "CloudStorage") {
                return true
            }
        }
    }
    return false
}

private func isContained(_ candidate: URL, in container: URL) -> Bool {
    let containerComponents = container.standardizedFileURL.pathComponents
    let candidateComponents = candidate.standardizedFileURL.pathComponents
    return candidateComponents.count >= containerComponents.count
        && Array(candidateComponents.prefix(containerComponents.count)) == containerComponents
}

private func createFile(at url: URL, contents: Data) throws {
    guard FileManager.default.createFile(atPath: url.path, contents: contents) else {
        throw BenchmarkError.fileCreationFailed(url.path)
    }
}

private func removeRoot(_ root: URL) throws {
    do {
        try FileManager.default.removeItem(at: root)
    } catch {
        throw BenchmarkError.cleanupFailed(root.path)
    }
    guard !FileManager.default.fileExists(atPath: root.path) else {
        throw BenchmarkError.cleanupFailed(root.path)
    }
}

@main
struct ScanBenchmark {
    private static let projectCount = 200
    private static let shardCount = 10
    private static let filesPerShard = 50
    private static let ordinaryRootFileCount = 50
    private static let filesPerProject = shardCount * filesPerShard
    private static let expectedCacheFileCount = projectCount * filesPerProject
    private static let expectedCacheByteCount = Int64(expectedCacheFileCount)
    private static let incrementalProjectIndex = projectCount / 2

    static func main() {
        do {
            try run()
        } catch {
            let message = "Benchmark failed: \(error.localizedDescription)\n"
            FileHandle.standardError.write(Data(message.utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func run() throws {
        let temporaryBase = FileManager.default.temporaryDirectory
        guard temporaryBase.isFileURL, !isInsideICloud(temporaryBase) else {
            throw BenchmarkError.unsafeTemporaryRoot(temporaryBase.path)
        }

        let root = temporaryBase
            .standardizedFileURL
            .appendingPathComponent("CloudOmitBenchmark-\(UUID().uuidString)", isDirectory: true)
        var cleanupPending = true
        defer {
            if cleanupPending {
                try? FileManager.default.removeItem(at: root)
            }
        }

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let fixture = try createFixture(at: root)
        let incrementalRoot = root.appendingPathComponent(
            String(format: "project-%03d", incrementalProjectIndex),
            isDirectory: true
        )

        let full = try measure {
            try CacheScanner.scan(
                root: root,
                enabled: CacheRules.defaults,
                custom: [],
                under: nil
            )
        }
        let incremental = try measure {
            try CacheScanner.scan(
                root: root,
                enabled: CacheRules.defaults,
                custom: [],
                under: incrementalRoot
            )
        }

        try validateFullHits(full.value, root: root)
        try validateIncrementalHits(incremental.value, projectRoot: incrementalRoot)

        let fullFiles = full.value.reduce(0) { total, hit in total + hit.fileCount }
        let fullBytes = full.value.reduce(Int64(0)) { total, hit in total + hit.bytes }
        let incrementalFiles = incremental.value.reduce(0) { total, hit in total + hit.fileCount }
        let incrementalBytes = incremental.value.reduce(Int64(0)) { total, hit in total + hit.bytes }
        let speedup = incremental.milliseconds > 0
            ? full.milliseconds / incremental.milliseconds
            : Double.nan

        print("CloudOmit synthetic cache-scan benchmark")
        print("synthetic_root=non-iCloud temporaryDirectory UUID")
        print("project_count=\(projectCount)")
        print("cache_hit_count=\(full.value.count)")
        print("cache_file_count=\(fullFiles)")
        print("cache_byte_count=\(fullBytes)")
        print("ordinary_file_count=\(fixture.ordinaryFileCount)")
        print("ordinary_byte_count=\(fixture.ordinaryByteCount)")
        print(String(format: "full_scan_elapsed_ms=%.3f", full.milliseconds))
        print("incremental_scope=one project")
        print("incremental_hit_count=\(incremental.value.count)")
        print("incremental_file_count=\(incrementalFiles)")
        print("incremental_byte_count=\(incrementalBytes)")
        print(String(format: "incremental_scan_elapsed_ms=%.3f", incremental.milliseconds))
        print(String(format: "elapsed_speedup=%.2fx", speedup))

        try removeRoot(root)
        cleanupPending = false
        print("cleanup_verified=true")
    }

    private static func createFixture(at root: URL) throws -> (ordinaryFileCount: Int, ordinaryByteCount: Int64) {
        let manager = FileManager.default
        let cacheByte = Data([0x5a])
        let packageData = Data("{\"name\":\"synthetic-project\",\"private\":true}\n".utf8)
        let sourceData = Data("export const syntheticValue = 42;\n".utf8)
        let noteData = Data("Synthetic ordinary project file.\n".utf8)
        let rootNoteData = Data("Synthetic ordinary documentation file.\n".utf8)
        let cacheFileNames = (0..<filesPerShard).map {
            String(format: "entry-%03d.bin", $0)
        }
        var ordinaryFileCount = 0
        var ordinaryByteCount: Int64 = 0

        for projectIndex in 0..<projectCount {
            let projectName = String(format: "project-%03d", projectIndex)
            let projectRoot = root.appendingPathComponent(projectName, isDirectory: true)
            let packageURL = projectRoot.appendingPathComponent("package.json")
            let sourceURL = projectRoot.appendingPathComponent("src/source-000.txt")
            let noteURL = projectRoot.appendingPathComponent("notes/note-000.txt")
            let cacheRoot = projectRoot.appendingPathComponent(
                "node_modules/synthetic-package/cache",
                isDirectory: true
            )

            try manager.createDirectory(at: projectRoot, withIntermediateDirectories: true)
            try createFile(at: packageURL, contents: packageData)
            ordinaryFileCount += 1
            ordinaryByteCount += Int64(packageData.count)

            try manager.createDirectory(
                at: sourceURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try createFile(at: sourceURL, contents: sourceData)
            ordinaryFileCount += 1
            ordinaryByteCount += Int64(sourceData.count)

            try manager.createDirectory(
                at: noteURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try createFile(at: noteURL, contents: noteData)
            ordinaryFileCount += 1
            ordinaryByteCount += Int64(noteData.count)

            for shardIndex in 0..<shardCount {
                let shardRoot = cacheRoot.appendingPathComponent(
                    String(format: "shard-%02d", shardIndex),
                    isDirectory: true
                )
                try manager.createDirectory(at: shardRoot, withIntermediateDirectories: true)
                for fileName in cacheFileNames {
                    try createFile(
                        at: shardRoot.appendingPathComponent(fileName),
                        contents: cacheByte
                    )
                }
            }
        }

        let documentationRoot = root.appendingPathComponent("documentation", isDirectory: true)
        try manager.createDirectory(at: documentationRoot, withIntermediateDirectories: true)
        for noteIndex in 0..<ordinaryRootFileCount {
            let noteURL = documentationRoot.appendingPathComponent(
                String(format: "ordinary-%03d.txt", noteIndex)
            )
            try createFile(at: noteURL, contents: rootNoteData)
            ordinaryFileCount += 1
            ordinaryByteCount += Int64(rootNoteData.count)
        }

        return (ordinaryFileCount, ordinaryByteCount)
    }

    private static func validateFullHits(_ hits: [CacheHit], root: URL) throws {
        guard hits.count == projectCount else {
            throw BenchmarkError.unexpectedHitCount(actual: hits.count, expected: projectCount)
        }
        let totalFiles = hits.reduce(0) { total, hit in total + hit.fileCount }
        guard totalFiles == expectedCacheFileCount else {
            throw BenchmarkError.unexpectedFileCount(
                actual: totalFiles,
                expected: expectedCacheFileCount
            )
        }
        let totalBytes = hits.reduce(Int64(0)) { total, hit in total + hit.bytes }
        guard totalBytes == expectedCacheByteCount else {
            throw BenchmarkError.unexpectedByteCount(
                actual: totalBytes,
                expected: expectedCacheByteCount
            )
        }
        let uniquePaths = Set(hits.map { $0.url.standardizedFileURL.path })
        guard uniquePaths.count == projectCount else {
            throw BenchmarkError.duplicateHitPaths(
                unique: uniquePaths.count,
                expected: projectCount
            )
        }
        for hit in hits where !isContained(hit.url, in: root) || hit.url.standardizedFileURL == root.standardizedFileURL {
            throw BenchmarkError.hitOutsideRoot(hit.url.path)
        }
    }

    private static func validateIncrementalHits(_ hits: [CacheHit], projectRoot: URL) throws {
        guard hits.count == 1 else {
            throw BenchmarkError.unexpectedHitCount(actual: hits.count, expected: 1)
        }
        guard let hit = hits.first else {
            throw BenchmarkError.unexpectedHitCount(actual: 0, expected: 1)
        }
        guard hit.fileCount == filesPerProject else {
            throw BenchmarkError.unexpectedFileCount(
                actual: hit.fileCount,
                expected: filesPerProject
            )
        }
        let expectedBytes = Int64(filesPerProject)
        guard hit.bytes == expectedBytes else {
            throw BenchmarkError.unexpectedByteCount(
                actual: hit.bytes,
                expected: expectedBytes
            )
        }
        guard isContained(hit.url, in: projectRoot) else {
            throw BenchmarkError.hitOutsideRoot(hit.url.path)
        }
    }
}
