import Darwin
import Foundation

public struct CacheHit: Sendable, Equatable {
    public let url: URL
    public let rule: CacheRule
    public let fileCount: Int
    public let bytes: Int64
    public let blockedItem: URL?

    public init(url: URL, rule: CacheRule, fileCount: Int, bytes: Int64, blockedItem: URL? = nil) {
        self.url = url
        self.rule = rule
        self.fileCount = fileCount
        self.bytes = bytes
        self.blockedItem = blockedItem
    }
}

private struct EntryMetadata {
    let isDirectory: Bool
    let isRegularFile: Bool
    let isSymbolicLink: Bool
    let isAliasFile: Bool
    let isPackage: Bool
    let isPlaceholder: Bool
    let isProtectedName: Bool
    let isBundleName: Bool
    let fileSize: Int
}

private enum PatternComponent {
    case literal(String)
    case wildcard(String)
    case recursive
}

private struct GlobPattern {
    let components: [PatternComponent]
    let hasRecursiveComponent: Bool

    init?(rawPattern: String) {
        guard let normalized = CacheScanSupport.normalizedPattern(rawPattern) else {
            return nil
        }
        let rawComponents = normalized.split(separator: "/").map(String.init)
        var compiledComponents: [PatternComponent] = []
        var containsRecursive = false
        for rawComponent in rawComponents {
            if rawComponent == "**" {
                compiledComponents.append(.recursive)
                containsRecursive = true
            } else if rawComponent.contains("*") || rawComponent.contains("?") {
                compiledComponents.append(.wildcard(rawComponent))
            } else {
                compiledComponents.append(.literal(rawComponent))
            }
        }
        components = compiledComponents
        hasRecursiveComponent = containsRecursive
    }

    func matches(relativeComponents: [String]) -> Bool {
        guard !relativeComponents.isEmpty, !components.isEmpty else {
            return false
        }
        if !hasRecursiveComponent {
            guard relativeComponents.count >= components.count else {
                return false
            }
            let startIndex = relativeComponents.count - components.count
            for offset in 0..<components.count {
                guard componentMatches(components[offset], relativeComponents[startIndex + offset]) else {
                    return false
                }
            }
            return true
        }
        for startIndex in 0..<relativeComponents.count {
            if matchesRecursively(
                patternIndex: 0,
                pathIndex: startIndex,
                pathCount: relativeComponents.count,
                relativeComponents: relativeComponents
            ) {
                return true
            }
        }
        return false
    }

    private func componentMatches(_ component: PatternComponent, _ value: String) -> Bool {
        switch component {
        case .literal(let literal):
            return literal == value
        case .wildcard(let wildcard):
            return CacheScanSupport.globMatches(wildcard, value)
        case .recursive:
            return true
        }
    }

    private func matchesRecursively(
        patternIndex: Int,
        pathIndex: Int,
        pathCount: Int,
        relativeComponents: [String]
    ) -> Bool {
        if patternIndex == components.count {
            return pathIndex == pathCount
        }
        switch components[patternIndex] {
        case .recursive:
            for nextPathIndex in pathIndex...pathCount {
                if matchesRecursively(
                    patternIndex: patternIndex + 1,
                    pathIndex: nextPathIndex,
                    pathCount: pathCount,
                    relativeComponents: relativeComponents
                ) {
                    return true
                }
            }
            return false
        case .literal, .wildcard:
            guard pathIndex < pathCount else {
                return false
            }
            guard componentMatches(components[patternIndex], relativeComponents[pathIndex]) else {
                return false
            }
            return matchesRecursively(
                patternIndex: patternIndex + 1,
                pathIndex: pathIndex + 1,
                pathCount: pathCount,
                relativeComponents: relativeComponents
            )
        }
    }
}

private struct ActiveRule {
    enum Detection {
        case namePattern
        case cachedirTag
    }

    let rule: CacheRule
    let pattern: GlobPattern
    let evidence: CacheRuleEvidence?
    let detection: Detection
}

