import Darwin
import XCTest
@testable import CloudOmitCore

final class SafetyTests: XCTestCase {
    private var sandbox: URL!
    private var home: URL!
    private var mobileDocuments: URL!
    private var cloudDocs: URL!
    private var documents: URL!
    private var desktop: URL!
    private var backend: SyntheticBackend!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let caches = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Caches", isDirectory: true)
        sandbox = caches.appendingPathComponent("CloudOmitSafetyTests-\(UUID().uuidString)", isDirectory: true)
        home = sandbox.appendingPathComponent("home", isDirectory: true)
        mobileDocuments = home.appendingPathComponent("Library", isDirectory: true).appendingPathComponent("Mobile Documents", isDirectory: true)
        cloudDocs = mobileDocuments.appendingPathComponent("com~apple~CloudDocs", isDirectory: true)
        documents = home.appendingPathComponent("Documents", isDirectory: true)
        desktop = home.appendingPathComponent("Desktop", isDirectory: true)
        try FileManager.default.createDirectory(at: cloudDocs, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        let bases = ICloudSafetyBases(
            mobileDocuments: mobileDocuments,
            cloudDocs: cloudDocs,
            documents: documents,
            desktop: desktop
        )
        backend = SyntheticBackend(bases: bases)
        CloudSafetyTestHooks.backend = backend
        CloudSafetyTestHooks.backupCopy = nil
        CloudSafetyTestHooks.readbackAttempts = 4
        CloudSafetyTestHooks.readbackInterval = 0.001
    }

    override func tearDownWithError() throws {
        CloudSafetyTestHooks.reset()
        if let sandbox {
            try? FileManager.default.removeItem(at: sandbox)
        }
        try super.tearDownWithError()
    }

    private func makeDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    private func writeText(_ text: String, to url: URL) throws {
        try makeDirectory(url.deletingLastPathComponent())
        try Data(text.utf8).write(to: url)
    }

    private func makeProject(named name: String = "Project") throws -> (root: URL, target: URL) {
        let root = cloudDocs.appendingPathComponent(name, isDirectory: true)
        let target = root.appendingPathComponent("node_modules", isDirectory: true)
        try makeDirectory(target)
        try writeText("module.exports = 1\n", to: target.appendingPathComponent("index.js"))
        return (root, target)
    }

    private func excludedState() -> CloudItemState {
        CloudItemState(
            isUbiquitous: false,
            isExcludedFromSync: true,
            isShared: false,
            hasUnresolvedConflicts: false,
            downloadingStatus: nil,
            isUploading: nil,
            isUploaded: nil,
            isDownloading: nil
        )
    }

    private func markExcluded(_ target: URL) {
        let state = excludedState()
        for path in backend.allPaths(under: target) {
            backend.states[path] = state
        }
    }

    private func stateFor(_ url: URL) -> CloudItemState {
        backend.states[url.path] ?? backend.defaultState
    }

    private func setState(_ state: CloudItemState, for url: URL) {
        backend.states[url.path] = state
    }

    private func mutateState(_ url: URL, _ change: (inout CloudItemState) -> Void) {
        var state = stateFor(url)
        change(&state)
        setState(state, for: url)
    }

    private func assertCase<T>(
        _ expression: @autoclosure () throws -> T,
        file: StaticString = #filePath,
        line: UInt = #line,
        matches: (CloudSafetyError) -> Bool
    ) {
        XCTAssertThrowsError(try expression(), file: file, line: line) { error in
            guard let cloudError = error as? CloudSafetyError else {
                XCTFail("Unexpected error type: \(error)", file: file, line: line)
                return
            }
            XCTAssertTrue(matches(cloudError), "Unexpected error: \(cloudError)", file: file, line: line)
        }
    }

