#if DEBUG
import AppKit
import CloudOmitCore
import SwiftUI

@MainActor enum PreviewExport {
    static func render() {
        guard let destination = ProcessInfo.processInfo.environment["CLOUDOMIT_PREVIEW"] else { exit(2) }
        let folder = URL(fileURLWithPath: destination, isDirectory: true)
        UserDefaults.standard.set("combined", forKey: "menuMetric")
        var sample = Project(url: URL(fileURLWithPath: "/Examples/Studio", isDirectory: true), id: "sample")
        sample.specifiedFolders = ["Lab/SourceArchive"]
        let demo = Workspace(discoveryEnabled: false)
        demo.library.projects = [sample]
        demo.projectID = sample.id
        demo.usePreviewStatus()
        demo.loadPreviewDiscovery()
        demo.rows = [
            .sample(project: sample, path: "Web/node_modules", count: 12491, size: 297642941, excluded: true),
            .sample(project: sample, path: "Mobile/DerivedData", count: 3100, size: 1931890938, excluded: true),
            .sample(project: sample, path: "Tools/__pycache__", count: 65, size: 192811, excluded: true),
            .sample(project: sample, path: "Lab/.pytest_cache", count: 17, size: 397545, excluded: false),
            .sample(project: sample, path: "Services/web/node_modules", count: 4200, size: 122764122, excluded: false),
            .sample(project: sample, path: "Lab/SourceArchive", count: 312, size: 214532288, excluded: false, rule: "/Lab/SourceArchive")
        ]
        for path in ["Lab/.pytest_cache", "Lab/SourceArchive"] {
            demo.library.recordFailure(
                project: sample,
                url: sample.url.appendingPathComponent(path, isDirectory: true),
                excluding: true,
                message: tr("Contains a cloud-only placeholder that is not downloaded: ", "包含尚未下载到本机的云端占位项目：") + "/Examples/Studio/\(path)/.placeholder",
                preflight: true
            )
        }
        let monitor = TransferMonitor(readings: [
            TransferReading(id: "drive", url: nil, uploading: true, completed: 183447201, total: 254109127, itemCount: 162, bytesPerSecond: 2215000, stalled: false, status: "active"),
            TransferReading(id: "note", url: sample.url.appendingPathComponent("Concept.pdf"), uploading: true, completed: 8200000, total: 10000000, itemCount: nil, bytesPerSecond: 1940000, stalled: false, status: "active"),
            TransferReading(id: "mockup", url: sample.url.appendingPathComponent("Workspace.png"), uploading: true, completed: 233000, total: 700000, itemCount: nil, bytesPerSecond: 275000, stalled: false, status: "active")
        ])
        let manager = NSHostingController(rootView: ManagerView(workspace: demo, monitor: monitor, previewDesktop: true).allowsHitTesting(false))
        let window = NSWindow(contentViewController: manager)
        configure(window, width: 1010, height: 660, origin: NSPoint(x: -4200, y: 40))
        Task {
            do {
                let pages: [SectionID] = [.overview, .transfers, .projects, .exclusions, .rules, .settings]
                for page in pages {
                    demo.page = page
                    try await Task.sleep(for: .milliseconds(550))
                    try capture(window, in: folder, label: page.rawValue)
                }
                if ProcessInfo.processInfo.environment["CLOUDOMIT_PREVIEW_NARROW"] == "1" {
                    demo.page = .exclusions
                    window.setContentSize(NSSize(width: 860, height: 600))
                    try await Task.sleep(for: .milliseconds(550))
                    try capture(window, in: folder, label: "exclusions-narrow")
                    window.setContentSize(NSSize(width: 1010, height: 660))
                }
                demo.page = .rules
                try await Task.sleep(for: .milliseconds(400))
                if let scrollView = longestScrollView(in: window.contentView) {
                    let documentHeight = scrollView.documentView?.frame.height ?? 0
                    let visibleHeight = scrollView.contentView.bounds.height
                    print("RULES_SCROLL", documentHeight, visibleHeight)
                    if documentHeight > visibleHeight {
                        scrollView.contentView.scroll(to: NSPoint(x: 0, y: documentHeight - visibleHeight))
                        scrollView.reflectScrolledClipView(scrollView.contentView)
                        try await Task.sleep(for: .milliseconds(350))
                        try capture(window, in: folder, label: "rules-bottom")
                    }
                }
                let consent = NSWindow(contentViewController: NSHostingController(rootView: SafetyConsentView(onAccept: {}, onQuit: {}, previewDesktop: true, initiallyAcknowledged: true).allowsHitTesting(false)))
                configure(consent, width: 680, height: 620, origin: NSPoint(x: -3600, y: 80))
                try await Task.sleep(for: .milliseconds(550))
                try capture(consent, in: folder, label: "consent")
                consent.orderOut(nil)

                let panel = NSWindow(contentViewController: NSHostingController(rootView: MenuPanel(workspace: demo, monitor: monitor).allowsHitTesting(false)))
                panel.styleMask = [.borderless]
                panel.isOpaque = true
                panel.backgroundColor = .windowBackgroundColor
                panel.setFrameOrigin(NSPoint(x: -3000, y: 0))
                panel.orderFrontRegardless()
                try await Task.sleep(for: .milliseconds(450))
                try capture(panel, in: folder, label: "menu")
                panel.orderOut(nil)

                let status = NSWindow(contentViewController: NSHostingController(rootView: MenuBarPreview(workspace: demo, monitor: monitor).allowsHitTesting(false)))
                status.styleMask = [.borderless]
                status.isOpaque = false
                status.backgroundColor = .clear
                status.setContentSize(NSSize(width: 360, height: 42))
                status.setFrameOrigin(NSPoint(x: -2600, y: 180))
                status.orderFrontRegardless()
                try await Task.sleep(for: .milliseconds(650))
                try capture(status, in: folder, label: "menubar")
                exit(0)
            } catch {
                print(error.localizedDescription)
                exit(6)
            }
        }
    }

    private static func configure(_ window: NSWindow, width: CGFloat, height: CGFloat, origin: NSPoint) {
        window.title = "CloudOmit"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isOpaque = false
        window.backgroundColor = .clear
        window.setContentSize(NSSize(width: width, height: height))
        window.setFrameOrigin(origin)
        window.makeKeyAndOrderFront(nil)
    }

    static func capture(_ window: NSWindow, in folder: URL, label: String) throws {
        guard let view = window.contentView?.superview else { exit(3) }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let pixels = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(4) }
        view.cacheDisplay(in: view.bounds, to: pixels)
        guard let png = pixels.representation(using: .png, properties: [:]) else { exit(5) }
        try png.write(to: folder.appendingPathComponent(label + ".png"))
    }

    private static func longestScrollView(in view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        var result = view as? NSScrollView
        for subview in view.subviews {
            if let candidate = longestScrollView(in: subview) {
                let currentHeight = result?.documentView?.frame.height ?? 0
                if candidate.documentView?.frame.height ?? 0 > currentHeight {
                    result = candidate
                }
            }
        }
        return result
    }
}

private struct MenuBarPreview: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var monitor: TransferMonitor

    var body: some View {
        StatusLabel(workspace: workspace, monitor: monitor, previewMetric: "combined")
            .padding(.horizontal, 14)
            .frame(height: 26)
            .background(
                AppVisualStyle.previewBackground,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .padding(6)
            .preferredColorScheme(.light)
    }
}
#endif