private enum CacheScanSupport {
    static let protectedDirectoryNames: Set<String> = [
        ".git",
        ".svn",
        ".hg",
        ".bzr",
        ".ssh",
        ".aws",
        ".gnupg",
        ".kube",
        ".docker",
        ".secrets",
        "secrets",
        "credentials",
        "keychains",
        ".password-store"
    ]

    static let protectedFileNames: Set<String> = [
        ".env",
        ".netrc",
        "_netrc",
        ".npmrc",
        ".yarnrc",
        ".yarnrc.yml",
        ".pypirc",
        ".git-credentials",
        ".pgpass",
        ".htpasswd",
        ".my.cnf",
        "id_rsa",
        "id_dsa",
        "id_ecdsa",
        "id_ed25519",
        "auth.json",
        ".authinfo",
        "authconfig.json",
        "composer-auth.json",
        "google-services.json",
        "googleservice-info.plist"
    ]

    static let protectedExtensions: Set<String> = [
        "pem",
        "key",
        "p12",
        "pfx",
        "p8",
        "jks",
        "keystore",
        "mobileprovision",
        "provisionprofile",
        "ppk",
        "gpg",
        "asc",
        "kdbx",
        "secret"
    ]

    static let bundleExtensions: Set<String> = [
        "app",
        "appex",
        "appclip",
        "bundle",
        "framework",
        "xcarchive",
        "xcresult",
        "xcodeproj",
        "xcworkspace",
        "playground",
        "plugin",
        "kext",
        "systemextension",
        "xpc",
        "prefpane",
        "qlgenerator",
        "saver",
        "mdimporter",
        "pkg",
        "mpkg",
        "rtfd",
        "pages",
        "numbers",
        "key",
        "sketch",
        "fcpbundle",
        "photoslibrary",
        "logicx",
        "band",
        "scptd",
        "workflow",
        "action",
        "service",
        "xcdatamodeld",
        "xcmappingmodel",
        "mlmodelc",
        "rcproject"
    ]