    func testProtectedNamesInsideRecognizedCacheBlockAllWrites() throws {
        let project = try makeProject()
        try writeText("{}", to: project.root.appendingPathComponent("package.json"))
        let identity = try CloudSafety.identity(project.target)
        let names = ["auth.json", ".yarnrc.yml", "google-services.json", "service-account-production.json",
                     "secret.txt", "production.env", "file.icloud", "data.placeholder", "build.xcresult", "install.pkg", "work.sketch"]
        for name in names {
            let item = project.target.appendingPathComponent(name)
            if name == "build.xcresult" { try makeDirectory(item) }
            else { try writeText("fixture", to: item) }
            let hit = try CacheScanner.candidate(project.target, project: project.root, enabled: CacheRules.defaults, custom: [])
            XCTAssertEqual(hit?.rule.id, "node.node-modules")
            for automatic in [false, true] {
                assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: identity,
                                                  excluding: true, automatic: automatic, backup: .off)) { error in
                    switch error {
                    case .sensitiveContent, .packageNotAllowed: return true
                    default: return false
                    }
                }
            }
            try FileManager.default.removeItem(at: item)
        }
        XCTAssertTrue(backend.writes.isEmpty)
    }

    func testIdentityUsesVolumeInodeAndBirth() throws {
        let first = sandbox.appendingPathComponent("first", isDirectory: true)
        let second = sandbox.appendingPathComponent("second", isDirectory: true)
        try makeDirectory(first)
        try makeDirectory(second)
        let firstIdentity = try CloudSafety.identity(first)
        XCTAssertEqual(firstIdentity, try CloudSafety.identity(first))
        XCTAssertTrue(firstIdentity.contains("dev-"))
        XCTAssertTrue(firstIdentity.contains("ino-"))
        XCTAssertTrue(firstIdentity.contains("birth-"))
        XCTAssertNotEqual(firstIdentity, try CloudSafety.identity(second))
        try FileManager.default.removeItem(at: first)
        try makeDirectory(first)
        XCTAssertNotEqual(firstIdentity, try CloudSafety.identity(first))
        let missing = sandbox.appendingPathComponent("missing")
        assertCase(try CloudSafety.identity(missing)) { error in
            if case .itemNotFound = error {
                return true
            }
            return false
        }
        let file = sandbox.appendingPathComponent("file.txt")
        try writeText("data", to: file)
        let link = sandbox.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: file.path)
        XCTAssertNotEqual(try CloudSafety.identity(file), try CloudSafety.identity(link))
    }

    func testValidateRootAcceptsICloudUserSubfolders() throws {
        let cloudProject = cloudDocs.appendingPathComponent("Project", isDirectory: true)
        let documentsFolder = documents.appendingPathComponent("Codex", isDirectory: true)
        let desktopFolder = desktop.appendingPathComponent("Work", isDirectory: true)
        try makeDirectory(cloudProject)
        try makeDirectory(documentsFolder)
        try makeDirectory(desktopFolder)
        XCTAssertNoThrow(try CloudSafety.validateRoot(cloudProject))
        XCTAssertNoThrow(try CloudSafety.validateRoot(documentsFolder))
        XCTAssertNoThrow(try CloudSafety.validateRoot(desktopFolder))
        let nested = cloudProject.appendingPathComponent("client", isDirectory: true)
        try makeDirectory(nested)
        XCTAssertNoThrow(try CloudSafety.validateRoot(nested))
        XCTAssertEqual(try CloudSafety.identity(cloudProject), backend.identityForTest(cloudProject))
    }

    func testValidateRootRejectsContainersAndOutsidePaths() throws {
        let otherContainer = mobileDocuments.appendingPathComponent("ABC123~com~example~app", isDirectory: true)
        let otherDeep = otherContainer.appendingPathComponent("Cache", isDirectory: true)
        let outside = sandbox.appendingPathComponent("outside", isDirectory: true)
        try makeDirectory(otherContainer)
        try makeDirectory(otherDeep)
        try makeDirectory(outside)
        assertCase(try CloudSafety.validateRoot(cloudDocs)) { error in
            if case .rootIsContainer = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(mobileDocuments)) { error in
            if case .rootIsContainer = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(documents)) { error in
            if case .rootIsContainer = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(desktop)) { error in
            if case .rootIsContainer = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(otherContainer)) { error in
            if case .rootIsContainer = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(otherDeep)) { error in
            if case .rootOutsideICloudDrive = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(outside)) { error in
            if case .rootOutsideICloudDrive = error {
                return true
            }
            return false
        }
    }

    func testValidateRootRejectsSharedUnknownExcludedAndSymlinkAncestors() throws {
        let project = cloudDocs.appendingPathComponent("Project", isDirectory: true)
        try makeDirectory(project)
        XCTAssertNoThrow(try CloudSafety.validateRoot(project))

        mutateState(project) { state in
            state.isShared = true
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .itemShared = error {
                return true
            }
            return false
        }

        mutateState(project) { state in
            state.isShared = nil
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }

        mutateState(project) { state in
            state.isShared = false
            state.isExcludedFromSync = true
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .itemExcluded = error {
                return true
            }
            return false
        }

        mutateState(project) { state in
            state.isExcludedFromSync = false
            state.isUbiquitous = false
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .itemNotSynced = error {
                return true
            }
            return false
        }

        setState(backend.defaultState, for: project)
        mutateState(project) { state in
            state.hasUnresolvedConflicts = true
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .unresolvedConflict = error {
                return true
            }
            return false
        }

        setState(backend.defaultState, for: project)
        mutateState(project) { state in
            state.downloadingStatus = .notDownloaded
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .notFullyMaterialized = error {
                return true
            }
            return false
        }

        setState(backend.defaultState, for: project)
        backend.metadataMutators[project.path] = { info in
            info.st_flags |= UInt32(SF_DATALESS)
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .datalessItem = error {
                return true
            }
            return false
        }
        backend.metadataMutators[project.path] = nil

        mutateState(cloudDocs) { state in
            state.isShared = nil
        }
        assertCase(try CloudSafety.validateRoot(project)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }
        setState(backend.defaultState, for: cloudDocs)

        let real = cloudDocs.appendingPathComponent("Real", isDirectory: true)
        let nested = real.appendingPathComponent("Sub", isDirectory: true)
        let alias = cloudDocs.appendingPathComponent("Alias", isDirectory: true)
        try makeDirectory(nested)
        try FileManager.default.createSymbolicLink(atPath: alias.path, withDestinationPath: real.path)
        XCTAssertNoThrow(try CloudSafety.validateRoot(nested))
        let aliasNested = alias.appendingPathComponent("Sub", isDirectory: true)
        assertCase(try CloudSafety.validateRoot(aliasNested)) { error in
            if case .symlinkInPath = error {
                return true
            }
            return false
        }

        setState(CloudItemState(isUbiquitous: false, isExcludedFromSync: false, isShared: false), for: documents)
        let documentsFolder = documents.appendingPathComponent("Codex", isDirectory: true)
        try makeDirectory(documentsFolder)
        assertCase(try CloudSafety.validateRoot(documentsFolder)) { error in
            if case .itemNotSynced = error {
                return true
            }
            return false
        }
        setState(backend.defaultState, for: documents)
    }

    func testValidateRootRejectsPackageAndSensitiveAncestors() throws {
        let packageRoot = cloudDocs.appendingPathComponent("Demo.app", isDirectory: true)
        let packageChild = packageRoot.appendingPathComponent("Contents/Cache", isDirectory: true)
        try makeDirectory(packageChild)
        assertCase(try CloudSafety.validateRoot(packageRoot)) { error in
            if case .packageNotAllowed = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(packageChild)) { error in
            if case .packageNotAllowed = error {
                return true
            }
            return false
        }
        let repository = cloudDocs.appendingPathComponent("Repo", isDirectory: true)
        let gitFolder = repository.appendingPathComponent(".git", isDirectory: true)
        let gitChild = gitFolder.appendingPathComponent("Cache", isDirectory: true)
        try makeDirectory(gitChild)
        assertCase(try CloudSafety.validateRoot(gitFolder)) { error in
            if case .sensitiveContent = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.validateRoot(gitChild)) { error in
            if case .sensitiveContent = error {
                return true
            }
            return false
        }
    }

    func testChangeRequiresStrictDescendantAndMatchingIdentity() throws {
        let project = try makeProject()
        let targetIdentity = try CloudSafety.identity(project.target)

        assertCase(try CloudSafety.change(root: project.root, target: project.root, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .targetOutsideRoot = error {
                return true
            }
            return false
        }
        let sibling = cloudDocs.appendingPathComponent("Other", isDirectory: true)
        try makeDirectory(sibling)
        assertCase(try CloudSafety.change(root: project.root, target: sibling, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .targetOutsideRoot = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.change(root: project.root, target: cloudDocs, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .targetOutsideRoot = error {
                return true
            }
            return false
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: "wrong", excluding: true, automatic: false, backup: .off)) { error in
            if case .identityMismatch = error {
                return true
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)

        let oldTarget = project.root.appendingPathComponent("node_modules-old", isDirectory: true)
        try FileManager.default.moveItem(at: project.target, to: oldTarget)
        try makeDirectory(project.target)
        try writeText("new\n", to: project.target.appendingPathComponent("index.js"))
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .identityMismatch = error {
                return true
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)
    }

    func testChangeRejectsDeviceMismatchAndSensitiveAncestors() throws {
        let project = try makeProject()
        let targetIdentity = try CloudSafety.identity(project.target)
        backend.metadataMutators[project.target.path] = { info in
            info.st_dev += 1
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .deviceMismatch = error {
                return true
            }
            return false
        }
        backend.metadataMutators[project.target.path] = nil

        let repositoryCache = project.root.appendingPathComponent(".git/cache", isDirectory: true)
        try makeDirectory(repositoryCache)
        let repositoryIdentity = try CloudSafety.identity(repositoryCache)
        assertCase(try CloudSafety.change(root: project.root, target: repositoryCache, identity: repositoryIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .sensitiveContent = error {
                return true
            }
            return false
        }
        let bundledCache = project.root.appendingPathComponent("Embedded.app/cache", isDirectory: true)
        try makeDirectory(bundledCache)
        let bundledIdentity = try CloudSafety.identity(bundledCache)
        assertCase(try CloudSafety.change(root: project.root, target: bundledCache, identity: bundledIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .packageNotAllowed = error {
                return true
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)
    }

    func testManualExcludeChangesStateWithoutEditingContents() throws {
        let project = try makeProject()
        let file = project.target.appendingPathComponent("index.js")
        let originalData = try Data(contentsOf: file)
        let targetIdentity = try CloudSafety.identity(project.target)
        mutateState(project.target) { state in
            state.isUploaded = true
        }
        let result = try CloudSafety.change(
            root: project.root,
            target: project.target,
            identity: targetIdentity,
            excluding: true,
            automatic: false,
            backup: .off
        )
        XCTAssertNil(result)
        XCTAssertEqual(backend.writes.count, 1)
        XCTAssertEqual(backend.writes.first?.path, project.target.path)
        XCTAssertEqual(backend.writes.first?.excluded, true)
        XCTAssertEqual(CloudSafety.isExcluded(project.target), true)
        XCTAssertEqual(CloudSafety.isExcluded(project.root), false)
        XCTAssertEqual(try Data(contentsOf: file), originalData)
        XCTAssertEqual(try CloudSafety.identity(project.target), targetIdentity)
        XCTAssertTrue((try FileManager.default.attributesOfItem(atPath: project.target.path)[.type] as? FileAttributeType) == .typeDirectory)
    }

    func testManualExclusionChecksLocalChildrenAndFinderMetadata() throws {
        let project = try makeProject()
        let identity = try CloudSafety.identity(project.target)
        let finder = project.target.appendingPathComponent(".DS_Store")
        let child = project.target.appendingPathComponent("local")
        let file = child.appendingPathComponent("local.txt")
        try writeText("finder", to: finder)
        try writeText("data", to: file)
        let metadata = CloudItemState(isUbiquitous: false, isExcludedFromSync: false, isShared: false)
        setState(metadata, for: finder)
        markExcluded(child)
        func exclude(automatic: Bool = false) throws {
            _ = try CloudSafety.change(root: project.root, target: project.target, identity: identity,
                                       excluding: true, automatic: automatic, backup: .off)
        }
        XCTAssertThrowsError(try exclude(automatic: true))
        mutateState(finder) { $0.isShared = true }
        XCTAssertThrowsError(try exclude())
        setState(metadata, for: finder)
        setState(metadata, for: file)
        XCTAssertThrowsError(try exclude())
        markExcluded(child)
        mutateState(file) { $0.hasUnresolvedConflicts = true }
        XCTAssertThrowsError(try exclude())
        markExcluded(child)
        XCTAssertTrue(backend.writes.isEmpty)
        try exclude()
        XCTAssertEqual(backend.writes.count, 1)
        XCTAssertEqual(try String(contentsOf: finder, encoding: .utf8), "finder")
    }

    func testManualExcludeRejectsUnsafeTreeItems() throws {
        func freshTarget(_ name: String) throws -> (root: URL, target: URL, identity: String) {
            let project = try makeProject(named: name)
            return (project.root, project.target, try CloudSafety.identity(project.target))
        }

        var caseProject = try freshTarget("ExternalLink")
        let outsideFile = sandbox.appendingPathComponent("outside.txt")
        try writeText("outside", to: outsideFile)
        try FileManager.default.createSymbolicLink(atPath: caseProject.target.appendingPathComponent("link").path, withDestinationPath: outsideFile.path)
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .externalSymbolicLink = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("AbsoluteLink")
        let insideFile = caseProject.target.appendingPathComponent("real.txt")
        try writeText("inside", to: insideFile)
        try FileManager.default.createSymbolicLink(atPath: caseProject.target.appendingPathComponent("absolute").path, withDestinationPath: insideFile.path)
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .externalSymbolicLink = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("DanglingLink")
        try FileManager.default.createSymbolicLink(atPath: caseProject.target.appendingPathComponent("dangling").path, withDestinationPath: "missing.txt")
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .invalidSymbolicLink = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("HardLink")
        let externalSource = sandbox.appendingPathComponent("hard-source.txt")
        try writeText("hard", to: externalSource)
        try FileManager.default.linkItem(at: externalSource, to: caseProject.target.appendingPathComponent("hard.txt"))
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .hardLinkNotAllowed = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("Package")
        try makeDirectory(caseProject.target.appendingPathComponent("Demo.app", isDirectory: true))
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .packageNotAllowed = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("Git")
        try makeDirectory(caseProject.target.appendingPathComponent(".git", isDirectory: true))
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .sensitiveContent = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("Environment")
        try writeText("SECRET=1", to: caseProject.target.appendingPathComponent("config/.env"))
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .sensitiveContent = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("Database")
        try writeText("rows", to: caseProject.target.appendingPathComponent("cache.sqlite3"))
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .sensitiveContent = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("Dataless")
        let datalessFile = caseProject.target.appendingPathComponent("index.js")
        backend.metadataMutators[datalessFile.path] = { info in
            info.st_flags |= UInt32(SF_DATALESS)
        }
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .datalessItem = error {
                return true
            }
            return false
        }
        backend.metadataMutators[datalessFile.path] = nil

        caseProject = try freshTarget("SharedChild")
        mutateState(datalessFileIn(caseProject.target)) { state in
            state.isShared = true
        }
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .itemShared = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("ConflictChild")
        mutateState(datalessFileIn(caseProject.target)) { state in
            state.hasUnresolvedConflicts = true
        }
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .unresolvedConflict = error {
                return true
            }
            return false
        }

        caseProject = try freshTarget("NotDownloadedChild")
        mutateState(datalessFileIn(caseProject.target)) { state in
            state.downloadingStatus = .notDownloaded
        }
        assertCase(try CloudSafety.change(root: caseProject.root, target: caseProject.target, identity: caseProject.identity, excluding: true, automatic: false, backup: .off)) { error in
            if case .notFullyMaterialized = error {
                return true
            }
            return false
        }

        XCTAssertTrue(backend.writes.isEmpty)
    }

    private func datalessFileIn(_ target: URL) -> URL {
        target.appendingPathComponent("index.js")
    }

    func testValidInternalRelativeSymlinksAreAllowedAndUntouched() throws {
        let project = try makeProject(named: "Symlinks")
        let libraryFolder = project.target.appendingPathComponent("lib", isDirectory: true)
        let binaryFolder = project.target.appendingPathComponent("bin", isDirectory: true)
        try makeDirectory(libraryFolder)
        try makeDirectory(binaryFolder)
        let realFile = libraryFolder.appendingPathComponent("real.txt")
        try writeText("real", to: realFile)
        let toolLink = binaryFolder.appendingPathComponent("tool")
        let directoryLink = project.target.appendingPathComponent("lib-link")
        try FileManager.default.createSymbolicLink(atPath: toolLink.path, withDestinationPath: "../lib/real.txt")
        try FileManager.default.createSymbolicLink(atPath: directoryLink.path, withDestinationPath: "lib")
        let targetIdentity = try CloudSafety.identity(project.target)
        let result = try CloudSafety.change(
            root: project.root,
            target: project.target,
            identity: targetIdentity,
            excluding: true,
            automatic: false,
            backup: .off
        )
        XCTAssertNil(result)
        XCTAssertEqual(backend.writes.count, 1)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: toolLink.path), "../lib/real.txt")
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: directoryLink.path), "lib")
        XCTAssertEqual(CloudSafety.isExcluded(project.target), true)
    }

    func testAutoExcludeRequiresFreshLocalTreeState() throws {
        let fresh = try makeProject(named: "AutoFresh")
        let freshIdentity = try CloudSafety.identity(fresh.target)
        XCTAssertNil(try CloudSafety.change(root: fresh.root, target: fresh.target, identity: freshIdentity, excluding: true, automatic: true, backup: .off))
        XCTAssertEqual(backend.writes.count, 1)
        XCTAssertEqual(CloudSafety.isExcluded(fresh.target), true)

        let uploaded = try makeProject(named: "AutoUploaded")
        let uploadedIdentity = try CloudSafety.identity(uploaded.target)
        mutateState(uploaded.target) { state in
            state.isUploaded = true
        }
        assertCase(try CloudSafety.change(root: uploaded.root, target: uploaded.target, identity: uploadedIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .cloudCopyExists = error {
                return true
            }
            return false
        }
        XCTAssertEqual(backend.writes.count, 1)

        let uploadedChild = try makeProject(named: "AutoUploadedChild")
        let uploadedChildIdentity = try CloudSafety.identity(uploadedChild.target)
        mutateState(uploadedChild.target.appendingPathComponent("index.js")) { state in
            state.isUploaded = true
        }
        assertCase(try CloudSafety.change(root: uploadedChild.root, target: uploadedChild.target, identity: uploadedChildIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .cloudCopyExists = error {
                return true
            }
            return false
        }

        let unknownUpload = try makeProject(named: "AutoUnknownUpload")
        let unknownUploadIdentity = try CloudSafety.identity(unknownUpload.target)
        mutateState(unknownUpload.target) { state in
            state.isUploaded = nil
        }
        assertCase(try CloudSafety.change(root: unknownUpload.root, target: unknownUpload.target, identity: unknownUploadIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }

        let downloading = try makeProject(named: "AutoDownloading")
        let downloadingIdentity = try CloudSafety.identity(downloading.target)
        mutateState(downloading.target) { state in
            state.isDownloading = true
        }
        assertCase(try CloudSafety.change(root: downloading.root, target: downloading.target, identity: downloadingIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .downloadingInProgress = error {
                return true
            }
            return false
        }

        let notDownloaded = try makeProject(named: "AutoNotDownloaded")
        let notDownloadedIdentity = try CloudSafety.identity(notDownloaded.target)
        mutateState(notDownloaded.target) { state in
            state.downloadingStatus = .notDownloaded
        }
        assertCase(try CloudSafety.change(root: notDownloaded.root, target: notDownloaded.target, identity: notDownloadedIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .notFullyMaterialized = error {
                return true
            }
            return false
        }

        let otherStatus = try makeProject(named: "AutoOtherStatus")
        let otherStatusIdentity = try CloudSafety.identity(otherStatus.target)
        mutateState(otherStatus.target) { state in
            state.downloadingStatus = .other
        }
        assertCase(try CloudSafety.change(root: otherStatus.root, target: otherStatus.target, identity: otherStatusIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }

        let shared = try makeProject(named: "AutoShared")
        let sharedIdentity = try CloudSafety.identity(shared.target)
        mutateState(shared.target.appendingPathComponent("index.js")) { state in
            state.isShared = true
        }
        assertCase(try CloudSafety.change(root: shared.root, target: shared.target, identity: sharedIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .itemShared = error {
                return true
            }
            return false
        }

        let downloaded = try makeProject(named: "AutoDownloaded")
        let downloadedIdentity = try CloudSafety.identity(downloaded.target)
        mutateState(downloaded.target) { state in
            state.downloadingStatus = .downloaded
            state.isUploading = true
        }
        XCTAssertNil(try CloudSafety.change(root: downloaded.root, target: downloaded.target, identity: downloadedIdentity, excluding: true, automatic: true, backup: .off))
        XCTAssertEqual(CloudSafety.isExcluded(downloaded.target), true)

        let optionalStatus = try makeProject(named: "AutoOptionalStatus")
        let optionalStatusIdentity = try CloudSafety.identity(optionalStatus.target)
        mutateState(optionalStatus.target) { state in
            state.downloadingStatus = nil
            state.isShared = nil
            state.hasUnresolvedConflicts = nil
        }
        assertCase(try CloudSafety.change(root: optionalStatus.root, target: optionalStatus.target, identity: optionalStatusIdentity, excluding: true, automatic: true, backup: .off)) { error in
            if case .cloudStateUnclear = error { return true }
            return false
        }
        XCTAssertEqual(backend.writes.count, 2)
    }

    func testRestoreRequiresExcludedTargetAndSyncedAncestors() throws {
        let project = try makeProject(named: "Restore")
        let targetIdentity = try CloudSafety.identity(project.target)
        markExcluded(project.target)
        XCTAssertEqual(CloudSafety.isExcluded(project.target), true)
        XCTAssertEqual(CloudSafety.isExcluded(project.root), false)
        let restoreResult = try CloudSafety.change(
            root: project.root,
            target: project.target,
            identity: targetIdentity,
            excluding: false,
            automatic: false,
            backup: .off
        )
        XCTAssertNil(restoreResult)
        XCTAssertEqual(backend.writes.count, 1)
        XCTAssertEqual(backend.writes.first?.excluded, false)
        XCTAssertEqual(CloudSafety.isExcluded(project.target), false)
        XCTAssertEqual(stateFor(project.target).isUbiquitous, true)
        XCTAssertEqual(stateFor(project.target.appendingPathComponent("index.js")).isUbiquitous, true)

        let activeProject = try makeProject(named: "RestoreActive")
        let activeIdentity = try CloudSafety.identity(activeProject.target)
        XCTAssertNil(try CloudSafety.change(root: activeProject.root, target: activeProject.target, identity: activeIdentity, excluding: false, automatic: false, backup: .off))
        XCTAssertEqual(backend.writes.count, 1)

        let unclearProject = try makeProject(named: "RestoreUnclear")
        let unclearIdentity = try CloudSafety.identity(unclearProject.target)
        mutateState(unclearProject.target) { state in
            state.isUbiquitous = false
            state.isExcludedFromSync = false
        }
        assertCase(try CloudSafety.change(root: unclearProject.root, target: unclearProject.target, identity: unclearIdentity, excluding: false, automatic: false, backup: .off)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }
        mutateState(unclearProject.target) { state in
            state.isUbiquitous = true
            state.isExcludedFromSync = true
        }
        assertCase(try CloudSafety.change(root: unclearProject.root, target: unclearProject.target, identity: unclearIdentity, excluding: false, automatic: false, backup: .off)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }

        let parentProject = try makeProject(named: "RestoreParent")
        let group = parentProject.root.appendingPathComponent("group", isDirectory: true)
        let nestedTarget = group.appendingPathComponent("node_modules", isDirectory: true)
        try makeDirectory(nestedTarget)
        try writeText("nested", to: nestedTarget.appendingPathComponent("index.js"))
        let nestedIdentity = try CloudSafety.identity(nestedTarget)
        markExcluded(nestedTarget)
        mutateState(group) { state in
            state.isUbiquitous = false
            state.isExcludedFromSync = true
        }
        assertCase(try CloudSafety.change(root: parentProject.root, target: nestedTarget, identity: nestedIdentity, excluding: false, automatic: false, backup: .off)) { error in
            if case .parentNotInICloud(let url) = error {
                return url.path == group.path
            }
            return false
        }

        let childProject = try makeProject(named: "RestoreChild")
        let childIdentity = try CloudSafety.identity(childProject.target)
        let childFile = childProject.target.appendingPathComponent("index.js")
        markExcluded(childProject.target)
        setState(backend.defaultState, for: childFile)
        assertCase(try CloudSafety.change(root: childProject.root, target: childProject.target, identity: childIdentity, excluding: false, automatic: false, backup: .off)) { error in
            if case .cloudStateUnclear = error {
                return true
            }
            return false
        }
        XCTAssertEqual(backend.writes.count, 1)
    }

    func testBackupPolicyOrderingAndFailures() throws {
        var events: [String] = []
        let backupURL = sandbox.appendingPathComponent("backup", isDirectory: true)
        try makeDirectory(backupURL)
        CloudSafetyTestHooks.backupCopy = { source in
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
            events.append("backup")
            return backupURL
        }

        var project = try makeProject(named: "ManualBackup")
        var targetIdentity = try CloudSafety.identity(project.target)
        backend.events.removeAll()
        let manualResult = try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual)
        XCTAssertEqual(manualResult, backupURL)
        XCTAssertEqual(events, ["backup"])
        XCTAssertEqual(backend.writes.count, 1)
        XCTAssertEqual(backend.events, ["write"])

        events.removeAll()
        project = try makeProject(named: "AutoManualBackup")
        targetIdentity = try CloudSafety.identity(project.target)
        backend.events.removeAll()
        CloudSafetyTestHooks.backupCopy = { source in
            XCTFail("Manual backup mode must not back up automatic changes")
            return source
        }
        let autoManualResult = try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: true, backup: .manual)
        XCTAssertNil(autoManualResult)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(backend.writes.count, 2)

        events.removeAll()
        project = try makeProject(named: "AutoAlwaysBackup")
        targetIdentity = try CloudSafety.identity(project.target)
        backend.events.removeAll()
        CloudSafetyTestHooks.backupCopy = { source in
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
            events.append("backup")
            return backupURL
        }
        let autoAlwaysResult = try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: true, backup: .always)
        XCTAssertEqual(autoAlwaysResult, backupURL)
        XCTAssertEqual(events, ["backup"])
        XCTAssertEqual(backend.writes.count, 3)

        project = try makeProject(named: "OffBackup")
        targetIdentity = try CloudSafety.identity(project.target)
        events.removeAll()
        backend.events.removeAll()
        CloudSafetyTestHooks.backupCopy = { source in
            XCTFail("Backup must be off")
            return source
        }
        let offResult = try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .off)
        XCTAssertNil(offResult)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(backend.writes.count, 4)

        project = try makeProject(named: "FailingBackup")
        targetIdentity = try CloudSafety.identity(project.target)
        events.removeAll()
        backend.events.removeAll()
        CloudSafetyTestHooks.backupCopy = { source in
            events.append("backup-failed")
            throw NSError(domain: "SafetyTests", code: 9, userInfo: [NSLocalizedDescriptionKey: "disk full"])
        }
        XCTAssertThrowsError(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual))
        XCTAssertEqual(events, ["backup-failed"])
        XCTAssertEqual(backend.writes.count, 4)
    }

    func testPreflightAfterBackupDetectsTreeIdentityAndRootChanges() throws {
        let backupURL = sandbox.appendingPathComponent("backup", isDirectory: true)
        try makeDirectory(backupURL)

        var project = try makeProject(named: "ChangedFile")
        var targetIdentity = try CloudSafety.identity(project.target)
        CloudSafetyTestHooks.backupCopy = { source in
            try Data("changed during backup".utf8).write(to: source.appendingPathComponent("index.js"))
            return backupURL
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual)) { error in
            if case .contentsChanged = error {
                return true
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)

        project = try makeProject(named: "AddedFile")
        targetIdentity = try CloudSafety.identity(project.target)
        CloudSafetyTestHooks.backupCopy = { source in
            try Data("new".utf8).write(to: source.appendingPathComponent("added.txt"))
            return backupURL
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual)) { error in
            if case .contentsChanged = error {
                return true
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)

        project = try makeProject(named: "ReplacedTarget")
        targetIdentity = try CloudSafety.identity(project.target)
        CloudSafetyTestHooks.backupCopy = { source in
            let oldTarget = source.deletingLastPathComponent().appendingPathComponent("node_modules-old", isDirectory: true)
            try FileManager.default.moveItem(at: source, to: oldTarget)
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
            try Data("replacement".utf8).write(to: source.appendingPathComponent("index.js"))
            return backupURL
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual)) { error in
            if case .contentsChanged = error {
                return true
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)

        project = try makeProject(named: "ReplacedRoot")
        targetIdentity = try CloudSafety.identity(project.target)
        let originalRoot = project.root
        CloudSafetyTestHooks.backupCopy = { source in
            let oldRoot = originalRoot.deletingLastPathComponent().appendingPathComponent("Project-old", isDirectory: true)
            try FileManager.default.moveItem(at: originalRoot, to: oldRoot)
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
            try Data("replacement".utf8).write(to: source.appendingPathComponent("index.js"))
            return backupURL
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual)) { error in
            if case .contentsChanged(let url) = error {
                return url.path == originalRoot.path
            }
            return false
        }
        XCTAssertTrue(backend.writes.isEmpty)
    }

    func testReadbackSettlingTimeoutAndPostWriteTampering() throws {
        let backupURL = sandbox.appendingPathComponent("backup", isDirectory: true)
        try makeDirectory(backupURL)
        CloudSafetyTestHooks.backupCopy = { source in
            backupURL
        }

        var project = try makeProject(named: "Settles")
        var targetIdentity = try CloudSafety.identity(project.target)
        backend.readbacksBeforeSettle = 2
        CloudSafetyTestHooks.readbackAttempts = 6
        XCTAssertNil(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .off))
        XCTAssertEqual(CloudSafety.isExcluded(project.target), true)
        backend.readbacksBeforeSettle = 0

        project = try makeProject(named: "Timeout")
        targetIdentity = try CloudSafety.identity(project.target)
        backend.readbacksBeforeSettle = 20
        CloudSafetyTestHooks.readbackAttempts = 2
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .verificationFailed(let url, let backup) = error {
                return url.path == project.target.path && backup == nil
            }
            return false
        }
        XCTAssertEqual(backend.writes.count, 2)
        backend.readbacksBeforeSettle = 0
        CloudSafetyTestHooks.readbackAttempts = 4

        project = try makeProject(named: "TimeoutBackup")
        targetIdentity = try CloudSafety.identity(project.target)
        backend.readbacksBeforeSettle = 20
        CloudSafetyTestHooks.readbackAttempts = 1
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .manual)) { error in
            if case .verificationFailed(let url, let backup) = error {
                return url.path == project.target.path && backup == backupURL
            }
            return false
        }
        backend.readbacksBeforeSettle = 0
        CloudSafetyTestHooks.readbackAttempts = 4

        project = try makeProject(named: "Tampered")
        targetIdentity = try CloudSafety.identity(project.target)
        let tamperedFile = project.target.appendingPathComponent("index.js")
        backend.afterSetExcluded = { _, excluded in
            if excluded {
                try? Data("tampered after write".utf8).write(to: tamperedFile)
            }
        }
        assertCase(try CloudSafety.change(root: project.root, target: project.target, identity: targetIdentity, excluding: true, automatic: false, backup: .off)) { error in
            if case .verificationFailed(let url, let backup) = error {
                return url.path == project.target.path && backup == nil
            }
            return false
        }
        backend.afterSetExcluded = nil
        XCTAssertEqual(backend.writes.count, 4)
    }

    func testIsExcludedClassifiesStatesAndRealFallback() throws {
        let folder = sandbox.appendingPathComponent("folder", isDirectory: true)
        try makeDirectory(folder)
        XCTAssertEqual(CloudSafety.isExcluded(folder), false)
        setState(excludedState(), for: folder)
        XCTAssertEqual(CloudSafety.isExcluded(folder), true)
        setState(CloudItemState(isUbiquitous: nil, isExcludedFromSync: nil), for: folder)
        XCTAssertNil(CloudSafety.isExcluded(folder))
        setState(CloudItemState(isUbiquitous: false, isExcludedFromSync: false), for: folder)
        XCTAssertNil(CloudSafety.isExcluded(folder))
        setState(CloudItemState(isUbiquitous: true, isExcludedFromSync: true), for: folder)
        XCTAssertNil(CloudSafety.isExcluded(folder))
        mutateState(folder) { state in
            state.isUbiquitous = true
            state.isExcludedFromSync = false
            state.isShared = true
        }
        XCTAssertNil(CloudSafety.isExcluded(folder))
        mutateState(folder) { state in
            state.isShared = false
            state.hasUnresolvedConflicts = true
        }
        XCTAssertNil(CloudSafety.isExcluded(folder))
        setState(backend.defaultState, for: folder)
        backend.metadataMutators[folder.path] = { info in
            info.st_flags |= UInt32(SF_DATALESS)
        }
        XCTAssertNil(CloudSafety.isExcluded(folder))
        backend.metadataMutators[folder.path] = nil
        let link = sandbox.appendingPathComponent("folder-link")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: folder.path)
        XCTAssertNil(CloudSafety.isExcluded(link))

        CloudSafetyTestHooks.backend = nil
        XCTAssertNil(CloudSafety.isExcluded(folder))
        assertCase(try CloudSafety.validateRoot(folder)) { error in
            if case .rootOutsideICloudDrive = error {
                return true
            }
            return false
        }
        XCTAssertEqual(try CloudSafety.identity(folder), backend.identityForTest(folder))
    }

    func testLocalizedMessagesExistInChineseAndEnglish() {
        let target = URL(fileURLWithPath: "/private/tmp/example")
        let backup = URL(fileURLWithPath: "/private/tmp/backup")
        let error = CloudSafetyError.verificationFailed(target, backup: backup)
        let chinese = error.message(in: .chinese)
        let english = error.message(in: .english)
        XCTAssertTrue(chinese.contains("系统尚未确认"))
        XCTAssertTrue(chinese.contains(target.path))
        XCTAssertTrue(chinese.contains(backup.path))
        XCTAssertTrue(english.contains("did not confirm"))
        XCTAssertTrue(english.contains(target.path))
        XCTAssertTrue(english.contains(backup.path))
        XCTAssertNotEqual(chinese, english)
        let mismatch = CloudSafetyError.identityMismatch(expected: "old", actual: "new", at: target)
        XCTAssertTrue(mismatch.message(in: .chinese).contains("文件夹已被替换"))
        XCTAssertTrue(mismatch.message(in: .english).contains("folder was replaced"))
        XCTAssertFalse(mismatch.localizedDescription.isEmpty)
        let shared = CloudSafetyError.itemShared(target)
        XCTAssertTrue(shared.message(in: .chinese).contains("共享"))
        XCTAssertTrue(shared.message(in: .english).contains("Shared"))
    }
}

