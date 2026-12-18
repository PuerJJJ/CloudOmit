#if DEBUG
import AppKit
import CloudOmitCore
import SwiftUI

@MainActor enum PreviewExport {
    static func render() {
        guard let destination = ProcessInfo.processInfo.environment["CLOUDOMIT_PREVIEW"] else { exit(2) }
        let folder = URL(fileURLWithPath: destination, isDirectory: true)
        let sample = Project(url: URL(fileURLWithPath: "/Examples/Studio", isDirectory: true), id: "sample")
        let demo = Workspace()
        demo.library.projects = [sample]
        demo.projectID = sample.id
        demo.usePreviewStatus()
        demo.rows = [
            .sample(project: sample, path: "Web/node_modules", count: 12491, size: 297642941, excluded: true),
            .sample(project: sample, path: "Mobile/DerivedData", count: 3100, size: 1931890938, excluded: true),
            .sample(project: sample, path: "Tools/__pycache__", count: 65, size: 192811, excluded: true),
            .sample(project: sample, path: "Lab/.pytest_cache", count: 17, size: 397545, excluded: false)
        ]
        let monitor = TransferMonitor(readings: [
            TransferReading(id: "drive", url: nil, uploading: true, completed: 183447201, total: 254109127, itemCount: 162, bytesPerSecond: 2215000, stalled: false, status: "active"),
            TransferReading(id: "note", url: sample.url.appendingPathComponent("Concept.pdf"), uploading: true, completed: 8200000, total: 10000000, itemCount: nil, bytesPerSecond: 1940000, stalled: false, status: "active"),
            TransferReading(id: "mockup", url: sample.url.appendingPathComponent("Workspace.png"), uploading: true, completed: 233000, total: 700000, itemCount: nil, bytesPerSecond: 275000, stalled: false, status: "active")
        ])
        let manager = NSHostingController(rootView: ManagerView(workspace: demo, monitor: monitor).allowsHitTesting(false))
        let window = NSWindow(contentViewController: manager)
        window.title = "CloudOmit"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 1000, height: 634))
        window.setFrameOrigin(NSPoint(x: -4000, y: 40))
        window.makeKeyAndOrderFront(nil)
        Task {
            do {
                let pages: [SectionID] = [.overview, .transfers, .projects, .exclusions, .rules]
                for page in pages {
                    demo.page = page
                    try await Task.sleep(for: .milliseconds(430))
                    try capture(window, in: folder, label: page.rawValue)
                }
                let panel = NSWindow(contentViewController: NSHostingController(rootView: MenuPanel(workspace: demo, monitor: monitor).allowsHitTesting(false)))
                panel.styleMask = [.borderless]
                panel.setFrameOrigin(NSPoint(x: -3000, y: 0))
                panel.orderFrontRegardless()
                try await Task.sleep(for: .milliseconds(450))
                try capture(panel, in: folder, label: "menu")
                exit(0)
            } catch {
                print(error.localizedDescription)
                exit(6)
            }
        }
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
}
#endif