    static func normalizedPattern(_ rawPattern: String) -> String? {
        var pattern = rawPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        while pattern.hasPrefix("./") {
            pattern.removeFirst(2)
        }
        while pattern.count > 1 && pattern.hasSuffix("/") {
            pattern.removeLast()
        }
        guard !pattern.isEmpty,
              pattern != ".",
              !pattern.hasPrefix("/"),
              !pattern.hasPrefix("~"),
              !pattern.contains("\0") else {
            return nil
        }
        let components = pattern.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !components.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            return nil
        }
        return components.joined(separator: "/")
    }

    static func globMatches(_ pattern: String, _ candidate: String) -> Bool {
        var patternIndex = pattern.startIndex
        var candidateIndex = candidate.startIndex
        var lastStarIndex: String.Index?
        var backtrackCandidateIndex = candidate.startIndex

        while candidateIndex < candidate.endIndex {
            if patternIndex < pattern.endIndex {
                let patternCharacter = pattern[patternIndex]
                if patternCharacter == "*" {
                    lastStarIndex = patternIndex
                    patternIndex = pattern.index(after: patternIndex)
                    backtrackCandidateIndex = candidateIndex
                    continue
                }
                if patternCharacter == "?" || patternCharacter == candidate[candidateIndex] {
                    patternIndex = pattern.index(after: patternIndex)
                    candidateIndex = candidate.index(after: candidateIndex)
                    continue
                }
            }
            guard let starIndex = lastStarIndex,
                  backtrackCandidateIndex < candidate.endIndex else {
                return false
            }
            backtrackCandidateIndex = candidate.index(after: backtrackCandidateIndex)
            candidateIndex = backtrackCandidateIndex
            patternIndex = pattern.index(after: starIndex)
        }

        while patternIndex < pattern.endIndex && pattern[patternIndex] == "*" {
            patternIndex = pattern.index(after: patternIndex)
        }
        return patternIndex == pattern.endIndex
    }

    static func metadata(for url: URL) -> EntryMetadata? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            return nil
        }
        return metadata(from: info, name: url.lastPathComponent)
    }

    static func metadata(from info: stat, name: String) -> EntryMetadata {
        let fileType = info.st_mode & S_IFMT
        let isDirectory = fileType == S_IFDIR
        let isRegularFile = fileType == S_IFREG
        let isSymbolicLink = fileType == S_IFLNK
        let lowercasedName = name.lowercased()
        let isDataless = (info.st_flags & UInt32(SF_DATALESS)) != 0
        let isPlaceholder = isDataless
            || lowercasedName.hasSuffix(".icloud")
            || lowercasedName == ".placeholder"
            || lowercasedName.hasSuffix(".placeholder")
        return EntryMetadata(
            isDirectory: isDirectory,
            isRegularFile: isRegularFile,
            isSymbolicLink: isSymbolicLink,
            isAliasFile: false,
            isPackage: false,
            isPlaceholder: isPlaceholder,
            isProtectedName: isProtectedLowercaseName(lowercasedName),
            isBundleName: isBundleLowercaseName(lowercasedName),
            fileSize: isRegularFile ? Int(max(0, info.st_size)) : 0
        )
    }

    static func isAliasOrPackage(_ url: URL) -> Bool {
        guard let values = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isAliasFileKey, .isPackageKey]) else {
            return true
        }
        return values.isAliasFile == true || values.isPackage == true
    }

    static func relativeComponents(of url: URL, in root: URL) -> [String]? {
        let rootComponents = root.standardizedFileURL.pathComponents
        let itemComponents = url.standardizedFileURL.pathComponents
        guard itemComponents.count >= rootComponents.count,
              itemComponents.starts(with: rootComponents) else {
            return nil
        }
        return Array(itemComponents.dropFirst(rootComponents.count))
    }

    static func isProtectedComponent(_ component: String) -> Bool {
        isProtectedLowercaseName(component.lowercased())
    }

    private static func isProtectedLowercaseName(_ lowercased: String) -> Bool {
        if protectedDirectoryNames.contains(lowercased) || protectedFileNames.contains(lowercased) {
            return true
        }
        if lowercased == ".env"
            || lowercased.hasPrefix(".env.")
            || lowercased.hasSuffix(".env")
            || lowercased.hasPrefix("credentials.")
            || lowercased.hasPrefix("credential.")
            || lowercased.hasPrefix("secret.")
            || lowercased.hasPrefix("secrets.")
            || lowercased.hasPrefix("service-account")
            || lowercased.hasPrefix("service_account") {
            return true
        }
        if let extensionName = fileExtension(of: lowercased),
           protectedExtensions.contains(extensionName) {
            return true
        }
        return false
    }

    static func isBundleName(_ name: String) -> Bool {
        isBundleLowercaseName(name.lowercased())
    }

    private static func isBundleLowercaseName(_ lowercased: String) -> Bool {
        guard let extensionName = fileExtension(of: lowercased) else {
            return false
        }
        return bundleExtensions.contains(extensionName)
    }

    static func fileExtension(of name: String) -> String? {
        guard let dotIndex = name.lastIndex(of: ".") else {
            return nil
        }
        let extensionStart = name.index(after: dotIndex)
        guard extensionStart < name.endIndex else {
            return nil
        }
        return String(name[extensionStart...])
    }

    static func containsUnsafePrefix(relativeComponents: [String], relativeTo root: URL) -> Bool {
        if relativeComponents.contains(where: { isProtectedComponent($0) || isBundleName($0) }) {
            return true
        }
        var current = root
        for component in relativeComponents {
            current.appendPathComponent(component)
            guard let entryMetadata = metadata(for: current) else {
                break
            }
            if entryMetadata.isSymbolicLink
                || entryMetadata.isAliasFile
                || entryMetadata.isPlaceholder
                || entryMetadata.isPackage
                || CacheScanSupport.isAliasOrPackage(current) {
                return true
            }
            if !entryMetadata.isDirectory {
                break
            }
        }
        return false
    }

    static func markerExists(_ marker: String, in directory: URL) -> Bool {
        let components = marker.split(separator: "/").map(String.init)
        guard !components.isEmpty else {
            return false
        }
        return markerPathExists(components: components, index: 0, in: directory)
    }

    static func hasRegularFile(named expectedName: String, in directory: URL) -> Bool {
        // Avoid listing every directory twice. Verify exact case on case-insensitive volumes.
        let marker = directory.appendingPathComponent(expectedName, isDirectory: false)
        guard metadata(for: marker)?.isRegularFile == true else { return false }
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: []
        ) else {
            return false
        }
        for entry in entries where entry.lastPathComponent == expectedName {
            guard let entryMetadata = metadata(for: entry),
                  !entryMetadata.isSymbolicLink,
                  !entryMetadata.isAliasFile,
                  entryMetadata.isRegularFile else {
                continue
            }
            return true
        }
        return false
    }

    private static func markerPathExists(components: [String], index: Int, in directory: URL) -> Bool {
        if index == components.count {
            return true
        }
        let component = components[index]
        let isLast = index == components.count - 1
        if component.contains("*") || component.contains("?") {
            guard let entries = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: []
            ) else {
                return false
            }
            for entry in entries {
                guard globMatches(component, entry.lastPathComponent),
                      let entryMetadata = metadata(for: entry),
                      !entryMetadata.isSymbolicLink,
                      !entryMetadata.isAliasFile else {
                    continue
                }
                if isLast {
                    return true
                }
                if entryMetadata.isDirectory,
                   markerPathExists(components: components, index: index + 1, in: entry) {
                    return true
                }
            }
            return false
        }
        let nextURL = directory.appendingPathComponent(component)
        guard let entryMetadata = metadata(for: nextURL),
              !entryMetadata.isSymbolicLink,
              !entryMetadata.isAliasFile else {
            return false
        }
        if isLast {
            return true
        }
        guard entryMetadata.isDirectory else {
            return false
        }
        return markerPathExists(components: components, index: index + 1, in: nextURL)
    }

    static func hasSiblingRegularFile(withExtension extensionName: String, in directory: URL) -> Bool {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: []
        ) else {
            return false
        }
        let expectedExtension = extensionName.lowercased()
        for entry in entries {
            guard entry.pathExtension.lowercased() == expectedExtension,
                  let entryMetadata = metadata(for: entry),
                  !entryMetadata.isSymbolicLink,
                  !entryMetadata.isAliasFile,
                  entryMetadata.isRegularFile else {
                continue
            }
            return true
        }
        return false
    }
}

