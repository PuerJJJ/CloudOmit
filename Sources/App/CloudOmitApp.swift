import SwiftUI
import AppKit
import CloudOmitCore
import FinderSync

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

@MainActor final class CloudDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let workspace = Workspace()
    private var window: NSWindow?
    private var queued: [(URL, Bool)] = []
    private var launched = false
    private lazy var bridge = FinderBridge { [weak self] url, excluding in
        guard let self else { return }
        if self.launched { self.workspace.review(url: url, excluding: excluding) }
        else if self.queued.isEmpty { self.queued.append((url, excluding)) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--render-preview") {
            PreviewExport.render()
            return
        }
        #endif
        workspace.showWindow = { [weak self] in self?.open() }
        bridge.register()
        workspace.start()
        launched = true
        if !queued.isEmpty {
            workspace.review(url: queued[0].0, excluding: queued[0].1)
            queued.removeAll()
        } else if workspace.library.projects.isEmpty || workspace.problem != nil {
            open()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.count == 1, let first = urls.first { bridge.handle(first) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        open()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if workspace.busy && !workspace.confirm(tr("Work in progress", "操作正在进行"), tr("A check or local copy may be incomplete. Quit anyway?", "检查或本地备份可能尚未完成。确定退出？"), tr("Quit", "退出")) { return .terminateCancel }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) { workspace.stop() }

    func open() {
        if window == nil {
            let controller = NSHostingController(rootView: ManagerView(workspace: workspace, monitor: workspace.monitor))
            let panel = NSWindow(contentViewController: controller)
            panel.title = "CloudOmit"
            panel.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            panel.toolbarStyle = .unified
            panel.isReleasedWhenClosed = false
            panel.setContentSize(NSSize(width: 998, height: 674))
            panel.contentMinSize = NSSize(width: 860, height: 556)
            panel.center()
            panel.setFrameAutosaveName("CloudOmitManager")
            panel.delegate = self
            window = panel
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}

extension View {
    @ViewBuilder func quietGlass(_ radius: CGFloat = 18) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

func theme(_ option: String) -> ColorScheme? { option == "dark" ? .dark : (option == "light" ? .light : nil) }

struct StatusLabel: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var monitor: TransferMonitor
    @AppStorage("menuMetric") private var metric = "icon"

    var body: some View {
        let global = monitor.readings.first { $0.url == nil }
        let issue = workspace.problem != nil || monitor.readings.contains { $0.stalled || $0.status == "error" }
        let symbol = issue ? "exclamationmark.icloud" : workspace.library.paused ? "pause.circle" : global.map { $0.uploading ? "icloud.and.arrow.up" : "icloud.and.arrow.down" } ?? "icloud"
        Image(systemName: symbol).accessibilityLabel("CloudOmit")
        if let global {
            if metric == "percent", global.total > 0, global.completed >= 0, global.completed <= global.total {
                Text((Double(global.completed) / Double(global.total)).formatted(.percent.precision(.fractionLength(0))))
            } else if metric == "speed", let speed = global.bytesPerSecond, speed.isFinite, speed > 0, speed < Double(Int64.max) {
                Text(sizeLabel(Int64(speed)) + "/s")
            } else if metric == "items", let count = global.itemCount { Text(count.formatted()) }
        }
    }
}

struct MenuPanel: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var monitor: TransferMonitor
    @AppStorage("language") private var language = "system"
    @AppStorage("appearance") private var appearance = "system"

    private func show(_ page: SectionID) {
        workspace.folderScope = nil
        workspace.page = page
        if NSApp.keyWindow?.level != .normal { NSApp.keyWindow?.orderOut(nil) }
        workspace.showWindow?()
    }

    var body: some View {
        let totals = workspace.totals
        let current = monitor.readings.filter { $0.url != nil && $0.status != "completed" }
        VStack(alignment: .leading, spacing: 14) {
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
        .padding(17).frame(width: 350).preferredColorScheme(theme(appearance)).id(language)
    }
}
