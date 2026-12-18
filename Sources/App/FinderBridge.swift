import AppKit

@MainActor
final class FinderBridge: NSObject {
    private struct ReviewRequest {
        let folderURL: URL
        let excluding: Bool
    }

    private static let reviewScheme = "cloudomit"
    private static let reviewHost = "review"
    private static let folderQueryName = "folder"
    private static let actionQueryName = "action"
    private static let excludeAction = "exclude"
    private static let restoreAction = "restore"
    private static let legacyFilenamesType = NSPasteboard.PasteboardType("NSFilenamesPboardType")

    private let receive: (URL, Bool) -> Void

    init(receive: @escaping (URL, Bool) -> Void) {
        self.receive = receive
        super.init()
    }

    func register() {
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
    }

    func handle(_ url: URL) {
        guard let request = Self.parseReviewURL(url) else { return }
        receive(request.folderURL, request.excluding)
    }

    @objc(excludeFolder:userData:error:)
    func excludeFolder(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>?
    ) {
        handleService(pasteboard, excluding: true, error: error)
    }

    @objc(restoreFolder:userData:error:)
    func restoreFolder(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>?
    ) {
        handleService(pasteboard, excluding: false, error: error)
    }

    private func handleService(
        _ pasteboard: NSPasteboard,
        excluding: Bool,
        error: AutoreleasingUnsafeMutablePointer<NSString?>?
    ) {
        guard let folderURL = Self.singleFileURL(from: pasteboard) else {
            error?.pointee = Self.localizedText(
                english: "Select one folder to review in CloudOmit.",
                chinese: "请在 CloudOmit 中选择一个文件夹进行审核。"
            ) as NSString
            return
        }
        receive(folderURL, excluding)
    }

    private static func singleFileURL(from pasteboard: NSPasteboard) -> URL? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: options),
           !objects.isEmpty {
            let urls = objects.compactMap { object -> URL? in
                guard let nsURL = object as? NSURL else { return nil }
                return nsURL as URL
            }
            guard urls.count == objects.count, urls.count == 1, let folderURL = urls.first else { return nil }
            return localFileURL(from: folderURL)
        }

        guard let legacyPaths = pasteboard.propertyList(forType: legacyFilenamesType) as? [Any],
              legacyPaths.count == 1,
              let legacyPath = legacyPaths.first as? String,
              !legacyPath.isEmpty,
              legacyPath.hasPrefix("/") else { return nil }
        return localFileURL(from: URL(fileURLWithPath: legacyPath))
    }

    private static func parseReviewURL(_ url: URL) -> ReviewRequest? {
        guard url.baseURL == nil,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == reviewScheme,
              components.host?.lowercased() == reviewHost,
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.fragment == nil,
              components.path.isEmpty || components.path == "/",
              let queryItems = components.queryItems,
              queryItems.count == 2 else { return nil }

        var folderValue: String?
        var actionValue: String?
        for item in queryItems {
            guard let value = item.value, !value.isEmpty else { return nil }
            switch item.name {
            case folderQueryName:
                guard folderValue == nil else { return nil }
                folderValue = value
            case actionQueryName:
                guard actionValue == nil else { return nil }
                actionValue = value
            default:
                return nil
            }
        }

        guard let folderValue,
              let actionValue,
              folderValue.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              folderValue.rangeOfCharacter(from: .controlCharacters) == nil,
              let encodedFolderURL = URL(string: folderValue),
              let folderURL = localFileURL(from: encodedFolderURL) else { return nil }

        let excluding: Bool
        switch actionValue {
        case excludeAction:
            excluding = true
        case restoreAction:
            excluding = false
        default:
            return nil
        }

        return ReviewRequest(folderURL: folderURL, excluding: excluding)
    }

    private static func localFileURL(from url: URL) -> URL? {
        guard url.isFileURL,
              url.baseURL == nil,
              url.scheme?.lowercased() == "file",
              url.user == nil,
              url.password == nil,
              url.port == nil,
              url.query == nil,
              url.fragment == nil else { return nil }
        if let host = url.host, !host.isEmpty, host.lowercased() != "localhost" { return nil }

        let path = url.path
        guard path.hasPrefix("/"),
              !path.hasPrefix("//"),
              !path.contains("\0"),
              path.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let components = url.pathComponents
        guard !components.contains("."), !components.contains("..") else { return nil }
        return url
    }

    private static func localizedText(english: String, chinese: String) -> String {
        let language = Locale.preferredLanguages.first?.lowercased() ?? ""
        return language.hasPrefix("zh") ? chinese : english
    }
}