private final class ScanState {
    let rootURL: URL
    let directoryRules: [ActiveRule]
    let literalNames: Set<String>
    let needsPatternSearch: Bool

    init(rootURL: URL, enabled: Set<String>, custom: [String]) {
        self.rootURL = rootURL

        var activeRules: [ActiveRule] = []
        for definition in CacheRuleCatalog.definitions where enabled.contains(definition.rule.id) {
            if let compiledPattern = GlobPattern(rawPattern: definition.rule.pattern) {
                activeRules.append(
                    ActiveRule(
                        rule: definition.rule,
                        pattern: compiledPattern,
                        evidence: definition.evidence,
                        detection: definition.rule.id == "general.cachedir-tag" ? .cachedirTag : .namePattern
                    )
                )
            }
        }

        var seenCustomPatterns: Set<String> = []
        for rawPattern in custom {
            guard let normalized = CacheScanSupport.normalizedPattern(rawPattern),
                  seenCustomPatterns.insert(normalized).inserted,
                  let compiledPattern = GlobPattern(rawPattern: normalized) else {
                continue
            }
            let customRule = CacheRule(
                id: "custom:\(normalized)",
                family: "Custom",
                pattern: normalized,
                enabledByDefault: false,
                requiresConfirmation: true
            )
            activeRules.append(
                ActiveRule(
                    rule: customRule,
                    pattern: compiledPattern,
                    evidence: nil,
                    detection: .namePattern
                )
            )
        }
        directoryRules = activeRules
        literalNames = Set(activeRules.compactMap { rule in
            guard case .literal(let name) = rule.pattern.components.last else { return nil }
            return name
        })
        needsPatternSearch = activeRules.contains { rule in
            if case .cachedirTag = rule.detection { return true }
            if case .literal = rule.pattern.components.last { return false }
            return true
        }
    }

