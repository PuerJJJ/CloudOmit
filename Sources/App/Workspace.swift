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
    @Published var library = Library()
    @Published var rows: [FolderRecord] = []
    @Published var page: SectionID = .overview
    @Published var projectID: String?
    @Published var folderScope: String?
    @Published var busy = false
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
    private var pendingFull = false
    private var blockedAuto: Set<String> = []
    private var deferred: Task<Void, Never>?
    private var delayStart: Date?
    private var previousSweep = Date.distantPast
    private var trackingGeneration = UUID()
    private var lastNotification = Date.distantPast
    private var pendingReview: (url: URL, excluding: Bool)?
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

    var selected: Project? { library.projects.first { $0.id == projectID } ?? library.projects.first }
    var excluded: [FolderRecord] { rows.filter(\.excluded) }
    var pending: [FolderRecord] {
        rows.filter { row in !row.excluded && project(row.projectID)?.exempts(row.key) == false }
    }
    var totals: (directories: Int, files: Int, bytes: Int64) {
        let local = excluded.sorted { $0.url.pathComponents.count < $1.url.pathComponents.count }
        var parents: Set<String> = []
        var files = 0, bytes: Int64 = 0
        for row in local {
            var ancestor = row.url.deletingLastPathComponent()
            while ancestor.pathComponents.count > 1 && !parents.contains(ancestor.path) {
                ancestor.deleteLastPathComponent()
            }
            guard !parents.contains(ancestor.path) else { continue }
            parents.insert(row.url.path)
            files += row.files
            bytes += row.bytes
        }
        return (local.count, files, bytes)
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
        changed.removeAll()
        pendingFull = false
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
        ready.removeValue(forKey: id)
        newPaths.removeAll()
        if save() { scan() }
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
        pendingFull = false
        delayStart = nil
        monitor.stop()
        trackingGeneration = UUID()
        let generation = trackingGeneration
        ready.removeAll()
        newPaths.removeAll()
        changed.removeAll()
        watching = false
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
        let visible = paths.filter { path in roots.contains { Containment.child(path, of: $0.url) } }
        let files = visible.suffix(80).filter { !$0.hasDirectoryPath }
        if !files.isEmpty && !uncertain { monitor.observe(files) }
        if !pendingFull && !library.paused {
            for url in created {
                guard let root = roots.first(where: { Containment.child(url, of: $0.url) }),
                      ready[root.id] != nil, root.automatic, !busy else { continue }
                newPaths.insert(url.standardizedFileURL.path)
            }
        }
        let tracked = Set(rows.map { $0.url.path })
        for url in visible where !pendingFull {
            var probe = url
            while probe.pathComponents.count > 1 && !tracked.contains(probe.path) { probe.deleteLastPathComponent() }
            if tracked.contains(probe.path) { changed.insert(probe) }
            else if created.contains(url) || newPaths.contains(url.path) || url.hasDirectoryPath { changed.insert(url) }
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
        if pendingFull || !changed.isEmpty { schedule() }
    }

    private func schedule() {
        deferred?.cancel()
        if delayStart == nil { delayStart = Date() }
        let debounce = Date().timeIntervalSince(delayStart ?? Date()) > 12 ? 0.1 : 2.0
        let wait = pendingFull ? max(debounce, 45 - Date().timeIntervalSince(previousSweep)) : debounce
        deferred = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            guard let self, !self.busy else { return }
            self.scan(full: self.pendingFull)
        }
    }

    private func finished() {
        busy = false
        if let request = pendingReview {
            pendingReview = nil
            review(url: request.url, excluding: request.excluding)
            return
        }
        if pendingFull || !changed.isEmpty { schedule() }
    }

    func scan(full: Bool = true) {
        guard !locked, !library.projects.isEmpty else { return }
        guard !busy else { pendingFull = pendingFull || full; return }
        busy = true
        deferred?.cancel()
        delayStart = nil
        if full { previousSweep = Date() }
        let scopes = full ? [] : Containment.outermost(Array(changed))
        let creationEvents: Set<String> = full ? [] : newPaths
        changed.removeAll()
        newPaths.removeAll()
        pendingFull = false
        let projects = library.projects
        Task {
            defer { finished() }
            for project in projects {
                let relevant = scopes.filter { Containment.child($0, of: project.url) }
                if !full && relevant.isEmpty { continue }
                do {
                    let result = try await Task.detached(priority: .utility) {
                        try ScanResult.inspect(project, under: relevant)
                    }.value
                    guard let index = library.projects.firstIndex(where: { $0.id == project.id }) else { continue }
                    let scanned = result.rows
                    var actions: [FolderRecord] = []
                    for row in scanned {
                        var state = AutomationContext()
                        state.armed = project.automatic && !library.paused && watching && !pendingFull && result.issues == 0
                        state.baselineReady = ready[project.id] != nil || project.managed[row.key] == row.identity
                        state.eligible = row.eligible && !blockedAuto.contains(row.identity)
                        state.created = creationEvents.contains(row.url.path) && (row.birth ?? .distantPast) > (ready[project.id] ?? .distantFuture)
                        state.seenBefore = project.seen.contains(row.key) || project.knownIdentities.contains(row.identity)
                        state.exempt = project.exempts(row.key)
                        state.excluded = row.excluded
                        state.ownedID = project.managed[row.key]
                        state.currentID = row.identity
                        if [.exclude, .repair].contains(state.decision) { actions.append(row) }
                        library.projects[index].seen.insert(row.key)
                        library.projects[index].knownIdentities.insert(row.identity)
                    }
                    rows.removeAll { row in
                        row.projectID == project.id && (full || relevant.contains { Containment.overlaps(row.url, $0) })
                    }
                    rows.append(contentsOf: scanned)
                    if result.issues > 0 {
                        ready.removeValue(forKey: project.id)
                        log(tr("Folders needing attention: ", "未能完整检查的目录：") + String(result.issues), failed: true)
                    }
                    if full && result.issues == 0 && !pendingFull { ready[project.id] = Date() }
                    guard save() else { return }
                    for row in actions {
                        guard !library.paused, !locked, !pendingFull, watching else { break }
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

    func review(url: URL, excluding: Bool) {
        showWindow?()
        guard !locked else { return }
        if busy {
            if pendingReview == nil { pendingReview = (url, excluding) }
            else { problem = tr("Another review is already waiting. Please retry later.", "已有待处理的复核请求，请稍后重试。") }
            return
        }
        guard let project = library.projects.first(where: { Containment.child(url, of: $0.url) }) else {
            page = .projects
            problem = tr("Select this folder’s iCloud parent project first. No changes were made.", "请先添加该目录所属的 iCloud 项目，未做更改。")
            return
        }
        busy = true
        Task {
            do {
                let row = try await Task.detached(priority: .userInitiated) { () throws -> FolderRecord? in
                    try ScanResult.checkRoot(project)
                    guard url.resolvingSymlinksInPath().path == url.path else { throw CocoaError(.fileReadNoPermission) }
                    let hit = try CacheScanner.candidate(url, project: project.url, enabled: project.rules, custom: project.custom)
                    guard !excluding || hit != nil else { return nil }
                    return try FolderRecord.read(url, project: project, hit: hit)
                }.value
                guard let row else {
                    problem = tr("Exclusion requires a folder matching an enabled cache rule. No changes were made.", "只可排除符合当前缓存规则的目录，未做更改。")
                    finished(); return
                }
                busy = false
                guard row.excluded == !excluding else {
                    problem = tr("The folder already has the requested status.", "目录已处于目标状态。")
                    finished(); return
                }
                review([row])
            } catch { problem = error.localizedDescription; finished() }
        }
    }

    func review(_ candidates: [FolderRecord]) {
        let roots = Set(Containment.outermost(candidates.map(\.url)).map(\.path))
        let chosen = candidates.filter { roots.contains($0.id) }
        guard !busy, !locked, let first = chosen.first, chosen.allSatisfy({ $0.excluded == first.excluded }) else { return }
        let excluding = !first.excluded
        let action = excluding ? tr("Exclude from iCloud Sync", "排除 iCloud 同步") : tr("Restore iCloud Sync", "恢复同步")
        let risk = excluding ? tr("Local paths stay unchanged. Cloud copies may be removed from all other devices. Check for unique changes on those devices before continuing.", "本机路径不变。云端及其他设备上的副本可能被移除，请先确认其他设备没有独有修改。") : tr("Current local contents will rejoin iCloud, not restore historical versions. This path will be exempt from automatic exclusions.", "当前内容将重新加入 iCloud，不会找回历史版本。该路径将加入自动排除例外。")
        let policy = library.backup == .off ? tr("Backups are off.", "备份已关闭。") : tr("Each manual change gets a local backup.", "每次手动变更前将校验本地备份。")
        let paths = chosen.prefix(6).map { $0.url.path }.joined(separator: "\n") + (chosen.count > 6 ? "\n… +\(chosen.count - 6)" : "")
        busy = true
        guard confirm(action + " (\(chosen.count))", paths + "\n\n" + risk + "\n" + policy, action) else { finished(); return }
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
                if excluding {
                    guard let hit = try CacheScanner.candidate(row.url, project: project.url, enabled: project.rules, custom: project.custom),
                          !automatic || (hit.rule.enabledByDefault && !hit.rule.requiresConfirmation) else {
                        throw CocoaError(.fileReadNoPermission)
                    }
                }
                return try CloudSafety.change(root: project.url, target: row.url, identity: row.identity, excluding: excluding, automatic: automatic, backup: mode)
            }.value
            guard let index = library.projects.firstIndex(where: { $0.id == project.id }) else { return }
            library.projects[index].record(row.key, identity: row.identity, excluding: excluding)
            var updated = row
            updated.excluded = excluding
            rows.removeAll { $0.id == row.id }
            rows.append(updated)
            changed.insert(row.url)
            let label = excluding ? tr("Excluded: ", "已排除：") : tr("Rejoined iCloud: ", "已重新加入同步：")
            log(label + row.key, backup: copy)
            if automatic { notify(tr("A cache is now local-only.", "已将一处缓存设为仅本机。"), destination: .exclusions) }
        } catch {
            if automatic { blockedAuto.insert(row.identity) }
            log(row.key + ": " + error.localizedDescription, failed: true)
            if automatic { notify(tr("A folder needs review.", "有目录需要你确认。"), destination: .exclusions) }
        }
    }
}
