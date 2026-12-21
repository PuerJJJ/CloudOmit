import XCTest
@testable import CloudOmitCore

final class RulesTests: XCTestCase {
    private let expectedDefaultIDs: Set<String> = [
        "node.node-modules",
        "node.npm-cache",
        "python.pycache",
        "python.pytest-cache",
        "python.mypy-cache",
        "python.ruff-cache",
        "python.pip-cache",
        "swift.module-cache",
        "cpp.clangd-cache",
        "cpp.ccache",
        "go.build-cache"
    ]

    func testCatalogDefaultsAreConservativeAndRequireEvidence() {
        let allRules = CacheRules.all
        XCTAssertFalse(allRules.isEmpty)
        XCTAssertEqual(Set(allRules.map(\.id)).count, allRules.count)
        XCTAssertEqual(CacheRules.defaults, expectedDefaultIDs)
        XCTAssertEqual(
            CacheRules.defaults,
            Set(allRules.filter { $0.enabledByDefault }.map(\.id))
        )
        XCTAssertTrue(allRules.allSatisfy { rule in
            !rule.id.isEmpty
                && !rule.family.isEmpty
                && !rule.pattern.isEmpty
                && rule.family.unicodeScalars.allSatisfy { scalar in scalar.value < 128 }
        })
        XCTAssertTrue(allRules.allSatisfy { rule in
            rule.enabledByDefault || rule.requiresConfirmation
        })
        XCTAssertTrue(allRules.filter { $0.enabledByDefault }.allSatisfy { rule in
            !rule.requiresConfirmation
        })

        let confirmationOnlyIDs: Set<String> = [
            "node.npm-cache-folder",
            "node.npm-directory",
            "node.pnpm-store",
            "node.yarn-cache",
            "python.hypothesis-cache",
            "python.tox",
            "python.nox",
            "python.virtualenv",
            "python.venv",
            "python.eggs",
            "python.ipynb-checkpoints",
            "swift.build",
            "swift.derived-data",
            "jvm.gradle",
            "jvm.kotlin",
            "build.target",
            "dotnet.obj",
            "cpp.cmake-files",
            "ruby.vendor-bundle",
            "php.vendor",
            "php.laravel-bootstrap-cache",
            "php.laravel-framework-cache",
            "php.laravel-framework-views",
            "flutter.dart-tool",
            "unity.library",
            "unity.temp",
            "frontend.next",
            "frontend.nuxt",
            "frontend.svelte-kit",
            "frontend.astro",
            "frontend.vite",
            "ai.huggingface-cache",
            "ai.torch-cache",
            "ai.torch-extensions",
            "ai.huggingface",
            "ai.checkpoints",
            "ai.models",
            "general.cache",
            "general.cachedir-tag",
            "general.build"
        ]
        for ruleID in confirmationOnlyIDs {
            guard let rule = allRules.first(where: { $0.id == ruleID }) else {
                XCTFail("Missing rule \(ruleID)")
                continue
            }
            XCTAssertFalse(rule.enabledByDefault, ruleID)
            XCTAssertTrue(rule.requiresConfirmation, ruleID)
            XCTAssertFalse(CacheRules.defaults.contains(ruleID), ruleID)
        }

        let patterns = Set(allRules.map(\.pattern))
        XCTAssertTrue(patterns.contains(".npm/_cacache"))
        XCTAssertTrue(patterns.contains("npm-cache"))
        XCTAssertTrue(patterns.contains("ModuleCache.noindex"))
        XCTAssertTrue(patterns.contains("CACHEDIR.TAG"))
        XCTAssertFalse(patterns.contains("*.pyc"))
        XCTAssertFalse(patterns.contains(".eslintcache"))
        XCTAssertFalse(patterns.contains("*.tsbuildinfo"))

        for definition in CacheRuleCatalog.definitions {
            if definition.rule.enabledByDefault {
                guard let evidence = definition.evidence else {
                    XCTFail("Default rule lacks evidence: \(definition.rule.id)")
                    continue
                }
                let hasEvidence = !evidence.selfMarkers.isEmpty
                    || !evidence.ancestorMarkers.isEmpty
                    || !evidence.siblingExtensions.isEmpty
                XCTAssertTrue(hasEvidence, definition.rule.id)
                XCTAssertFalse(evidence.selfMarkers.contains("README.md"), definition.rule.id)
                XCTAssertFalse(evidence.ancestorMarkers.contains("README.md"), definition.rule.id)
            }
            switch definition.targetKind {
            case .directory:
                break
            }
        }
    }

