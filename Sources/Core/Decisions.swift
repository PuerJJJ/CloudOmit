import Foundation

public enum CacheDecision: Equatable, Sendable {
    case skip, review, exclude, repair
}

public struct AutomationContext: Sendable {
    public var armed = false
    public var baselineReady = false
    public var eligible = false
    public var created = false
    public var seenBefore = false
    public var exempt = false
    public var excluded = false
    public var ownedID: String?
    public var currentID: String?

    public init() {}

    public var decision: CacheDecision {
        if exempt || excluded { return .skip }
        guard armed, baselineReady, eligible, let currentID, !currentID.isEmpty else { return .review }
        if let ownedID { return ownedID == currentID ? .repair : .review }
        return created && !seenBefore ? .exclude : .review
    }
}

public enum Containment {
    public static func outermost(_ urls: [URL]) -> [URL] {
        var selected: Set<String> = []
        return urls.sorted { $0.pathComponents.count < $1.pathComponents.count }.filter { url in
            if selected.contains(url.path) { return false }
            var ancestor = url.deletingLastPathComponent()
            while ancestor.pathComponents.count > 1 {
                if selected.contains(ancestor.path) { return false }
                ancestor.deleteLastPathComponent()
            }
            selected.insert(url.path)
            return true
        }
    }

    public static func child(_ url: URL, of root: URL) -> Bool {
        guard url.isFileURL, root.isFileURL else { return false }
        let parent = root.standardizedFileURL.pathComponents
        let components = url.standardizedFileURL.pathComponents
        return components.count > parent.count && components.starts(with: parent)
    }

    public static func overlaps(_ url: URL, _ root: URL) -> Bool {
        url.standardizedFileURL.path == root.standardizedFileURL.path || child(url, of: root) || child(root, of: url)
    }
}