final class SyntheticBackend: CloudSafetyBackend {
    let bases: ICloudSafetyBases
    let live: LiveCloudSafetyBackend
    var defaultState: CloudItemState
    var states: [String: CloudItemState] = [:]
    var metadataMutators: [String: (inout stat) -> Void] = [:]
    var writes: [(path: String, excluded: Bool)] = []
    var events: [String] = []
    var beforeSetExcluded: ((String, Bool) throws -> Void)?
    var afterSetExcluded: ((String, Bool) -> Void)?
    var readbacksBeforeSettle = 0
    private var pendingChange: PendingChange?

    struct PendingChange {
        let path: String
        let excluded: Bool
        var remaining: Int
    }

    init(bases: ICloudSafetyBases) {
        self.bases = bases
        self.live = LiveCloudSafetyBackend.shared
        self.defaultState = CloudItemState(
            isUbiquitous: true,
            isExcludedFromSync: false,
            isShared: false,
            hasUnresolvedConflicts: false,
            downloadingStatus: .current,
            isUploading: false,
            isUploaded: false,
            isDownloading: false
        )
    }

    func allowedICloudBases() -> ICloudSafetyBases {
        bases
    }

    func metadata(for url: URL) throws -> stat {
        var info = try live.metadata(for: url)
        if let mutator = metadataMutators[url.path] {
            mutator(&info)
        }
        return info
    }