    func testPresetsAreNestedAndKeepAmbiguousRulesNonDefault() {
        let allIDs = Set(CacheRules.all.map(\.id))
        let recommended = CacheRules.preset(.recommended)
        let enhanced = CacheRules.preset(.enhanced)
        let strongest = CacheRules.preset(.strongest)

        XCTAssertEqual(recommended, CacheRules.defaults)
        XCTAssertTrue(recommended.isSubset(of: enhanced))
        XCTAssertTrue(enhanced.isSubset(of: strongest))
        XCTAssertEqual(strongest, allIDs)
        XCTAssertEqual(CacheRulePreset.allCases.count, 3)

        XCTAssertTrue(enhanced.contains("swift.derived-data"))
        XCTAssertTrue(enhanced.contains("python.venv"))
        XCTAssertTrue(enhanced.contains("frontend.next"))
        XCTAssertFalse(enhanced.contains("python.env-virtualenv"))
        XCTAssertFalse(enhanced.contains("unity.user-settings"))
        XCTAssertFalse(enhanced.contains("general.build"))
        XCTAssertTrue(strongest.contains("general.build"))
    }

    func testNodeModulesRequiresProjectProofAndPrunesNestedHits() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let outerModules = try createDirectory("node_modules", under: root)
        _ = try createDirectory("node_modules/pkg/node_modules", under: root)
        _ = try createFile("node_modules/.package-lock.json", bytes: 1, under: root)
        _ = try createFile("node_modules/pkg/index.js", bytes: 4, under: root)
        _ = try createFile("node_modules/pkg/node_modules/nested.js", bytes: 6, under: root)