    var isEmpty: Bool {
        directoryRules.isEmpty
    }

    private func matchedRule(at url: URL, providedMetadata: EntryMetadata? = nil) -> (rule: CacheRule, metadata: EntryMetadata)? {
        guard needsPatternSearch || literalNames.contains(url.lastPathComponent),
              let relativeComponents = CacheScanSupport.relativeComponents(of: url, in: rootURL),
              !relativeComponents.isEmpty,
              let entryMetadata = providedMetadata ?? CacheScanSupport.metadata(for: url) else {
            return nil
        }
        let name = url.lastPathComponent
        guard entryMetadata.isDirectory,
              !entryMetadata.isSymbolicLink,
              !entryMetadata.isAliasFile,
              !entryMetadata.isPlaceholder,
              !entryMetadata.isPackage,
              !CacheScanSupport.isProtectedComponent(name),
              !CacheScanSupport.isBundleName(name) else {
            return nil
        }
        for activeRule in directoryRules {
            switch activeRule.detection {
            case .cachedirTag:
                guard CacheScanSupport.hasRegularFile(named: "CACHEDIR.TAG", in: url) else {
                    continue
                }
            case .namePattern:
                guard activeRule.pattern.matches(relativeComponents: relativeComponents),
                      evidenceSatisfied(
                          for: activeRule,
                          candidate: url,
                          candidateMetadata: entryMetadata
                      ) else {
                    continue
                }
            }
            guard !CacheScanSupport.isAliasOrPackage(url) else {
                return nil
            }
            return (rule: activeRule.rule, metadata: entryMetadata)
        }
        return nil
    }

    func makeHit(for matched: (rule: CacheRule, metadata: EntryMetadata), at url: URL) throws -> CacheHit? {
        let totals = try CacheScanner.measureDirectory(url, root: rootURL, metadata: matched.metadata)
        return CacheHit(
            url: url.standardizedFileURL,
            rule: matched.rule,
            fileCount: totals.files,
            bytes: totals.bytes
        )
    }

    func matchCandidate(at url: URL, providedMetadata: EntryMetadata? = nil) throws -> CacheHit? {
        guard let matched = matchedRule(at: url, providedMetadata: providedMetadata) else {
            return nil
        }
        return try makeHit(for: matched, at: url)
    }

    private func evidenceSatisfied(
        for activeRule: ActiveRule,
        candidate: URL,
        candidateMetadata: EntryMetadata
    ) -> Bool {
        guard let evidence = activeRule.evidence else {
            return true
        }
        var satisfied = false
        if candidateMetadata.isDirectory && !evidence.selfMarkers.isEmpty {
            satisfied = evidence.selfMarkers.contains {
                CacheScanSupport.markerExists($0, in: candidate)
            }
        }
        if !satisfied && !evidence.siblingExtensions.isEmpty {
            let parentDirectory = candidate.deletingLastPathComponent()
            satisfied = evidence.siblingExtensions.contains {
                CacheScanSupport.hasSiblingRegularFile(withExtension: $0, in: parentDirectory)
            }
        }
        if !satisfied && !evidence.ancestorMarkers.isEmpty {
            var searchDirectory = candidate.deletingLastPathComponent()
            while true {
                if evidence.ancestorMarkers.contains(where: {
                    CacheScanSupport.markerExists($0, in: searchDirectory)
                }) {
                    satisfied = true
                    break
                }
                if searchDirectory.path == rootURL.path {
                    break
                }
                let parentDirectory = searchDirectory.deletingLastPathComponent()
                guard parentDirectory.path != searchDirectory.path,
                      CacheScanSupport.relativeComponents(of: parentDirectory, in: rootURL) != nil else {
                    break
                }
                searchDirectory = parentDirectory
            }
        }
        return satisfied
    }
}

