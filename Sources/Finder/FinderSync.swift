import AppKit
import FinderSync

final class FinderSync: FIFinderSync {
    private static let reviewScheme = "cloudomit"
    private static let reviewHost = "review"
    private static let folderQueryName = "folder"
    private static let actionQueryName = "action"
    private static let excludeAction = "exclude"
    private static let restoreAction = "restore"

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = Set(Self.scopedRoots)
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard let folderURL = Self.candidateFolderURL(for: menuKind) else { return nil }

        let menu = NSMenu(title: "")
        menu.autoenablesItems = false

        let excludeItem = NSMenuItem(
            title: Self.localizedText(english: "Exclude from iCloud Sync", chinese: "排除 iCloud 同步"),
            action: #selector(requestExcludeReview(_:)),
            keyEquivalent: ""
        )
        excludeItem.target = self
        excludeItem.representedObject = folderURL
        excludeItem.isEnabled = true
        menu.addItem(excludeItem)

        let restoreItem = NSMenuItem(
            title: Self.localizedText(english: "Restore iCloud Sync", chinese: "恢复同步"),
            action: #selector(requestRestoreReview(_:)),
            keyEquivalent: ""
        )
        restoreItem.target = self
        restoreItem.representedObject = folderURL
        restoreItem.isEnabled = true
        menu.addItem(restoreItem)

        return menu
    }

    @objc private func requestExcludeReview(_ sender: NSMenuItem) {
        guard let folderURL = sender.representedObject as? URL else { return }
        openReview(for: folderURL, excluding: true)
    }

    @objc private func requestRestoreReview(_ sender: NSMenuItem) {
        guard let folderURL = sender.representedObject as? URL else { return }
        openReview(for: folderURL, excluding: false)
    }

    private func openReview(for folderURL: URL, excluding: Bool) {
        guard let reviewURL = Self.makeReviewURL(folderURL: folderURL, excluding: excluding) else { return }
        let host = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard host.pathExtension == "app", Bundle(url: host)?.bundleIdentifier == "io.github.puerjjj.CloudOmit" else { return }
        NSWorkspace.shared.open([reviewURL], withApplicationAt: host, configuration: .init(), completionHandler: nil)
    }

    private static func candidateFolderURL(for menuKind: FIMenuKind) -> URL? {
        let controller = FIFinderSyncController.default()
        let candidate: URL?

        switch menuKind {
        case .contextualMenuForItems:
            guard let selectedURLs = controller.selectedItemURLs(), selectedURLs.count == 1 else { return nil }
            candidate = selectedURLs.first
        case .contextualMenuForContainer:
            candidate = controller.targetedURL()
        default:
            return nil
        }

        guard let candidate, candidate.hasDirectoryPath, isWithinScopedRoots(candidate) else { return nil }
        return candidate
    }

    private static func isWithinScopedRoots(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        let candidateComponents = url.standardizedFileURL.pathComponents
        return scopedRoots.contains { rootURL in
            let rootComponents = rootURL.pathComponents
            return candidateComponents.count > rootComponents.count &&
                candidateComponents.starts(with: rootComponents)
        }
    }

    private static func makeReviewURL(folderURL: URL, excluding: Bool) -> URL? {
        guard folderURL.isFileURL else { return nil }
        var components = URLComponents()
        components.scheme = reviewScheme
        components.host = reviewHost
        components.queryItems = [
            URLQueryItem(name: folderQueryName, value: folderURL.absoluteString),
            URLQueryItem(name: actionQueryName, value: excluding ? excludeAction : restoreAction)
        ]
        return components.url
    }

    private static func localizedText(english: String, chinese: String) -> String {
        let language = Locale.preferredLanguages.first?.lowercased() ?? ""
        return language.hasPrefix("zh") ? chinese : english
    }

    private static let scopedRoots: [URL] = {
        let homeURL: URL
        if let realHomePath = NSHomeDirectoryForUser(NSUserName()), !realHomePath.isEmpty {
            homeURL = URL(fileURLWithPath: realHomePath, isDirectory: true)
        } else if let homeURLFromUser = FileManager.default.homeDirectory(forUser: NSUserName()) {
            homeURL = homeURLFromUser
        } else {
            homeURL = FileManager.default.homeDirectoryForCurrentUser
        }

        let normalizedHomeURL = homeURL.standardizedFileURL
        let iCloudDriveURL = normalizedHomeURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Mobile Documents", isDirectory: true)
            .appendingPathComponent("com~apple~CloudDocs", isDirectory: true)
            .standardizedFileURL
        let documentsURL = normalizedHomeURL
            .appendingPathComponent("Documents", isDirectory: true)
            .standardizedFileURL
        let desktopURL = normalizedHomeURL
            .appendingPathComponent("Desktop", isDirectory: true)
            .standardizedFileURL
        return [iCloudDriveURL, documentsURL, desktopURL]
    }()
}
