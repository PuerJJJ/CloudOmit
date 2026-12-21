import AppKit
import Combine
import CloudOmitCore
import UserNotifications

func tr(_ en: String, _ zh: String) -> String {
    let language = UserDefaults.standard.string(forKey: "language") ?? "system"
    return (language == "zh" || language == "system" && Locale.preferredLanguages.first?.hasPrefix("zh") == true) ? zh : en
}

func sizeLabel(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .decimal)
}

enum SectionID: String, CaseIterable, Identifiable {
    case overview, transfers, projects, exclusions, rules, history, settings
    var id: Self { self }
    var label: String {
        switch self {
        case .overview: return tr("Overview", "概览")
        case .transfers: return tr("Transfers", "实时传输")
        case .projects: return tr("Projects", "项目管理")
        case .exclusions: return tr("Local folders", "排除管理")
        case .rules: return tr("Rules", "规则中心")
        case .history: return tr("Activity", "活动记录")
        case .settings: return tr("Settings", "设置")
        }
    }
    var symbol: String {
        switch self {
        case .overview: return "rectangle.grid.2x2"
        case .transfers: return "arrow.up.arrow.down.circle"
        case .projects: return "folder"
        case .exclusions: return "internaldrive"
        case .rules: return "slider.horizontal.3"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

private enum DiscoveryOutcome: Sendable {
    case success(ICloudDiscoveryReport)
    case cancelled
    case failure
}

@MainActor final class Workspace: ObservableObject {
    @Published var library = Library() {
        didSet {
            cachedPending = nil
        }
    }
    @Published var rows: [FolderRecord] = [] {
        didSet {
            cachedTotals = nil
            cachedPending = nil
            cachedRowRules = nil
            excludedPaths = Set(rows.filter(\.excluded).map(\.id))
            guard !updatingRowInPlace else { return }
            let nextPaths = Set(rows.map(\.id))
            if nextPaths != trackedPaths { trackedPaths = nextPaths }
            rowPositions = Dictionary(rows.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }
    private var cachedTotals: (directories: Int, files: Int, bytes: Int64)?
    private var cachedPending: [FolderRecord]?
    private var cachedRowRules: Set<String>?
    private var rowPositions: [String: Int] = [:]
    private var updatingRowInPlace = false
    private(set) var trackedPaths = Set<String>()
    private var excludedPaths = Set<String>()
    @Published var page: SectionID = .overview
    @Published var projectID: String?
    @Published var folderScope: String?
    @Published var busy = false
    @Published private(set) var scanning = false
    @Published private(set) var pendingAction = false
    @Published var problem: String?
    @Published var lastScan: Date?
    @Published var iCloudLocations: [ICloudLocation] = []
    @Published var discoveredExclusions: [DiscoveredExclusion] = []
    @Published var discoveryBusy = false
    @Published var discoveryCheckedAt: Date?
    @Published var discoveryIsIncomplete = false
    @Published var discoveryFailureCount = 0
    @Published private(set) var locked = false
    @Published private(set) var watching = false
    @Published private(set) var safetyConsentPending = false
    let monitor = TransferMonitor()
    var showWindow: (() -> Void)?
    private let watcher = FolderWatcher()
    private var ready: [String: Date] = [:]
    private var newPaths: Set<String> = []
    private var changed: Set<URL> = []
    private var changedProjects: Set<String> = []
    private var watchedRootPaths: Set<String> = []
    private var pendingFull = false
    private var blockedAuto: Set<String> = []
    private var deferred: Task<Void, Never>?
    private var delayStart: Date?
    private var previousSweep = Date.distantPast
    private var lastIncrementalScan = Date.distantPast
    private var eventBurst = 0
    private var hasPendingCreations = false
    private var trackingGeneration = UUID()
    private var lastNotification = Date.distantPast
    private enum PendingReview {
        case single(url: URL, excluding: Bool)
        case selection(ids: [String], excluding: Bool)
        case recheck(url: URL)
    }
    private var pendingReview: PendingReview?
    private let libraryURL: URL
    private let discoveryEnabled: Bool
    private var discoveryTask: Task<Void, Never>?
    private var discoveryGeneration = UUID()
    private var transferNotifications: AnyCancellable?
    private var stalledTransferIDs: Set<String> = []

    init(libraryURL: URL = Library.location, discoveryEnabled: Bool = true) {
        self.libraryURL = libraryURL
        self.discoveryEnabled = discoveryEnabled
        transferNotifications = monitor.readingChanges.sink { [weak self] readings in
            Task { @MainActor in
                self?.handleTransferReadings(readings)
            }
        }
    }

    #if DEBUG
    func usePreviewStatus() { watching = true }

    func loadPreviewDiscovery() {
        iCloudLocations = [
            ICloudLocation(kind: .iCloudDrive, url: URL(fileURLWithPath: "/Examples/iCloud Drive", isDirectory: true)),
            ICloudLocation(kind: .documents, url: URL(fileURLWithPath: "/Examples/Documents", isDirectory: true)),
            ICloudLocation(kind: .desktop, url: URL(fileURLWithPath: "/Examples/Desktop", isDirectory: true))
        ]
        let samples: [(String, ICloudLocationKind, Int, Int64, String)] = [
            ("/Examples/Portal/Web/node_modules", .iCloudDrive, 8204, 188_400_000, "node.node-modules"),
            ("/Examples/Notebook/.venv", .documents, 1240, 52_100_000, "python.venv")
        ]
        discoveredExclusions = samples.compactMap { path, kind, files, bytes, ruleID in
            guard let rule = CacheRules.all.first(where: { $0.id == ruleID }) else { return nil }
            return DiscoveredExclusion(
                url: URL(fileURLWithPath: path, isDirectory: true),
                locationKind: kind,
                rule: rule,
                fileCount: files,
                bytes: bytes
            )
        }
        discoveryCheckedAt = Date()
        discoveryBusy = false
        discoveryIsIncomplete = false
        discoveryFailureCount = 0
    }
    #endif

    /// Foreground mutations block new folder actions. A read-only background
    /// scan queues one requested action instead of making every control flicker.
    var blocksFolderActions: Bool {
        locked || pendingAction || (busy && !scanning)
    }

    var selected: Project? { library.projects.first { $0.id == projectID } ?? library.projects.first }
    var pending: [FolderRecord] {
        if let cachedPending { return cachedPending }
        let result = rows.filter { row in
            !row.excluded && project(row.projectID)?.exempts(row.key) == false
        }
        cachedPending = result
        return result
    }
    var rowRules: Set<String> {
        if let cachedRowRules { return cachedRowRules }
        let rules = Set(rows.map(\.rule))
        cachedRowRules = rules
        return rules
    }
    func row(_ id: String) -> FolderRecord? {
        guard let position = rowPositions[id], rows.indices.contains(position),
              rows[position].id == id else { return nil }
        return rows[position]
    }
    var totals: (directories: Int, files: Int, bytes: Int64) {
        if let cachedTotals { return cachedTotals }
        let local = rows.filter(\.excluded)
        let paths = Set(local.map(\.id))
        var files = 0, bytes: Int64 = 0
        for row in local {
            guard Self.trackedAncestor(of: row.id, in: paths) == nil else { continue }
            files += row.files
            bytes += row.bytes
        }
        cachedTotals = (local.count, files, bytes)
        return (local.count, files, bytes)
    }

    private static func trackedAncestor(of path: String, in paths: Set<String>) -> String? {
        var ancestor = path
        while let slash = ancestor.lastIndex(of: "/") {
            ancestor.removeSubrange(slash...)
            if paths.contains(ancestor) { return ancestor }
        }
        return nil
    }

    private func isStrictlyInsideExcludedRow(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        guard !trackedPaths.contains(path),
              let parent = Self.trackedAncestor(of: path, in: trackedPaths) else { return false }
        return excludedPaths.contains(parent)
    }

    func start() {
        do { library = try Library.load(from: libraryURL) }
        catch {
            monitor.start()
            locked = true
            problem = tr("Could not read local state. Changes are disabled to protect your settings.", "无法读取本地记录。为保护设置，已禁止更改。")
            return
        }
        projectID = library.projects.first?.id
        refreshWatch()
        refreshDiscovery()
    }

    func requireSafetyConsent() {
        safetyConsentPending = true
    }

    func grantSafetyConsent() {
        safetyConsentPending = false
    }

    func stop() {
        watcher.stop()
        watching = false
        trackingGeneration = UUID()
        pendingReview = nil
        pendingAction = false
        changed.removeAll()
        pendingFull = false
        lastIncrementalScan = Date.distantPast
        eventBurst = 0
        hasPendingCreations = false
        deferred?.cancel()
        monitor.stop()
        discoveryTask?.cancel()
        discoveryTask = nil
        discoveryGeneration = UUID()
        discoveryBusy = false
    }

    func refreshDiscovery() {
        guard discoveryEnabled, !safetyConsentPending, !locked else { return }
        discoveryTask?.cancel()
        let generation = UUID()
        discoveryGeneration = generation
        let locations = ICloudDiscovery.configuredLocations()
        iCloudLocations = locations
        discoveredExclusions = []
        discoveryCheckedAt = nil
        discoveryIsIncomplete = false
        discoveryFailureCount = 0
        guard !locations.isEmpty else {
            discoveryBusy = false
            discoveryCheckedAt = Date()
            discoveryTask = nil
            return
        }
        discoveryBusy = true
        discoveryTask = Task { [weak self] in
            let worker = Task.detached(priority: .utility) { () -> DiscoveryOutcome in
                do {
                    return .success(try ICloudDiscovery.discover())
                } catch is CancellationError {
                    return .cancelled
                } catch {
                    return .failure
                }
            }
            let outcome = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard let self, !Task.isCancelled, self.discoveryGeneration == generation else { return }
            switch outcome {
            case .success(let report):
                self.iCloudLocations = report.locations
                self.discoveredExclusions = report.exclusions
                self.discoveryIsIncomplete = !report.isComplete
                self.discoveryFailureCount = report.failedLocationCount
                self.discoveryCheckedAt = Date()
                self.discoveryBusy = false
            case .failure:
                self.discoveryIsIncomplete = true
                self.discoveryFailureCount = 1
                self.discoveryCheckedAt = Date()
                self.discoveryBusy = false
            case .cancelled:
                break
            }
        }
    }

    func project(_ id: String) -> Project? { library.projects.first { $0.id == id } }

    @discardableResult func save() -> Bool {
        guard !locked else { return false }
        do { try library.save(to: libraryURL); return true }
        catch {
            locked = true
            watcher.stop()
            watching = false
            problem = tr("Cannot save local settings. Automation stopped. Check disk space and access.", "无法保存本地设置，已停止自动操作。请检查空间和权限。")
            return false
        }
    }

    func log(_ message: String, failed: Bool = false, backup: URL? = nil) {
        library.append(LogEntry(message, failed: failed, backup: backup))
        if failed { problem = message }
        save()
    }

    func notify(_ body: String, destination: SectionID = .transfers) {
        guard UserDefaults.standard.bool(forKey: "notifications"), Date().timeIntervalSince(lastNotification) > 30 else { return }
        lastNotification = Date()
        let content = UNMutableNotificationContent()
        content.title = "CloudOmit"
        content.body = body
        content.userInfo = ["destination": destination.rawValue]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    private func handleTransferReadings(_ readings: [TransferReading]) {
        let stalledReadings = readings.filter(\.stalled)
        let stalledIDs = Set(stalledReadings.map(transferNotificationKey))
        let newlyStalled = stalledIDs.subtracting(stalledTransferIDs)
        stalledTransferIDs = stalledIDs
        guard !newlyStalled.isEmpty else { return }
        if stalledReadings.contains(where: { reading in
            newlyStalled.contains(transferNotificationKey(reading))
                && reading.url?.lastPathComponent == ".DS_Store"
        }) {
            notify(tr(
                "A transfer may be stalled on .DS_Store. Click to view live transfers.",
                "传输可能卡在 .DS_Store，点击查看实时传输。"
            ))
        } else {
            notify(tr(
                "A transfer may have stalled. Click to view live transfers.",
                "有传输长时间没有进展，点击查看实时传输。"
            ))
        }
    }

    private func transferNotificationKey(_ reading: TransferReading) -> String {
        reading.id + "|" + (reading.url?.standardizedFileURL.path ?? "global")
    }

    func confirm(_ title: String, _ detail: String, _ action: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: tr("Cancel", "取消"))
        alert.addButton(withTitle: action)
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    func addProject(startingAt directory: URL? = nil) {
        guard !busy, !locked else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = tr("Inspect", "检查目录")
        panel.message = tr("Choose one iCloud Drive project. The first scan is read-only.", "选择 iCloud 云盘中的一个项目。首次扫描只读，不会排除任何目录。")
        if let directory {
            panel.directoryURL = directory
        }
        guard panel.runModal() == .OK, let url = panel.url?.standardizedFileURL else { return }
        do {
            try CloudSafety.validateRoot(url)
            let id = try CloudSafety.identity(url)
            guard !library.projects.contains(where: { $0.id == id || Containment.overlaps(url, $0.url) }) else {
                problem = tr("This project overlaps an existing root.", "该目录与已有项目重叠。")
                return
            }
            library.projects.append(Project(url: url, id: id))
            projectID = id
            page = .projects
            log(tr("Added project: ", "已添加项目：") + url.lastPathComponent)
            refreshWatch()
        } catch { problem = error.localizedDescription }
    }

    func remove(_ project: Project) {
        guard !busy, !locked, confirm(tr("Stop watching this project?", "停止监控此项目？"),
                                     project.url.path + "\n\n" + tr("Existing exclusions stay local. Restore them before removal if you want them to sync. Saved rules and exceptions for this project will be removed.", "不会自动恢复已排除的目录。如需同步请先恢复。此项目的规则和例外记录将被移除。"), tr("Remove", "移除")) else { return }
        library.clearFailures(projectID: project.id)
        library.projects.removeAll { $0.id == project.id }
        rows.removeAll { $0.projectID == project.id }
        projectID = library.projects.first?.id
        folderScope = nil
        log(tr("Stopped watching: ", "已停止监控：") + project.url.lastPathComponent)
        refreshWatch()
    }

    func updateProject(_ id: String, change: (inout Project) -> Void) {
        guard !locked, let index = library.projects.firstIndex(where: { $0.id == id }) else { return }
        change(&library.projects[index])
        requestProjectScan(id)
    }

    func removeSpecifiedFolder(_ key: String, projectID: String) {
        guard !locked else { return }
        library.removeSpecifiedFolder(key, from: projectID)
        requestProjectScan(projectID)
    }

    private func requestProjectScan(_ id: String) {
        ready.removeValue(forKey: id)
        changedProjects.insert(id)
        if save() { schedule() }
    }

    func toggleAutomatic(_ project: Project) {
        if !project.automatic {
            guard confirm(tr("Automatically exclude new caches?", "自动排除新建缓存？"),
                project.url.path + "\n\n" + tr("Only eligible new caches and safe repairs are automatic. An upload may already be in progress. Copies may disappear from iCloud and other devices. Existing or ambiguous folders require review.", "仅处理符合条件的新建缓存和安全的标记修复，可能中止正在进行的上传。云端与其他设备的副本可能被移除。已有或来源不明的目录仍需确认。"), tr("Enable", "启用")) else { return }
        }
        updateProject(project.id) { $0.automatic.toggle() }
    }

    func togglePause() {
        guard !locked else { return }
        library.paused.toggle()
        newPaths.removeAll()
        log(library.paused ? tr("Automation paused", "已暂停自动排除") : tr("Automation resumed", "已恢复自动排除"))
        if !library.paused { scan() }
    }

    func checkNow() {
        if watching { scan() } else { refreshWatch() }
    }

    private func refreshWatch() {
        watcher.stop()
        deferred?.cancel()
        changedProjects.removeAll()
        pendingFull = false
        delayStart = nil
        lastIncrementalScan = Date.distantPast
        eventBurst = 0
        hasPendingCreations = false
        monitor.stop()
        trackingGeneration = UUID()
        let generation = trackingGeneration
        ready.removeAll()
        newPaths.removeAll()
        changed.removeAll()
        watching = false
        watchedRootPaths = Set(library.projects.map { $0.url.path })
        guard !locked, !library.projects.isEmpty else { monitor.start(); return }
        do {
            try library.projects.forEach(ScanResult.checkRoot)
            let roots = library.projects.map(\.url)
            try watcher.start(roots: roots) { [weak self] paths, created, uncertain in
                Task { @MainActor in
                    guard let self, self.trackingGeneration == generation, !self.locked else { return }
                    self.receive(paths, created: created, uncertain: uncertain)
                }
            }
            watching = true
            monitor.start(projects: library.projects)
        } catch {
            monitor.start()
            log(error.localizedDescription, failed: true)
        }
        scan()
    }

    private func receive(_ paths: [URL], created: Set<URL>, uncertain: Bool) {
        guard watching else { return }
        if uncertain {
            pendingFull = true
            ready.removeAll()
            newPaths.removeAll()
            do { try library.projects.forEach(ScanResult.checkRoot) }
            catch {
                watcher.stop()
                monitor.stop()
                monitor.start()
                watching = false
                pendingFull = false
                deferred?.cancel()
                changed.removeAll()
                log(error.localizedDescription, failed: true)
                return
            }
        }
        let roots = library.projects
        // FolderWatcher already mapped each path to a watched root.
        let rootPaths = watchedRootPaths
        let visible = paths.filter { !rootPaths.contains($0.path) }
        let files = visible.suffix(80).filter { !$0.hasDirectoryPath }
        if !files.isEmpty && !uncertain { monitor.observe(files) }
        if pendingFull {
            schedule()
            return
        }
        if !library.paused {
            for url in created {
                guard !isStrictlyInsideExcludedRow(url) else { continue }
                hasPendingCreations = true
                guard let root = roots.first(where: { Containment.child(url, of: $0.url) }),
                      ready[root.id] != nil, root.automatic, !busy else { continue }
                newPaths.insert(url.standardizedFileURL.path)
            }
        }
        for url in visible {
            // Local-only rows cover their entire subtree. Only an event on the
            // row itself can matter (for example an external iCloud flag change).
            if isStrictlyInsideExcludedRow(url) { continue }
            if trackedPaths.contains(url.path) {
                changed.insert(url)
            } else if let parent = Self.trackedAncestor(of: url.path, in: trackedPaths) {
                changed.insert(URL(fileURLWithPath: parent, isDirectory: true))
            } else if created.contains(url) || newPaths.contains(url.path) || url.hasDirectoryPath {
                changed.insert(url)
            }
            if changed.count > 96 {
                changed = Set(Containment.outermost(Array(changed)))
                if changed.count > 96 { break }
            }
        }
        if changed.count > 96 {
            pendingFull = true
            newPaths.removeAll()
            changed.removeAll()
        }
        if pendingFull || !changed.isEmpty || !changedProjects.isEmpty { schedule() }
    }

    private func schedule() {
        deferred?.cancel()
        if delayStart == nil { delayStart = Date() }
        let now = Date()
        let debounce = now.timeIntervalSince(delayStart ?? now) > 12 ? 0.1 : 2.0
        var wait = pendingFull ? max(debounce, 45 - now.timeIntervalSince(previousSweep)) : debounce
        if !pendingFull && changedProjects.isEmpty && !hasPendingCreations && !changed.isEmpty {
            // Active rows that churn continuously back off to a bounded spacing.
            // New directories, rule changes, full rescans and explicit actions bypass this.
            let spacing = min(10.0, 2.0 * Double(max(1, eventBurst)))
            wait = max(wait, spacing - now.timeIntervalSince(lastIncrementalScan))
        }
        deferred = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            guard let self, !self.busy else { return }
            self.scan(full: self.pendingFull, eventDriven: true)
        }
    }

    private func finished() {
        busy = false
        scanning = false
        if let request = pendingReview {
            pendingReview = nil
            pendingAction = false
            resume(request)
            // If resuming became a no-op, background signals that arrived while
            // busy still need their follow-up scan.
            if !busy, pendingFull || !changed.isEmpty || !changedProjects.isEmpty { schedule() }
            return
        }
        if pendingFull || !changed.isEmpty || !changedProjects.isEmpty { schedule() }
    }

    private func enqueue(_ request: PendingReview) {
        guard pendingReview == nil else {
            problem = tr("Another review is already waiting. Please retry later.", "已有待处理的复核请求，请稍后重试。")
            return
        }
        pendingReview = request
        pendingAction = true
    }

    private func resume(_ request: PendingReview) {
        switch request {
        case .single(let url, let excluding):
            review(url: url, excluding: excluding)
        case .recheck(let url):
            recheck(url)
        case .selection(let ids, let excluding):
            let wanted = Set(ids)
            let current = rows.filter { wanted.contains($0.id) && $0.excluded != excluding }
            guard !current.isEmpty else {
                problem = tr("The selected folders already have the requested status or changed during the check. Review the list and try again.", "所选目录已处于目标状态，或在检查期间发生了变化。请核对列表后重试。")
                return
            }
            review(current)
        }
    }

    func recheck(_ url: URL) {
        guard !locked else { return }
        if busy {
            enqueue(.recheck(url: url))
            return
        }
        changed.insert(url)
        scan(full: pendingFull)
    }

    func scan(full: Bool = true, eventDriven: Bool = false) {
        guard !locked, !library.projects.isEmpty else { return }
        guard !busy else { pendingFull = pendingFull || full; return }
        busy = true
        scanning = true
        deferred?.cancel()
        delayStart = nil
        let scopes = full ? [] : Containment.outermost(Array(changed))
        let projectRescans = changedProjects
        changedProjects.removeAll()
        let creationEvents: Set<String> = full ? [] : newPaths
        let eventOnlyIncremental = eventDriven && !full && projectRescans.isEmpty
            && creationEvents.isEmpty && !hasPendingCreations
        if full {
            previousSweep = Date()
            lastIncrementalScan = Date.distantPast
            eventBurst = 0
        } else if eventOnlyIncremental {
            let now = Date()
            if now.timeIntervalSince(lastIncrementalScan) > 30 { eventBurst = 0 }
            eventBurst = min(eventBurst + 1, 5)
            lastIncrementalScan = now
        } else {
            lastIncrementalScan = Date.distantPast
            eventBurst = 0
        }
        changed.removeAll()
        newPaths.removeAll()
        hasPendingCreations = false
        pendingFull = false
        let projects = library.projects
        Task {
            defer { finished() }
            for project in projects {
                let entireProject = full || projectRescans.contains(project.id)
                let relevant = entireProject ? [] : scopes.filter { Containment.child($0, of: project.url) }
                if !entireProject && relevant.isEmpty { continue }
                do {
                    let result = try await Task.detached(priority: .utility) {
                        try ScanResult.inspect(project, under: relevant)
                    }.value
                    guard let index = library.projects.firstIndex(where: { $0.id == project.id }),
                          !changedProjects.contains(project.id) else { continue }
                    var scanned = result.rows
                    var updated = project
                    var actions: [FolderRecord] = []
                    for row in scanned {
                        var state = AutomationContext()
                        state.armed = project.automatic && !library.paused && watching && !pendingFull && result.issues == 0
                        state.baselineReady = ready[project.id] != nil || project.managed[row.key] == row.identity
                        state.eligible = row.eligible && !blockedAuto.contains(row.identity)
                        state.created = !entireProject && creationEvents.contains(row.url.path) && (row.birth ?? .distantPast) > (ready[project.id] ?? .distantFuture)
                        state.seenBefore = project.seen.contains(row.key) || project.knownIdentities.contains(row.identity)
                        state.exempt = project.exempts(row.key)
                        state.excluded = row.excluded
                        state.ownedID = project.managed[row.key]
                        state.currentID = row.identity
                        if [.exclude, .repair].contains(state.decision) { actions.append(row) }
                        updated.seen.insert(row.key)
                        updated.knownIdentities.insert(row.identity)
                    }
                    var needsSave = updated != project
                    if needsSave { library.projects[index] = updated }
                    if library.pruneMissingFailures(for: project.id) > 0 { needsSave = true }
                    for (key, reason) in result.specifiedFailures {
                        let url = project.url.appendingPathComponent(key, isDirectory: true)
                        if let previous = library.folderFailures[url.path],
                           previous.preflight != true || previous.message == reason { continue }
                        library.recordFailure(project: project, url: url, excluding: true, message: reason, preflight: true)
                        needsSave = true
                    }
                    for row in scanned {
                        guard let failure = library.failure(for: row) else { continue }
                        let passed = failure.preflight == true && result.specifiedFailures[row.key] == nil
                        guard passed || failure.excluding == row.excluded else { continue }
                        library.clearFailure(for: row)
                        needsSave = true
                    }
                    let covered = scanned.filter { $0.excluded && $0.rule.hasPrefix("/") }.map { $0.id + "/" }
                    let retained = rows.filter { row in
                        row.projectID != project.id || (!entireProject && !relevant.contains { Containment.overlaps(row.url, $0) }
                            && !covered.contains { row.id.hasPrefix($0) })
                    }
                    scanned.sort { Self.isOrderedBefore($0, $1) }
                    let merged = Self.mergeSorted(retained, scanned)
                    if merged != rows { rows = merged }
                    if result.issues > 0 {
                        ready.removeValue(forKey: project.id)
                        log(tr("Folders needing attention: ", "未能完整检查的目录：") + String(result.issues), failed: true)
                    }
                    if entireProject && result.issues == 0 && !pendingFull { ready[project.id] = Date() }
                    if needsSave && !save() { return }
                    for row in actions {
                        guard !library.paused, !locked, !pendingFull, !changedProjects.contains(project.id), watching else { break }
                        await perform(row, excluding: true, automatic: true)
                    }
                } catch {
                    ready.removeValue(forKey: project.id)
                    log(project.url.lastPathComponent + ": " + error.localizedDescription, failed: true)
                }
            }
            lastScan = Date()
        }
    }

    private static func isOrderedBefore(_ a: FolderRecord, _ b: FolderRecord) -> Bool {
        a.id.localizedStandardCompare(b.id) == .orderedAscending
    }

    private static func mergeSorted(_ first: [FolderRecord], _ second: [FolderRecord]) -> [FolderRecord] {
        guard !first.isEmpty else { return second }
        guard !second.isEmpty else { return first }
        var merged: [FolderRecord] = []
        merged.reserveCapacity(first.count + second.count)
        var i = 0, j = 0
        while i < first.count && j < second.count {
            if first[i].id.localizedStandardCompare(second[j].id) == .orderedDescending {
                merged.append(second[j])
                j += 1
            } else {
                merged.append(first[i])
                i += 1
            }
        }
        if i < first.count { merged.append(contentsOf: first[i...]) }
        if j < second.count { merged.append(contentsOf: second[j...]) }
        return merged
    }

    private func sortedInsertionIndex(for id: String, in rows: [FolderRecord]) -> Int {
        var low = 0, high = rows.count
        while low < high {
            let mid = (low + high) / 2
            if rows[mid].id.localizedStandardCompare(id) == .orderedDescending {
                high = mid
            } else {
                low = mid + 1
            }
        }
        return low
    }

    private func chooseDirectory(startingAt directory: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.directoryURL = directory
        panel.prompt = tr("Review folder", "检查文件夹")
        panel.message = tr("Select a folder inside a registered project.", "请选择已登记项目内的一个子目录。")
        return panel.runModal() == .OK ? panel.url?.standardizedFileURL : nil
    }

    func chooseFolderForExclusion() {
        guard !locked, !pendingAction,
              let url = chooseDirectory(startingAt: folderScope.flatMap(project)?.url ?? selected?.url) else { return }
        review(url: url, excluding: true)
    }

    func chooseSpecifiedFolder(projectID: String) {
        guard let project = project(projectID), let url = chooseDirectory(startingAt: project.url) else { return }
        addSpecifiedFolder(url, projectID: projectID)
    }

    func addSpecifiedFolder(_ url: URL, projectID: String) {
        let target = url.standardizedFileURL
        guard !locked, let project = project(projectID), let key = project.key(for: target) else {
            problem = tr("Choose a subfolder inside this project.", "请选择当前项目内的子目录。")
            return
        }
        guard project.specifiedFolders?.contains(key) != true else {
            problem = tr("This folder is already listed in Local folders.", "已指定该目录，可在「排除管理」中查看。")
            return
        }
        guard target.resolvingSymlinksInPath().path == target.path,
              (try? target.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            problem = tr("Select an existing folder without symbolic links.", "请选择已存在且不含符号链接的文件夹。")
            return
        }
        updateProject(projectID) { $0.specifiedFolders = ($0.specifiedFolders ?? []).union([key]) }
    }

    func review(url: URL, excluding: Bool) {
        showWindow?()
        guard !locked else { return }
        if busy {
            enqueue(.single(url: url, excluding: excluding))
            return
        }
        guard let project = library.projects.first(where: { Containment.child(url, of: $0.url) }),
              let key = project.key(for: url) else {
            page = .projects
            problem = tr("Select this folder’s iCloud parent project first. No changes were made.", "请先添加该目录所属的 iCloud 项目，未做更改。")
            return
        }
        busy = true
        Task {
            do {
                let row = try await Task.detached(priority: .userInitiated) { () throws -> FolderRecord in
                    try ScanResult.checkRoot(project)
                    guard url.resolvingSymlinksInPath().path == url.path else { throw CocoaError(.fileReadNoPermission) }
                    var hit: CacheHit?
                    if project.specifiedFolders?.contains(key) != true {
                        hit = try CacheScanner.candidate(url, project: project.url, enabled: project.rules, custom: project.custom)
                    }
                    if hit == nil { hit = try CacheScanner.specifiedFolder(url, project: project.url) }
                    guard let hit else { throw CloudSafetyError.permissionDenied(url) }
                    return try FolderRecord.read(url, project: project, hit: hit)
                }.value
                busy = false
                guard row.excluded == !excluding else {
                    if library.failure(for: row)?.excluding == excluding {
                        library.clearFailure(for: row)
                        save()
                    }
                    if row.excluded && row.rule.hasPrefix("/") && project.specifiedFolders?.contains(key) != true {
                        addSpecifiedFolder(url, projectID: project.id)
                    }
                    problem = tr("The folder already has the requested status.", "目录已处于目标状态。")
                    finished(); return
                }
                review([row])
            } catch {
                library.recordFailure(project: project, url: url, excluding: excluding, message: error.localizedDescription)
                log(key + ": " + error.localizedDescription, failed: true)
                finished()
            }
        }
    }

    func review(_ candidates: [FolderRecord]) {
        let entireFolders = candidates.filter { $0.rule.hasPrefix("/") }
        if !entireFolders.isEmpty && entireFolders.count != candidates.count {
            problem = tr("Review specified folders separately from caches.", "请将指定目录和缓存分开选择、分别确认。")
            return
        }
        let roots = Set(Containment.outermost(candidates.map(\.url)).map(\.path))
        let chosen = candidates.filter { roots.contains($0.id) }
        guard !locked, let first = chosen.first, chosen.allSatisfy({ $0.excluded == first.excluded }) else { return }
        let excluding = !first.excluded
        if busy {
            enqueue(.selection(ids: chosen.map(\.id), excluding: excluding))
            return
        }
        let action = excluding ? tr("Exclude from iCloud Sync", "排除 iCloud 同步") : tr("Restore iCloud Sync", "恢复同步")
        let risk = excluding ? tr("Local paths stay unchanged. Cloud copies may be removed from all other devices. Check for unique changes on those devices before continuing.", "本机路径不变。云端及其他设备上的副本可能被移除，请先确认其他设备没有独有修改。") : tr("Current local contents will rejoin iCloud, not restore historical versions. This path will be exempt from automatic exclusions.", "当前内容将重新加入 iCloud，不会找回历史版本。该路径将加入自动排除例外。")
        let policy = library.backup == .off ? tr("Backups are off.", "备份已关闭。") : tr("Each manual change gets a local backup.", "每次手动变更前将校验本地备份。")
        let paths = chosen.prefix(6).map { $0.url.path }.joined(separator: "\n") + (chosen.count > 6 ? "\n… +\(chosen.count - 6)" : "")
        busy = true
        let scope = entireFolders.isEmpty ? "" : tr("This applies to the entire folder, including source files and documents.\n", "此操作覆盖整个文件夹，包括源码和文档。\n")
        guard confirm(action + " (\(chosen.count))", paths + "\n\n" + scope + risk + "\n" + policy, action) else { finished(); return }
        for row in chosen where row.rule.hasPrefix("/") {
            guard let index = library.projects.firstIndex(where: { $0.id == row.projectID }) else { continue }
            let folders = library.projects[index].specifiedFolders ?? []
            if !folders.contains(row.key) {
                library.projects[index].specifiedFolders = folders.union([row.key])
                changedProjects.insert(row.projectID)
            }
        }
        if !entireFolders.isEmpty && !save() { finished(); return }
        Task {
            for row in chosen {
                guard !locked else { break }
                await perform(row, excluding: excluding, automatic: false)
            }
            finished()
        }
    }

    func perform(_ row: FolderRecord, excluding: Bool, automatic: Bool) async {
        guard let project = project(row.projectID), project.key(for: row.url) == row.key, !locked else { return }
        if automatic {
            guard excluding, watching, !library.paused, !pendingFull, project.automatic, row.eligible,
                  !project.exempts(row.key), !blockedAuto.contains(row.identity) else { return }
        }
        let mode = library.backup
        if !excluding, let index = library.projects.firstIndex(where: { $0.id == project.id }) {
            library.projects[index].exceptions.insert(row.key)
            guard save() else { return }
        }
        do {
            let copy = try await Task.detached(priority: .utility) {
                try ScanResult.checkRoot(project)
                if row.rule.hasPrefix("/") {
                    guard !automatic, project.specifiedFolders?.contains(row.key) == true,
                          let hit = try CacheScanner.specifiedFolder(row.url, project: project.url) else {
                        throw CocoaError(.fileReadNoPermission)
                    }
                    if let blocked = hit.blockedItem { throw CloudSafetyError.sensitiveContent(blocked) }
                } else if excluding {
                    guard let hit = try CacheScanner.candidate(row.url, project: project.url, enabled: project.rules, custom: project.custom),
                          !automatic || (hit.rule.enabledByDefault && !hit.rule.requiresConfirmation) else {
                        throw CocoaError(.fileReadNoPermission)
                    }
                }
                return try CloudSafety.change(root: project.url, target: row.url, identity: row.identity, excluding: excluding, automatic: automatic, backup: mode)
            }.value
            guard let index = library.projects.firstIndex(where: { $0.id == project.id }) else { return }
            library.projects[index].record(row.key, identity: row.identity, excluding: excluding)
            library.clearFailure(for: row)
            var updated = row
            updated.excluded = excluding
            updatingRowInPlace = true
            if let position = rowPositions[row.id], rows.indices.contains(position), rows[position].id == row.id {
                rows[position] = updated
            } else {
                let position = sortedInsertionIndex(for: row.id, in: rows)
                rows.insert(updated, at: position)
                trackedPaths.insert(row.id)
                rowPositions = Dictionary(rows.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
            }
            updatingRowInPlace = false
            changed.insert(row.url)
            let label = excluding ? tr("Excluded: ", "已排除：") : tr("Rejoined iCloud: ", "已重新加入同步：")
            log(label + row.key, backup: copy)
            if automatic { notify(tr("A cache is now local-only.", "已将一处缓存设为仅本机。"), destination: .exclusions) }
        } catch {
            if automatic { blockedAuto.insert(row.identity) }
            library.recordFailure(for: row, excluding: excluding, message: error.localizedDescription)
            log(row.key + ": " + error.localizedDescription, failed: true)
            if automatic { notify(tr("A folder needs review.", "有目录需要你确认。"), destination: .exclusions) }
        }
    }
}