public enum CacheScanner {
    static func isProtectedName(_ name: String) -> Bool {
        let lower = name.lowercased()
        return CacheScanSupport.isProtectedComponent(name) || lower.hasSuffix(".icloud") || lower.hasSuffix(".placeholder")
    }

    static func isBundleName(_ name: String) -> Bool {
        CacheScanSupport.isBundleName(name)
    }

    public static func candidate(_ url: URL, project: URL, enabled: Set<String>, custom: [String]) throws -> CacheHit? {
        guard let components = CacheScanSupport.relativeComponents(of: url, in: project),
              !components.isEmpty,
              !CacheScanSupport.containsUnsafePrefix(relativeComponents: components, relativeTo: project) else { return nil }
        return try ScanState(rootURL: project, enabled: enabled, custom: custom).matchCandidate(at: url)
    }

    // An explicit path is never interpreted as a glob or matched against a sibling project.
    public static func specifiedFolder(_ url: URL, project: URL) throws -> CacheHit? {
        let target = url.standardizedFileURL
        guard target.isFileURL, project.isFileURL,
              let components = CacheScanSupport.relativeComponents(of: target, in: project),
              !components.isEmpty, target.resolvingSymlinksInPath().path == target.path,
              !CacheScanSupport.containsUnsafePrefix(relativeComponents: components, relativeTo: project),
              let metadata = CacheScanSupport.metadata(for: target), metadata.isDirectory,
              !metadata.isSymbolicLink, !metadata.isPlaceholder else { return nil }
        let key = components.joined(separator: "/")
        let rule = CacheRule(id: "folder:" + key, family: "Specified", pattern: "/" + key,
                             enabledByDefault: false, requiresConfirmation: true)
        var blockedItem: URL?
        let metric = try measureTree(at: target, metadata: metadata) { item, _ in
            if blockedItem == nil { blockedItem = item }
        }
        return CacheHit(url: target, rule: rule, fileCount: metric.files, bytes: metric.bytes, blockedItem: blockedItem)
    }

    public static func scan(
        root: URL,
        enabled: Set<String>,
        custom: [String],
        under: URL? = nil
    ) throws -> [CacheHit] {
        try Task.checkCancellation()
        let rootURL = root.standardizedFileURL
        guard rootURL.isFileURL,
              let rootMetadata = CacheScanSupport.metadata(for: rootURL) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        let rootName = rootURL.lastPathComponent
        guard rootMetadata.isDirectory,
              !rootMetadata.isSymbolicLink,
              !rootMetadata.isAliasFile,
              !rootMetadata.isPlaceholder,
              !CacheScanSupport.isAliasOrPackage(rootURL),
              !CacheScanSupport.isProtectedComponent(rootName),
              !CacheScanSupport.isBundleName(rootName) else {
            return []
        }

        let state = ScanState(rootURL: rootURL, enabled: enabled, custom: custom)
        guard !state.isEmpty else {
            return []
        }

        if let under {
            let underURL = under.standardizedFileURL
            guard let relativeComponents = CacheScanSupport.relativeComponents(
                of: underURL,
                in: rootURL
            ) else {
                return []
            }
            if relativeComponents.isEmpty {
                return try state.scanSubtree(from: rootURL, includeBase: false)
            }
            if CacheScanSupport.containsUnsafePrefix(
                relativeComponents: relativeComponents,
                relativeTo: rootURL
            ) {
                return []
            }

            var ancestorURL = rootURL
            for component in relativeComponents {
                try Task.checkCancellation()
                ancestorURL.appendPathComponent(component)
                if let hit = try state.matchCandidate(at: ancestorURL) {
                    return [hit]
                }
                if CacheScanSupport.metadata(for: ancestorURL) == nil {
                    break
                }
            }
            return try state.scanSubtree(from: underURL, includeBase: true)
        }

        return try state.scanSubtree(from: rootURL, includeBase: false)
    }

