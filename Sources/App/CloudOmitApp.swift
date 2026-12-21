import AppKit
import CloudOmitCore
import Combine
import FinderSync
import SwiftUI
import UserNotifications

@main struct CloudOmitApp: App {
    @NSApplicationDelegateAdaptor(CloudDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(workspace: delegate.workspace, monitor: delegate.workspace.monitor)
        } label: {
            StatusLabel(workspace: delegate.workspace, monitor: delegate.workspace.monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor final class CloudDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    private static let safetyNoticeKey = "safetyNoticeAccepted.v1"
    private static let menuBarMigrationKey = "menuMetricCombinedDefault.v1"

    let workspace = Workspace()
    private var window: NSWindow?
    private var consentWindow: NSWindow?
    private var queued: [(URL, Bool)] = []
    private var launched = false
    private lazy var bridge = FinderBridge { [weak self] url, excluding in
        guard let self else { return }
        if self.launched { self.workspace.review(url: url, excluding: excluding) }
        else if self.queued.isEmpty { self.queued.append((url, excluding)) }
    }

    private var hasAcceptedSafetyNotice: Bool {
        UserDefaults.standard.bool(forKey: Self.safetyNoticeKey)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--render-preview") {
            PreviewExport.render()
            return
        }
        #endif
        UNUserNotificationCenter.current().delegate = self
        migrateMenuBarPreferenceIfNeeded()
        workspace.showWindow = { [weak self] in self?.presentMainInterface() }
        bridge.register()
        if hasAcceptedSafetyNotice {
            startWorkspace()
        } else {
            workspace.requireSafetyConsent()
            presentConsentWindow()
        }
    }

    private func migrateMenuBarPreferenceIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.menuBarMigrationKey) else { return }
        if let current = defaults.string(forKey: "menuMetric"), current != "icon" {
            defaults.set(true, forKey: Self.menuBarMigrationKey)
            return
        }
        defaults.set("combined", forKey: "menuMetric")
        defaults.set(true, forKey: Self.menuBarMigrationKey)
    }

    private func startWorkspace() {
        guard !launched else {
            open()
            return
        }
        workspace.grantSafetyConsent()
        workspace.start()
        launched = true
        if !queued.isEmpty {
            workspace.review(url: queued[0].0, excluding: queued[0].1)
            queued.removeAll()
        } else if workspace.library.projects.isEmpty || workspace.problem != nil {
            open()
        }
    }

    private func presentMainInterface() {
        if workspace.safetyConsentPending {
            presentConsentWindow()
        } else {
            open()
        }
    }

    private func presentConsentWindow() {
        if consentWindow == nil {
            let view = SafetyConsentView(
                onAccept: { [weak self] in self?.acceptSafetyNotice() },
                onQuit: { NSApp.terminate(nil) }
            )
            let controller = NSHostingController(rootView: view)
            let panel = NSWindow(contentViewController: controller)
            panel.title = "CloudOmit Safety Notice"
            panel.styleMask = [.titled, .fullSizeContentView]
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.titlebarSeparatorStyle = .none
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.isMovableByWindowBackground = true
            panel.isReleasedWhenClosed = false
            panel.setContentSize(NSSize(width: 680, height: 620))
            panel.delegate = self
            panel.standardWindowButton(.closeButton)?.isHidden = true
            panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
            panel.standardWindowButton(.zoomButton)?.isHidden = true
            consentWindow = panel
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let consentWindow {
            centerOnPreferredScreen(consentWindow)
            consentWindow.makeKeyAndOrderFront(nil)
        }
    }

    private func acceptSafetyNotice() {
        UserDefaults.standard.set(true, forKey: Self.safetyNoticeKey)
        consentWindow?.orderOut(nil)
        consentWindow = nil
        startWorkspace()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.count == 1, let first = urls.first { bridge.handle(first) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presentMainInterface()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if workspace.busy && !workspace.confirm(tr("Work in progress", "操作正在进行"), tr("A check or local copy may be incomplete. Quit anyway?", "检查或本地备份可能尚未完成。确定退出？"), tr("Quit", "退出")) { return .terminateCancel }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) { workspace.stop() }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let rawDestination = response.notification.request.content.userInfo["destination"] as? String
        let destination = rawDestination.flatMap { SectionID(rawValue: $0) } ?? .transfers
        Task { @MainActor [weak self] in
            guard let self else {
                completionHandler()
                return
            }
            self.present(destination)
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    private func present(_ destination: SectionID) {
        guard !workspace.safetyConsentPending else {
            presentConsentWindow()
            return
        }
        if workspace.folderScope != nil { workspace.folderScope = nil }
        if workspace.page != destination { workspace.page = destination }
        open()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender !== consentWindow
    }

    func open() {
        guard !workspace.safetyConsentPending else {
            presentConsentWindow()
            return
        }
        if window == nil {
            let controller = NSHostingController(rootView: ManagerView(workspace: workspace, monitor: workspace.monitor))
            let panel = NSWindow(contentViewController: controller)
            panel.title = "CloudOmit"
            panel.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.titlebarSeparatorStyle = .none
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.isReleasedWhenClosed = false
            panel.setContentSize(NSSize(width: 1010, height: 660))
            panel.contentMinSize = NSSize(width: 860, height: 560)
            panel.setFrameAutosaveName("CloudOmitManager")
            centerOnPreferredScreen(panel)
            panel.delegate = self
            window = panel
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func centerOnPreferredScreen(_ panel: NSWindow) {
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { $0.frame.origin == .zero }) ?? screens.first else {
            panel.center()
            return
        }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        ))
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === window {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

func theme(_ option: String) -> ColorScheme? {
    option == "dark" ? .dark : (option == "light" ? .light : nil)
}

private enum MenuBarSymbol: Equatable {
    case pendingConsent, issue, paused, uploading, downloading, bothDirections, uploadedComplete, completed, waiting, idle

    var symbol: String {
        switch self {
        case .pendingConsent: return "exclamationmark.shield.fill"
        case .issue: return "exclamationmark.icloud"
        case .paused: return "pause.circle"
        case .uploading: return "icloud.and.arrow.up"
        case .downloading: return "icloud.and.arrow.down"
        case .bothDirections: return "arrow.up.arrow.down.circle.fill"
        case .uploadedComplete: return "checkmark.icloud.fill"
        case .completed: return "checkmark.circle.fill"
        case .waiting: return "clock"
        case .idle: return "icloud"
        }
    }
}

@MainActor private enum MenuBarPresentation {
    static func symbol(workspace: Workspace, monitor: TransferMonitor) -> MenuBarSymbol {
        if workspace.safetyConsentPending { return .pendingConsent }
        if workspace.problem != nil || monitor.readings.contains(where: { $0.stalled || $0.status == "error" }) { return .issue }
        if workspace.library.paused { return .paused }
        let global = monitor.readings.filter { $0.url == nil }
        let active = global.filter { $0.status == "active" && !$0.stalled }
        let activeUpload = active.contains { $0.uploading }
        let activeDownload = active.contains { !$0.uploading }
        if activeUpload && activeDownload { return .bothDirections }
        if activeUpload { return .uploading }
        if activeDownload { return .downloading }
        if global.contains(where: { $0.status == "completed" && $0.uploading }) { return .uploadedComplete }
        if global.contains(where: { $0.status == "completed" }) { return .completed }
        if global.contains(where: { $0.status == "waiting" }) { return .waiting }
        return .idle
    }

    static func speedLabel(_ speed: Double) -> String {
        let bounded = min(speed, Double(Int64.max / 2))
        return sizeLabel(Int64(bounded.rounded())) + "/s"
    }

    static func speedParts(_ summary: TransferMenuSummary) -> [String] {
        var parts: [String] = []
        if let download = summary.downloadBytesPerSecond {
            parts.append("↓" + speedLabel(download))
        }
        if let upload = summary.uploadBytesPerSecond {
            parts.append("↑" + speedLabel(upload))
        }
        if parts.isEmpty {
            if summary.isUploading && summary.isDownloading {
                parts.append("↑↓ —")
            } else if summary.isUploading {
                parts.append("↑ —")
            } else if summary.isDownloading {
                parts.append("↓ —")
            }
        }
        return parts
    }

    static func combinedText(_ summary: TransferMenuSummary) -> String {
        var parts = speedParts(summary)
        if let progress = summary.progressFraction {
            parts.append("\(Int((progress * 100).rounded()))%")
        }
        if let count = summary.itemCount {
            parts.append(count.formatted())
        }
        return parts.joined(separator: " · ")
    }

    static func text(metric: String, summary: TransferMenuSummary?) -> String? {
        guard let summary else { return nil }
        switch metric {
        case "combined":
            return combinedText(summary)
        case "percent":
            guard let progress = summary.progressFraction else { return nil }
            return "\(Int((progress * 100).rounded()))%"
        case "speed":
            let parts = speedParts(summary).filter { $0 != "↑ —" && $0 != "↓ —" && $0 != "↑↓ —" }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        case "items":
            return summary.itemCount?.formatted()
        default:
            return nil
        }
    }
}

private struct StatusLabelPresentation: Equatable {
    var symbol: MenuBarSymbol
    var text: String?
}

@MainActor private final class StatusLabelModel: ObservableObject {
    @Published private(set) var presentation: StatusLabelPresentation

    private static let minimumUpdateInterval: TimeInterval = 1

    private let workspace: Workspace
    private let monitor: TransferMonitor
    private var storedMetric: String
    private var previewMetric: String?
    private var lastPublishTime: TimeInterval
    private var pendingPresentation: StatusLabelPresentation?
    private var flushTask: Task<Void, Never>?
    private var refreshScheduled = false
    private var cancellables: Set<AnyCancellable> = []

    init(workspace: Workspace, monitor: TransferMonitor, previewMetric: String?) {
        let metric = UserDefaults.standard.string(forKey: "menuMetric") ?? "combined"
        self.workspace = workspace
        self.monitor = monitor
        self.storedMetric = metric
        self.previewMetric = previewMetric
        self.presentation = Self.makePresentation(
            workspace: workspace,
            monitor: monitor,
            metric: previewMetric ?? metric
        )
        self.lastPublishTime = ProcessInfo.processInfo.systemUptime
        observe()
    }

    func update(previewMetric: String?, metric: String) {
        guard previewMetric != self.previewMetric || metric != storedMetric else { return }
        self.previewMetric = previewMetric
        self.storedMetric = metric
        refresh(immediate: true)
    }

    private func observe() {
        workspace.$safetyConsentPending
            .map { _ in () }
            .merge(with: workspace.$problem.map { _ in () })
            .merge(with: workspace.$library.map(\.paused).removeDuplicates().map { _ in () })
            .sink { [weak self] _ in
                Task { @MainActor in self?.scheduleRefresh() }
            }
            .store(in: &cancellables)
        monitor.$readings
            .sink { [weak self] _ in
                Task { @MainActor in self?.scheduleRefresh() }
            }
            .store(in: &cancellables)
    }

    private func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.refreshScheduled = false
            self.refresh(immediate: false)
        }
    }

    private func refresh(immediate: Bool) {
        let metric = previewMetric ?? storedMetric
        submit(Self.makePresentation(workspace: workspace, monitor: monitor, metric: metric), immediate: immediate)
    }

    private static func makePresentation(
        workspace: Workspace,
        monitor: TransferMonitor,
        metric: String
    ) -> StatusLabelPresentation {
        let symbol = MenuBarPresentation.symbol(workspace: workspace, monitor: monitor)
        let text = workspace.safetyConsentPending
            ? nil
            : MenuBarPresentation.text(metric: metric, summary: TransferMenuSummary(readings: monitor.readings))
        return StatusLabelPresentation(symbol: symbol, text: text)
    }

    private func submit(_ next: StatusLabelPresentation, immediate: Bool) {
        guard next != presentation else {
            pendingPresentation = nil
            cancelFlush()
            return
        }
        if immediate || next.symbol != presentation.symbol {
            publish(next)
            return
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - lastPublishTime
        if elapsed >= Self.minimumUpdateInterval {
            publish(next)
            return
        }
        pendingPresentation = next
        guard flushTask == nil else { return }
        let delay = max(0, Self.minimumUpdateInterval - elapsed)
        let nanoseconds = UInt64(delay * 1_000_000_000)
        flushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            self?.flushPending()
        }
    }

    private func publish(_ next: StatusLabelPresentation) {
        cancelFlush()
        pendingPresentation = nil
        lastPublishTime = ProcessInfo.processInfo.systemUptime
        if next != presentation {
            presentation = next
        }
    }

    private func flushPending() {
        flushTask = nil
        guard let next = pendingPresentation else { return }
        pendingPresentation = nil
        guard next != presentation else { return }
        presentation = next
        lastPublishTime = ProcessInfo.processInfo.systemUptime
    }

    private func cancelFlush() {
        flushTask?.cancel()
        flushTask = nil
    }
}

@MainActor struct StatusLabel: View {
    @StateObject private var model: StatusLabelModel
    var previewMetric: String? = nil
    @AppStorage("menuMetric") private var metric = "combined"

    init(workspace: Workspace, monitor: TransferMonitor, previewMetric: String? = nil) {
        self.previewMetric = previewMetric
        _model = StateObject(wrappedValue: StatusLabelModel(
            workspace: workspace,
            monitor: monitor,
            previewMetric: previewMetric
        ))
    }

    var body: some View {
        let presentation = model.presentation
        HStack(spacing: 4) {
            Image(systemName: presentation.symbol.symbol)
                .font(.system(size: 12.5, weight: .medium))
            if let metricText = presentation.text {
                Text(metricText)
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(presentation: presentation.symbol, metricText: presentation.text))
        .help(tr(
            "CloudOmit · ↑ upload, ↓ download · percentage · batch items (not remaining). A quiet menu bar does not prove sync is complete.",
            "CloudOmit · ↑ 上传，↓ 下载 · 百分比 · 批次总项数（不是剩余数量）。菜单栏没有变化不代表同步已经完成。"
        ))
        .onAppear { model.update(previewMetric: previewMetric, metric: metric) }
        .onChange(of: metric) { _, newValue in model.update(previewMetric: previewMetric, metric: newValue) }
        .onChange(of: previewMetric) { _, newValue in model.update(previewMetric: newValue, metric: metric) }
    }

    private func accessibilityText(presentation: MenuBarSymbol, metricText: String?) -> String {
        let state: String
        switch presentation {
        case .pendingConsent: state = tr("Safety notice needs confirmation", "需要确认安全提示")
        case .issue: state = tr("Transfer needs attention", "传输需要关注")
        case .paused: state = tr("Rules paused", "自动排除已暂停")
        case .uploading: state = tr("Uploading", "正在上传")
        case .downloading: state = tr("Downloading", "正在下载")
        case .bothDirections: state = tr("Uploading and downloading", "正在上传和下载")
        case .uploadedComplete: state = tr("Upload finished", "上传完成")
        case .completed: state = tr("Transfer finished", "传输结束")
        case .waiting: state = tr("Waiting for iCloud", "等待 iCloud")
        case .idle: state = tr("No transfer activity reported", "暂无传输活动")
        }
        return metricText.map { "CloudOmit, \(state), \($0)" } ?? "CloudOmit, \(state)"
    }
}

struct MenuPanel: View {
    let workspace: Workspace
    let monitor: TransferMonitor
    @AppStorage("language") private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    @State private var isVisible = false

    init(workspace: Workspace, monitor: TransferMonitor) {
        self.workspace = workspace
        self.monitor = monitor
    }

    var body: some View {
        ZStack {
            if isVisible {
                MenuPanelContent(workspace: workspace, monitor: monitor)
                    .id(language)
            }
        }
        .padding(17)
        .frame(width: 350)
        .preferredColorScheme(theme(appearance))
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }
}

@MainActor private struct MenuPanelContent: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var monitor: TransferMonitor

    private func show(_ page: SectionID) {
        if workspace.folderScope != nil { workspace.folderScope = nil }
        if workspace.page != page { workspace.page = page }
        if NSApp.keyWindow?.level != .normal { NSApp.keyWindow?.orderOut(nil) }
        workspace.showWindow?()
    }

    var body: some View {
        Group {
            if workspace.safetyConsentPending {
                consentContent
            } else {
                standardContent
            }
        }
    }

    private var consentContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("CloudOmit").font(.headline)
                    Text(tr("Read before using", "使用前请先阅读安全提示"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .buttonStyle(.borderless)
                    .help(tr("Quit CloudOmit", "退出 CloudOmit"))
            }
            Text(tr(
                "CloudOmit can exclude folders from iCloud sync. iCloud may remove cloud and other-device copies, and restore cannot bring back history. It is not a good fit if you are unsure which folders can be rebuilt.",
                "CloudOmit 可以把目录排除在 iCloud 同步之外。iCloud 可能移除云端和其他设备上的副本，恢复也无法找回历史版本。如果你不确定哪些目录可以重建，请不要使用。"
            ))
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            Button(tr("Read the safety notice…", "查看安全提示…")) { workspace.showWindow?() }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(tr("Nothing is monitored or changed until you accept the notice.", "确认提示前，不会开始监控或改动任何目录。"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var standardContent: some View {
        let totals = workspace.totals
        let current = monitor.readings.filter { $0.url != nil && $0.status != "completed" }
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text("CloudOmit").font(.headline)
                Spacer()
                Button { show(.settings) } label: { Image(systemName: "gearshape") }
                    .help(tr("Settings", "设置"))
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .help(tr("Quit CloudOmit", "退出 CloudOmit"))
            }.buttonStyle(.borderless)
            TransferSummary(readings: monitor.readings, compact: true)
            if !current.isEmpty {
                ForEach(current.prefix(3)) { reading in FileTransferRow(reading: reading) }
                Button(tr("All transfers", "查看全部传输")) { show(.transfers) }.buttonStyle(.link)
            }
            Divider()
            HStack {
                Label(tr("Local only", "仅本机"), systemImage: "internaldrive")
                Spacer()
                Text("\(totals.directories)" + tr(" folders · ", " 个目录 · ") + sizeLabel(totals.bytes)).monospacedDigit()
            }
            if workspace.problem != nil || workspace.pending.count > 0 {
                Button { show(workspace.problem == nil ? .exclusions : .history) } label: {
                    Label(workspace.problem == nil ? tr("Review folders", "检查待确认目录") + " (\(workspace.pending.count))" : tr("Check recent activity", "查看最近的异常"), systemImage: "exclamationmark.circle")
                }.buttonStyle(.link)
            }
            HStack {
                Button { workspace.togglePause() } label: {
                    Label(workspace.library.paused ? tr("Resume rules", "恢复自动排除") : tr("Pause rules", "暂停自动排除"), systemImage: workspace.library.paused ? "play.fill" : "pause.fill")
                }.disabled(workspace.locked)
                Spacer()
                Button(tr("Manage", "管理中心")) { show(.overview) }.buttonStyle(.borderedProminent)
            }
        }
    }
}