        let withoutProjectProof = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: []
        )
        XCTAssertTrue(withoutProjectProof.isEmpty)

        let customOnly = try CacheScanner.scan(
            root: root,
            enabled: [],
            custom: ["node_modules"]
        )
        XCTAssertEqual(customOnly.count, 1)
        XCTAssertEqual(customOnly.first?.rule.family, "Custom")

        _ = try createFile("package.json", bytes: 2, under: root)
        let hits = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: []
        )
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(hits.first?.url.standardizedFileURL.path, outerModules.standardizedFileURL.path)
        XCTAssertEqual(hits.first?.rule.id, "node.node-modules")
        XCTAssertEqual(hits.first?.fileCount, 3)
        XCTAssertEqual(hits.first?.bytes, 11)
    }

    func testCustomRulesMatchDirectoriesOnlyAndNeverOverrideProtection() throws {
        let root = try makeTemporaryDirectory()
        let outside = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }

        _ = try createFile("keep/cache-alpha/data.bin", bytes: 3, under: root)
        _ = try createFile("logs/temp-job.tmp/blob.bin", bytes: 2, under: root)
        _ = try createFile("safe-cache/item.bin", bytes: 1, under: root)
        _ = try createFile("single.tmp", bytes: 4, under: root)
        _ = try createFile("cache.tmp", bytes: 5, under: root)
        _ = try createFile(".git/custom-cache/blob", bytes: 1, under: root)
        _ = try createFile(".svn/custom-cache/blob", bytes: 1, under: root)
        _ = try createFile("secrets/custom-cache/blob", bytes: 1, under: root)
        _ = try createFile("Demo.app/custom-cache/blob", bytes: 1, under: root)
        _ = try createFile("production.env/inside.txt", bytes: 1, under: root)
        _ = try createFile("keys.pem/inside.txt", bytes: 1, under: root)
        _ = try createFile("Linked.bundle/custom-cache/blob", bytes: 1, under: root)
        _ = try createFile("outside-target/blob.bin", bytes: 7, under: outside)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("linked-cache"),
            withDestinationURL: outside.appendingPathComponent("outside-target")
        )

        let customPatterns = [
            "cache-*",
            "*.tmp",
            "custom-cache",
            "*.app",
            "*.env",
            "*.pem",
            "*.bundle",
            "linked-cache",
            "safe-cache"
        ]
        let hits = try CacheScanner.scan(
            root: root,
            enabled: [],
            custom: customPatterns
        )
        let hitPaths = Set(hits.map { relativePath(of: $0.url, under: root) })
        XCTAssertEqual(hitPaths, Set(["keep/cache-alpha", "logs/temp-job.tmp", "safe-cache"]))
        XCTAssertEqual(hits.count, 3)
        for hit in hits {
            XCTAssertEqual(hit.rule.family, "Custom")
            XCTAssertFalse(hit.rule.enabledByDefault)
            XCTAssertTrue(hit.rule.requiresConfirmation)
            XCTAssertTrue(try isDirectory(hit.url), hit.url.path)
        }

        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: [],
                custom: customPatterns,
                under: root.appendingPathComponent("production.env")
            ).isEmpty
        )
        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: [],
                custom: customPatterns,
                under: root.appendingPathComponent(".git/custom-cache")
            ).isEmpty
        )
        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: [],
                custom: customPatterns,
                under: root.appendingPathComponent("linked-cache")
            ).isEmpty
        )
        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: [],
                custom: customPatterns,
                under: root.appendingPathComponent("single.tmp")
            ).isEmpty
        )

        let parentHit = try CacheScanner.scan(
            root: root,
            enabled: [],
            custom: customPatterns,
            under: root.appendingPathComponent("keep/cache-alpha/data.bin")
        )
        XCTAssertEqual(parentHit.map { relativePath(of: $0.url, under: root) }, ["keep/cache-alpha"])
    }

    func testMeasureCountsOnlySafeRegularFiles() throws {
        let root = try makeTemporaryDirectory()
        let outside = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }

        _ = try createFile("one.bin", bytes: 3, under: root)
        _ = try createFile("nested/two.bin", bytes: 5, under: root)
        _ = try createFile("nested/deep/three.bin", bytes: 2, under: root)
        _ = try createFile(".env", bytes: 7, under: root)
        _ = try createFile(".git/config", bytes: 11, under: root)
        _ = try createFile(".svn/entries", bytes: 13, under: root)
        _ = try createFile("Demo.app/blob", bytes: 15, under: root)
        _ = try createFile("Demo.bundle/blob", bytes: 17, under: root)
        _ = try createFile(".hidden.icloud", bytes: 19, under: root)
        _ = try createFile("stub.placeholder", bytes: 21, under: root)
        _ = try createFile("production.env/blob", bytes: 23, under: root)
        _ = try createFile("keys.pem/blob", bytes: 25, under: root)
        _ = try createFile("secrets/token.txt", bytes: 27, under: root)

        let outsideFile = try createFile("outside.bin", bytes: 101, under: outside)
        let outsideDirectory = try createDirectory("outside-directory", under: outside)
        _ = try createFile("outside-directory/blob.bin", bytes: 103, under: outside)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("linked-file.bin"),
            withDestinationURL: outsideFile
        )
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("linked-directory"),
            withDestinationURL: outsideDirectory
        )

        let totals = try CacheScanner.measure(root)
        XCTAssertEqual(totals.files, 3)
        XCTAssertEqual(totals.bytes, 10)
        XCTAssertEqual(try CacheScanner.measure(root.appendingPathComponent(".env")).files, 0)
        XCTAssertEqual(try CacheScanner.measure(root.appendingPathComponent("Demo.app")).bytes, 0)
        XCTAssertEqual(try CacheScanner.measure(root.appendingPathComponent(".hidden.icloud")).files, 0)
        XCTAssertEqual(try CacheScanner.measure(root.appendingPathComponent("linked-file.bin")).files, 0)
        XCTAssertEqual(try CacheScanner.measure(root.appendingPathComponent("linked-directory")).files, 0)
        XCTAssertThrowsError(
            try CacheScanner.measure(root.appendingPathComponent("missing-path"))
        )

        let linkedRoot = outside.appendingPathComponent("linked-root")
        try FileManager.default.createSymbolicLink(at: linkedRoot, withDestinationURL: root)
        XCTAssertTrue(
            try CacheScanner.scan(
                root: linkedRoot,
                enabled: ["node.node-modules"],
                custom: ["*"]
            ).isEmpty
        )
        XCTAssertEqual(try CacheScanner.measure(linkedRoot).files, 0)
    }

    func testScanIgnoresSymlinksPlaceholdersBundlesSecretsAndVCS() throws {
        let root = try makeTemporaryDirectory()
        let outside = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }

        _ = try createFile("package.json", bytes: 2, under: root)
        _ = try createFile("node_modules/real.js", bytes: 4, under: root)
        _ = try createFile("node_modules/.env", bytes: 3, under: root)
        _ = try createFile("node_modules/credentials.json", bytes: 3, under: root)
        _ = try createFile("node_modules/.hidden.icloud", bytes: 2, under: root)
        _ = try createFile("node_modules/stub.placeholder/inside.js", bytes: 2, under: root)
        _ = try createFile("node_modules/Fake.bundle/inside.js", bytes: 5, under: root)
        _ = try createFile("node_modules/Fake.xcodeproj/inside.js", bytes: 5, under: root)
        _ = try createFile("node_modules/.git/objects/blob", bytes: 6, under: root)
        _ = try createFile("node_modules/.svn/entries", bytes: 7, under: root)
        _ = try createFile("node_modules/secrets/token.txt", bytes: 8, under: root)
        _ = try createFile("node_modules/.ssh/id_rsa", bytes: 9, under: root)

        let outsideFile = try createFile("outside.js", bytes: 51, under: outside)
        let outsideDirectory = try createDirectory("outside-dir", under: outside)
        _ = try createFile("outside-dir/blob.js", bytes: 53, under: outside)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("node_modules/link.js"),
            withDestinationURL: outsideFile
        )
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("node_modules/linked-dir"),
            withDestinationURL: outsideDirectory
        )

        let hits = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: ["Fake*"]
        )
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(hits.first?.fileCount, 1)
        XCTAssertEqual(hits.first?.bytes, 4)

        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: ["node.node-modules"],
                custom: ["Fake*"],
                under: root.appendingPathComponent("node_modules/Fake.bundle")
            ).isEmpty
        )
        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: ["node.node-modules"],
                custom: ["Fake*"],
                under: root.appendingPathComponent("node_modules/.git")
            ).isEmpty
        )
    }

    func testIncrementalUnderRescansChangedSubtreeOrNearestMatchedParent() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try createFile("package.json", bytes: 2, under: root)
        _ = try createFile("node_modules/pkg/data.bin", bytes: 5, under: root)
        _ = try createFile("apps/api/node_modules/pkg/data.bin", bytes: 3, under: root)
        _ = try createFile("apps/web/package.json", bytes: 2, under: root)
        _ = try createFile("apps/web/node_modules/pkg/data.bin", bytes: 7, under: root)

        let baseline = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: []
        )
        let baselinePaths = Set(baseline.map { relativePath(of: $0.url, under: root) })
        XCTAssertEqual(
            baselinePaths,
            Set(["node_modules", "apps/api/node_modules", "apps/web/node_modules"])
        )

        _ = try createFile("node_modules/pkg/data.bin", bytes: 11, under: root)
        let changedFile = root.appendingPathComponent("node_modules/pkg/data.bin")
        let parentRescan = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: [],
            under: changedFile
        )
        XCTAssertEqual(parentRescan.count, 1)
        XCTAssertEqual(parentRescan.first?.url.standardizedFileURL.path, root.appendingPathComponent("node_modules").standardizedFileURL.path)
        XCTAssertEqual(parentRescan.first?.fileCount, 1)
        XCTAssertEqual(parentRescan.first?.bytes, 11)

        let inclusiveRescan = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: [],
            under: root.appendingPathComponent("node_modules")
        )
        XCTAssertEqual(inclusiveRescan.map { relativePath(of: $0.url, under: root) }, ["node_modules"])

        let subtreeRescan = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: [],
            under: root.appendingPathComponent("apps")
        )
        XCTAssertEqual(
            Set(subtreeRescan.map { relativePath(of: $0.url, under: root) }),
            Set(["apps/api/node_modules", "apps/web/node_modules"])
        )

        let webSubtreeRescan = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: [],
            under: root.appendingPathComponent("apps/web")
        )
        XCTAssertEqual(
            webSubtreeRescan.map { relativePath(of: $0.url, under: root) },
            ["apps/web/node_modules"]
        )

        let missingInsideParent = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: [],
            under: root.appendingPathComponent("node_modules/pkg/missing.bin")
        )
        XCTAssertEqual(
            missingInsideParent.map { relativePath(of: $0.url, under: root) },
            ["node_modules"]
        )

        try FileManager.default.removeItem(at: root.appendingPathComponent("apps/api/node_modules"))
        let removedSubtree = try CacheScanner.scan(
            root: root,
            enabled: ["node.node-modules"],
            custom: [],
            under: root.appendingPathComponent("apps/api/node_modules")
        )
        XCTAssertTrue(removedSubtree.isEmpty)

        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: ["node.node-modules"],
                custom: [],
                under: root.deletingLastPathComponent()
            ).isEmpty
        )
    }

    func testDefaultAndAllEnabledEcosystemPresets() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try createFile("python/pyproject.toml", bytes: 1, under: root)
        _ = try createFile("python/main.py", bytes: 1, under: root)
        _ = try createFile("python/__pycache__/main.pyc", bytes: 2, under: root)
        _ = try createFile("python/.pytest_cache/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("python/.pytest_cache/v/cache/nodeids", bytes: 2, under: root)
        _ = try createFile("python/.mypy_cache/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("python/.ruff_cache/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("python/.cache/pip/http/item", bytes: 2, under: root)
        _ = try createFile("python/.venv/pyvenv.cfg", bytes: 2, under: root)
        _ = try createFile("python/.tox/env/item", bytes: 2, under: root)
        _ = try createFile("python/.ipynb_checkpoints/notebook-checkpoint.ipynb", bytes: 2, under: root)

        _ = try createFile("node/package.json", bytes: 1, under: root)
        _ = try createFile("node/node_modules/pkg/index.js", bytes: 2, under: root)
        _ = try createFile("node/.npm/_cacache/index-v5/item", bytes: 2, under: root)
        _ = try createFile("node/npm-cache/item", bytes: 2, under: root)
        _ = try createFile("node/.pnpm-store/item", bytes: 2, under: root)
        _ = try createFile("node/.yarn/cache/item.zip", bytes: 2, under: root)

        _ = try createFile("swift/Package.swift", bytes: 1, under: root)
        _ = try createFile("swift/.build/debug/app.o", bytes: 2, under: root)
        _ = try createFile("swift/ModuleCache.noindex/Swift/item", bytes: 2, under: root)
        _ = try createFile("swift/DerivedData/ModuleCache.noindex/Swift/item", bytes: 2, under: root)

        _ = try createFile("cpp/CMakeLists.txt", bytes: 1, under: root)
        _ = try createFile("cpp/.cache/clangd/index/item", bytes: 2, under: root)
        _ = try createFile("cpp/.cache/ccache/item.bin", bytes: 2, under: root)
        _ = try createFile("cpp/CMakeFiles/item", bytes: 2, under: root)

        _ = try createFile("go/go.mod", bytes: 1, under: root)
        _ = try createFile("go/.cache/go-build/trim.txt", bytes: 2, under: root)
        _ = try createFile("go/vendor/modules.txt", bytes: 2, under: root)

        _ = try createFile("ai/requirements.txt", bytes: 1, under: root)
        _ = try createFile("ai/.cache/huggingface/hub/blob", bytes: 2, under: root)
        _ = try createFile("ai/huggingface/hub/blob", bytes: 2, under: root)
        _ = try createFile("ai/wandb/latest-run/item", bytes: 2, under: root)

        _ = try createFile("frontend/package.json", bytes: 1, under: root)
        _ = try createFile("frontend/.next/cache/data", bytes: 2, under: root)
        _ = try createFile("frontend/.nuxt/item", bytes: 2, under: root)
        _ = try createFile("frontend/.vite/deps/item", bytes: 2, under: root)

        _ = try createFile("php/composer.json", bytes: 1, under: root)
        _ = try createFile("php/vendor/autoload.php", bytes: 2, under: root)
        _ = try createFile("php/.phpunit.cache/item", bytes: 2, under: root)
        _ = try createFile("php/artisan", bytes: 1, under: root)
        _ = try createFile("php/bootstrap/cache/item", bytes: 2, under: root)

        _ = try createFile("unity/ProjectSettings/ProjectVersion.txt", bytes: 1, under: root)
        _ = try createFile("unity/Library/item", bytes: 2, under: root)
        _ = try createFile("unity/Temp/item", bytes: 2, under: root)

        _ = try createFile("dotnet/App.csproj", bytes: 1, under: root)
        _ = try createFile("dotnet/obj/item", bytes: 2, under: root)
        _ = try createFile("dotnet/bin/Debug/app.dll", bytes: 2, under: root)

        _ = try createFile("jvm/build.gradle", bytes: 1, under: root)
        _ = try createFile("jvm/.gradle/fileHashes/item", bytes: 2, under: root)
        _ = try createFile("jvm/.kotlin/sessions/item", bytes: 2, under: root)

        _ = try createFile("rust/Cargo.toml", bytes: 1, under: root)
        _ = try createFile("rust/target/debug/item", bytes: 2, under: root)

        _ = try createFile("flutter/pubspec.yaml", bytes: 1, under: root)
        _ = try createFile("flutter/.dart_tool/package_config.json", bytes: 2, under: root)

        _ = try createFile("ruby/Gemfile", bytes: 1, under: root)
        _ = try createFile("ruby/vendor/bundle/specifications/item", bytes: 2, under: root)

        _ = try createFile("general/package.json", bytes: 1, under: root)
        _ = try createFile("general/build/item", bytes: 2, under: root)

        let defaultHits = try CacheScanner.scan(
            root: root,
            enabled: CacheRules.defaults,
            custom: []
        )
        let defaultPaths = Set(defaultHits.map { relativePath(of: $0.url, under: root) })
        XCTAssertEqual(
            defaultPaths,
            Set([
                "python/__pycache__",
                "python/.pytest_cache",
                "python/.mypy_cache",
                "python/.ruff_cache",
                "python/.cache/pip",
                "node/node_modules",
                "node/.npm/_cacache",
                "swift/ModuleCache.noindex",
                "swift/DerivedData/ModuleCache.noindex",
                "cpp/.cache/clangd",
                "cpp/.cache/ccache",
                "go/.cache/go-build"
            ])
        )
        XCTAssertTrue(defaultHits.allSatisfy { !$0.rule.requiresConfirmation })

        let allEnabledHits = try CacheScanner.scan(
            root: root,
            enabled: Set(CacheRules.all.map(\.id)),
            custom: []
        )
        let allPaths = Set(allEnabledHits.map { relativePath(of: $0.url, under: root) })
        let expectedEnabledPaths: Set<String> = [
            "python/.venv",
            "python/.tox",
            "python/.ipynb_checkpoints",
            "node/node_modules",
            "node/.npm",
            "node/npm-cache",
            "node/.pnpm-store",
            "node/.yarn/cache",
            "swift/.build",
            "swift/DerivedData",
            "cpp/CMakeFiles",
            "go/vendor",
            "ai/huggingface",
            "ai/wandb",
            "frontend/.next",
            "frontend/.nuxt",
            "frontend/.vite",
            "php/vendor",
            "php/bootstrap/cache",
            "unity/Library",
            "unity/Temp",
            "dotnet/obj",
            "dotnet/bin",
            "jvm/.gradle",
            "jvm/.kotlin",
            "rust/target",
            "flutter/.dart_tool",
            "ruby/vendor/bundle",
            "general/build"
        ]
        XCTAssertTrue(expectedEnabledPaths.isSubset(of: allPaths))
        let ambiguousHits = allEnabledHits.filter { $0.rule.requiresConfirmation }
        XCTAssertTrue(ambiguousHits.contains { $0.url.lastPathComponent == ".venv" })
        XCTAssertTrue(ambiguousHits.contains { $0.url.lastPathComponent == "Library" })
        XCTAssertTrue(ambiguousHits.contains { $0.url.lastPathComponent == ".next" })
        XCTAssertTrue(ambiguousHits.contains { $0.url.lastPathComponent == "huggingface" })
    }

    func testCachedirTagIsManualOnlyAndMatchesSafeContainingDirectories() throws {
        let root = try makeTemporaryDirectory()
        let outside = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }

        _ = try createFile("project-a/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("project-a/data.bin", bytes: 3, under: root)
        _ = try createFile("nested/project-b/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("nested/project-b/data.bin", bytes: 4, under: root)
        _ = try createFile("project-g/README.md", bytes: 2, under: root)
        _ = try createFile("orphan/.pytest_cache/README.md", bytes: 2, under: root)
        _ = try createDirectory("project-h/CACHEDIR.TAG", under: root)
        _ = try createDirectory("project-h/data", under: root)
        _ = try createFile(".git/project-d/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("Demo.app/project-e/CACHEDIR.TAG", bytes: 1, under: root)
        _ = try createFile("secrets/project-f/CACHEDIR.TAG", bytes: 1, under: root)
        let outsideTag = try createFile("outside.tag", bytes: 1, under: outside)
        _ = try createFile("project-c/data.bin", bytes: 2, under: root)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("project-c/CACHEDIR.TAG"),
            withDestinationURL: outsideTag
        )

        let defaultHits = try CacheScanner.scan(
            root: root,
            enabled: CacheRules.defaults,
            custom: []
        )
        XCTAssertTrue(defaultHits.isEmpty)

        let manualHits = try CacheScanner.scan(
            root: root,
            enabled: ["general.cachedir-tag"],
            custom: []
        )
        let hitPaths = Set(manualHits.map { relativePath(of: $0.url, under: root) })
        XCTAssertEqual(hitPaths, Set(["project-a", "nested/project-b"]))
        XCTAssertEqual(manualHits.first { $0.url.lastPathComponent == "project-a" }?.fileCount, 2)
        XCTAssertEqual(manualHits.first { $0.url.lastPathComponent == "project-a" }?.bytes, 4)
        XCTAssertEqual(manualHits.first { $0.url.lastPathComponent == "project-b" }?.fileCount, 2)
        XCTAssertEqual(manualHits.first { $0.url.lastPathComponent == "project-b" }?.bytes, 5)

        let changedFileRescan = try CacheScanner.scan(
            root: root,
            enabled: ["general.cachedir-tag"],
            custom: [],
            under: root.appendingPathComponent("project-a/data.bin")
        )
        XCTAssertEqual(
            changedFileRescan.map { relativePath(of: $0.url, under: root) },
            ["project-a"]
        )

        let nestedSubtreeRescan = try CacheScanner.scan(
            root: root,
            enabled: ["general.cachedir-tag"],
            custom: [],
            under: root.appendingPathComponent("nested")
        )
        XCTAssertEqual(
            nestedSubtreeRescan.map { relativePath(of: $0.url, under: root) },
            ["nested/project-b"]
        )

        let protectedTagRescan = try CacheScanner.scan(
            root: root,
            enabled: ["general.cachedir-tag"],
            custom: [],
            under: root.appendingPathComponent(".git/project-d/CACHEDIR.TAG")
        )
        XCTAssertTrue(protectedTagRescan.isEmpty)
    }

    func testSingleFolderReviewDoesNotAcceptAParentOrAnUnmatchedFolder() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try createDirectory("app/node_modules", under: root)
        _ = try createFile("app/package.json", bytes: 2, under: root)
        let hit = try CacheScanner.candidate(folder, project: root, enabled: CacheRules.defaults, custom: [])
        XCTAssertEqual(hit?.rule.id, "node.node-modules")
        XCTAssertNil(try CacheScanner.candidate(folder.deletingLastPathComponent(), project: root, enabled: CacheRules.defaults, custom: []))
        XCTAssertNil(try CacheScanner.candidate(root, project: root, enabled: [], custom: ["*"]))
        XCTAssertNil(try CacheScanner.candidate(folder, project: root, enabled: [], custom: []))
    }

    func testInvalidCustomPatternsAndFileCandidatesAreIgnored() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try createFile("folder.tmp/data.bin", bytes: 2, under: root)
        _ = try createFile("cache.tmp", bytes: 4, under: root)
        _ = try createFile("single.tmp", bytes: 5, under: root)

        let hits = try CacheScanner.scan(
            root: root,
            enabled: [],
            custom: ["*.tmp", "cache.tmp", "../outside", "/absolute", "", ".", "a//b"]
        )
        XCTAssertEqual(hits.map { relativePath(of: $0.url, under: root) }, ["folder.tmp"])
        XCTAssertEqual(hits.first?.fileCount, 1)
        XCTAssertEqual(hits.first?.bytes, 2)
        XCTAssertTrue(
            try CacheScanner.scan(
                root: root,
                enabled: [],
                custom: ["*.tmp", "cache.tmp"],
                under: root.appendingPathComponent("cache.tmp")
            ).isEmpty
        )
    }

    func testProtectedFilesDoNotPruneSiblingDirectoriesInWorkspace() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<12 {
            let project = "工作区/项目-\(index)"
            for name in [".env", ".test.icloud", ".placeholder", "data.pem"] {
                try createFile("\(project)/\(name)", bytes: 2, under: root)
            }
            let package = "\(project)/.venv/lib/pkg"
            try createFile("\(package)/a.py", bytes: 1, under: root)
            try createFile("\(package)/__pycache__/.env", bytes: 8, under: root)
            try createFile("\(package)/__pycache__/nested/a.pyc", bytes: 5, under: root)
        }
        let hits = try CacheScanner.scan(root: root, enabled: CacheRules.defaults, custom: [])
        XCTAssertEqual(hits.count, 12)
        XCTAssertTrue(hits.allSatisfy { $0.fileCount == 1 && $0.bytes == 5 })
        let discovered = try CacheScanner.scanExistingExclusions(root: root, enabled: CacheRules.defaults) { _ in true }
        XCTAssertEqual(discovered.hits, hits)
    }

    func testScanAndMeasureObserveTaskCancellation() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try createFile("package.json", bytes: 2, under: root)
        _ = try createFile("node_modules/pkg/index.js", bytes: 4, under: root)

        let scanTask = Task { () throws -> [CacheHit] in
            withUnsafeCurrentTask { currentTask in
                currentTask?.cancel()
            }
            return try CacheScanner.scan(
                root: root,
                enabled: ["node.node-modules"],
                custom: []
            )
        }
        let scanResult = await scanTask.result
        switch scanResult {
        case .success:
            XCTFail("Cancelled scan should throw")
        case .failure(let error):
            XCTAssertTrue(error is CancellationError)
        }

        let measureTask = Task { () throws -> (files: Int, bytes: Int64) in
            withUnsafeCurrentTask { currentTask in
                currentTask?.cancel()
            }
            return try CacheScanner.measure(root)
        }
        let measureResult = await measureTask.result
        switch measureResult {
        case .success:
            XCTFail("Cancelled measure should throw")
        case .failure(let error):
            XCTAssertTrue(error is CancellationError)
        }
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CloudOmitRulesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        return directoryURL
    }

    @discardableResult
    private func createDirectory(_ relativePath: String, under root: URL) throws -> URL {
        let directoryURL = root.appendingPathComponent(relativePath, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        return directoryURL
    }

    @discardableResult
    private func createFile(
        _ relativePath: String,
        bytes: Int,
        under root: URL
    ) throws -> URL {
        let fileURL = root.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 0x41, count: bytes).write(to: fileURL)
        return fileURL
    }

    private func relativePath(of url: URL, under root: URL) -> String {
        let rootComponents = root.standardizedFileURL.pathComponents
        let itemComponents = url.standardizedFileURL.pathComponents
        return itemComponents.dropFirst(rootComponents.count).joined(separator: "/")
    }

    private func isDirectory(_ url: URL) throws -> Bool {
        try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
    }
}