    public static func measure(_ url: URL) throws -> (files: Int, bytes: Int64) {
        try Task.checkCancellation()
        let targetURL = url.standardizedFileURL
        guard targetURL.isFileURL,
              let targetMetadata = CacheScanSupport.metadata(for: targetURL) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        let pathComponents = targetURL.pathComponents
        if pathComponents.contains(where: {
            CacheScanSupport.isProtectedComponent($0) || CacheScanSupport.isBundleName($0)
        }) {
            return (0, 0)
        }
        return try measureTree(at: targetURL, metadata: targetMetadata)
    }

    static func scanExistingExclusions(
        root: URL,
        enabled: Set<String>,
        custom: [String] = [],
        maximumEntries: Int = 250_000,
        isExcluded: (URL) -> Bool?
    ) throws -> (hits: [CacheHit], wasTruncated: Bool, visitedEntries: Int) {
        try Task.checkCancellation()
        let rootURL = root.standardizedFileURL
        guard rootURL.isFileURL,
              let rootMetadata = CacheScanSupport.metadata(for: rootURL),
              rootMetadata.isDirectory,
              !rootMetadata.isSymbolicLink,
              !rootMetadata.isAliasFile,
              !rootMetadata.isPlaceholder,
              !rootMetadata.isPackage,
              !CacheScanSupport.isProtectedComponent(rootURL.lastPathComponent),
              !CacheScanSupport.isBundleName(rootURL.lastPathComponent) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        let state = ScanState(rootURL: rootURL, enabled: enabled, custom: custom)
        guard !state.isEmpty else {
            return ([], false, 0)
        }
        var budget = ExclusionScanBudget(limit: max(0, maximumEntries))
        let hits = try state.walkDirectories(from: rootURL, budget: &budget) { isExcluded($0) == true }
        return (hits, budget.truncated, budget.visited)
    }

    fileprivate static func measureDirectory(
        _ directoryURL: URL,
        root: URL,
        metadata: EntryMetadata
    ) throws -> (files: Int, bytes: Int64) {
        guard let relativeComponents = CacheScanSupport.relativeComponents(of: directoryURL, in: root),
              !relativeComponents.isEmpty,
              !relativeComponents.contains(where: {
                  CacheScanSupport.isProtectedComponent($0) || CacheScanSupport.isBundleName($0)
              }) else {
            return (0, 0)
        }
        return try measureTree(at: directoryURL, metadata: metadata)
    }

    private static func measureTree(
        at targetURL: URL,
        metadata: EntryMetadata,
        onProtectedItem: ((URL, Bool) -> Void)? = nil
    ) throws -> (files: Int, bytes: Int64) {
        try Task.checkCancellation()
        guard !metadata.isSymbolicLink,
              !metadata.isAliasFile,
              !metadata.isPlaceholder,
              !metadata.isPackage,
              !metadata.isProtectedName,
              !metadata.isBundleName else {
            return (0, 0)
        }
        if metadata.isRegularFile {
            return (1, Int64(metadata.fileSize))
        }
        guard metadata.isDirectory else {
            return (0, 0)
        }
        var pending = [targetURL]
        var fileCount = 0
        var totalBytes: Int64 = 0
        while let directory = pending.popLast() {
            try Task.checkCancellation()
            try autoreleasepool {
                let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard fd >= 0 else { return }
                guard let stream = fdopendir(fd) else {
                    close(fd)
                    return
                }
                defer { closedir(stream) }
                while let entry = readdir(stream) {
                    try Task.checkCancellation()
                    let length = Int(entry.pointee.d_namlen)
                    let nameLimit = MemoryLayout.size(ofValue: entry.pointee.d_name)
                    guard length > 0, length < nameLimit else { continue }
                    var info = stat()
                    let name = withUnsafeBytes(of: &entry.pointee.d_name) { rawName -> String? in
                        guard let path = rawName.baseAddress?.assumingMemoryBound(to: CChar.self),
                              fstatat(fd, path, &info, AT_SYMLINK_NOFOLLOW) == 0 else { return nil }
                        return String(bytes: rawName.prefix(length), encoding: .utf8)
                    }
                    guard let name, name != ".", name != ".." else { continue }
                    let entryMetadata = CacheScanSupport.metadata(from: info, name: name)
                    if let onProtectedItem, entryMetadata.isProtectedName {
                        onProtectedItem(directory.appendingPathComponent(name), entryMetadata.isDirectory)
                    }
                    let unsafeItem = entryMetadata.isSymbolicLink
                        || entryMetadata.isPlaceholder
                        || entryMetadata.isProtectedName
                        || entryMetadata.isBundleName
                    if unsafeItem {
                        continue
                    }
                    if entryMetadata.isRegularFile {
                        fileCount += 1
                        totalBytes += Int64(entryMetadata.fileSize)
                    } else if entryMetadata.isDirectory {
                        pending.append(directory.appendingPathComponent(name, isDirectory: true))
                    }
                }
            }
        }
        return (fileCount, totalBytes)
    }
}