    func attributes(for url: URL) throws -> CloudItemState {
        let key = url.path
        if let pending = pendingChange, pending.path == key {
            if pending.remaining > 0 {
                pendingChange?.remaining = pending.remaining - 1
                return state(forPath: key)
            }
            pendingChange = nil
            applyExcludedState(excluded: pending.excluded, targetPath: key)
        }
        return state(forPath: key)
    }

    func setExcludedFromSync(_ excluded: Bool, for url: URL) throws {
        let key = url.path
        events.append("write")
        if let beforeSetExcluded {
            try beforeSetExcluded(key, excluded)
        }
        writes.append((path: key, excluded: excluded))
        if readbacksBeforeSettle > 0 {
            pendingChange = PendingChange(path: key, excluded: excluded, remaining: readbacksBeforeSettle)
        } else {
            applyExcludedState(excluded: excluded, targetPath: key)
        }
        if let afterSetExcluded {
            afterSetExcluded(key, excluded)
        }
    }

    func readSymbolicLink(at url: URL) throws -> String {
        try live.readSymbolicLink(at: url)
    }

    func resolvedPath(for url: URL) throws -> String {
        try live.resolvedPath(for: url)
    }

    func isPackage(at url: URL, metadata: stat) -> Bool {
        live.isPackage(at: url, metadata: metadata)
    }