private struct ExclusionScanBudget {
    let limit: Int
    private(set) var visited = 0
    private(set) var truncated = false

    mutating func consume() -> Bool {
        guard visited < limit else {
            truncated = true
            return false
        }
        visited += 1
        return true
    }
}

private extension ScanState {
    func scanSubtree(from baseURL: URL, includeBase: Bool) throws -> [CacheHit] {
        try Task.checkCancellation()
        if includeBase, let baseHit = try matchCandidate(at: baseURL) {
            return [baseHit]
        }
        guard let baseMetadata = CacheScanSupport.metadata(for: baseURL),
              baseMetadata.isDirectory,
              !baseMetadata.isSymbolicLink,
              !baseMetadata.isAliasFile,
              !baseMetadata.isPlaceholder,
              !baseMetadata.isPackage,
              !CacheScanSupport.isProtectedComponent(baseURL.lastPathComponent),
              !CacheScanSupport.isBundleName(baseURL.lastPathComponent) else {
            return []
        }
        var budget = ExclusionScanBudget(limit: .max)
        return try walkDirectories(from: baseURL, budget: &budget) { _ in true }
    }

    func walkDirectories(
        from baseURL: URL,
        budget: inout ExclusionScanBudget,
        includeMatch: (URL) -> Bool
    ) throws -> [CacheHit] {
        var pending = [baseURL]
        var hits: [CacheHit] = []
        while !budget.truncated, let directory = pending.popLast() {
            try Task.checkCancellation()
            try autoreleasepool {
                let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard fd >= 0 else { return }
                guard let stream = fdopendir(fd) else {
                    close(fd)
                    return
                }
                defer { closedir(stream) }
                while let entry = readdir(stream) {
                    try Task.checkCancellation()
                    let length = Int(entry.pointee.d_namlen)
                    let type = Int32(entry.pointee.d_type)
                    // Ordinary files count toward the discovery limit but need no URL or lstat.
                    if type != DT_DIR && type != DT_UNKNOWN {
                        guard budget.consume() else { return }
                        continue
                    }
                    let name = withUnsafeBytes(of: &entry.pointee.d_name) { bytes in
                        String(bytes: bytes.prefix(length), encoding: .utf8)
                    }
                    guard let name, name != ".", name != ".." else { continue }
                    guard budget.consume() else { return }
                    guard !CacheScanSupport.isProtectedComponent(name), !CacheScanSupport.isBundleName(name) else { continue }
                    let child = directory.appendingPathComponent(name, isDirectory: true)
                    guard let metadata = CacheScanSupport.metadata(for: child), metadata.isDirectory,
                          !metadata.isSymbolicLink, !metadata.isPlaceholder, !metadata.isAliasFile, !metadata.isPackage else { continue }
                    guard let match = matchedRule(at: child, providedMetadata: metadata) else {
                        pending.append(child)
                        continue
                    }
                    // Prune at the outermost match, including non-excluded caches during discovery.
                    if includeMatch(child), let hit = try makeHit(for: match, at: child) {
                        hits.append(hit)
                    }
                }
            }
        }
        return hits.sorted { $0.url.path < $1.url.path }
    }
}