    func identityForTest(_ url: URL) -> String {
        guard let info = try? live.metadata(for: url) else {
            return ""
        }
        return CloudSafetyEngine.formatIdentity(info)
    }

    func allPaths(under url: URL) -> [String] {
        var result: [String] = [url.path]
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        for name in names {
            let child = URL(fileURLWithPath: (url.path as NSString).appendingPathComponent(name))
            let info = try? live.metadata(for: child)
            if let info, (info.st_mode & S_IFMT) == S_IFDIR {
                result.append(contentsOf: allPaths(under: child))
            } else {
                result.append(child.path)
            }
        }
        return result
    }

    private func state(forPath path: String) -> CloudItemState {
        states[path] ?? defaultState
    }

    private func applyExcludedState(excluded: Bool, targetPath: String) {
        let targetURL = URL(fileURLWithPath: targetPath)
        let newState: CloudItemState
        if excluded {
            newState = CloudItemState(
                isUbiquitous: false,
                isExcludedFromSync: true,
                isShared: false,
                hasUnresolvedConflicts: false,
                downloadingStatus: nil,
                isUploading: nil,
                isUploaded: nil,
                isDownloading: nil
            )
        } else {
            newState = CloudItemState(
                isUbiquitous: true,
                isExcludedFromSync: false,
                isShared: false,
                hasUnresolvedConflicts: false,
                downloadingStatus: .current,
                isUploading: true,
                isUploaded: false,
                isDownloading: false
            )
        }
        for path in allPaths(under: targetURL) {
            states[path] = newState
        }
    }
}
