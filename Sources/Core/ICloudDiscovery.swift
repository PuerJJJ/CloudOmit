import Foundation

public enum ICloudLocationKind: String, CaseIterable, Codable, Sendable {
    case iCloudDrive
    case documents
    case desktop
}

public struct ICloudLocation: Identifiable, Hashable, Sendable {
    public let kind: ICloudLocationKind
    public let url: URL

    public init(kind: ICloudLocationKind, url: URL) {
        self.kind = kind
        self.url = url
    }

    public var id: String {
        kind.rawValue + ":" + url.standardizedFileURL.path
    }
}

public struct DiscoveredExclusion: Identifiable, Hashable, Sendable {
    public let url: URL
    public let locationKind: ICloudLocationKind
    public let rule: CacheRule
    public let fileCount: Int
    public let bytes: Int64

    public init(url: URL, locationKind: ICloudLocationKind, rule: CacheRule, fileCount: Int, bytes: Int64) {
        self.url = url
        self.locationKind = locationKind
        self.rule = rule
        self.fileCount = fileCount
        self.bytes = bytes
    }

    public var id: String {
        url.standardizedFileURL.path
    }
}

public struct ICloudDiscoveryReport: Sendable {
    public let locations: [ICloudLocation]
    public let exclusions: [DiscoveredExclusion]
    public let inspectedEntries: Int
    public let truncatedLocationCount: Int
    public let failedLocationCount: Int

    public var isComplete: Bool {
        truncatedLocationCount == 0 && failedLocationCount == 0
    }
}

struct ICloudLocationProbe: Equatable, Sendable {
    let kind: ICloudLocationKind
    let url: URL
    let isDirectory: Bool
    let isSymbolicLink: Bool
    let isPackage: Bool
    let isUbiquitous: Bool
    let isExcludedFromSync: Bool
}

public enum ICloudDiscovery {
    public static let defaultEntryLimit = 250_000

    static func activeLocations(from probes: [ICloudLocationProbe]) -> [ICloudLocation] {
        var seenPaths = Set<String>()
        var locations: [ICloudLocation] = []
        for probe in probes {
            guard probe.url.isFileURL,
                  probe.isDirectory,
                  !probe.isSymbolicLink,
                  !probe.isPackage,
                  probe.isUbiquitous,
                  !probe.isExcludedFromSync else {
                continue
            }
            let standardized = probe.url.standardizedFileURL
            guard seenPaths.insert(standardized.path).inserted else {
                continue
            }
            locations.append(ICloudLocation(kind: probe.kind, url: standardized))
        }
        return locations
    }

    public static func configuredLocations() -> [ICloudLocation] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let mobileDocuments = home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Mobile Documents", isDirectory: true)
        let candidates: [(ICloudLocationKind, URL)] = [
            (.iCloudDrive, mobileDocuments.appendingPathComponent("com~apple~CloudDocs", isDirectory: true)),
            (.documents, home.appendingPathComponent("Documents", isDirectory: true)),
            (.desktop, home.appendingPathComponent("Desktop", isDirectory: true))
        ]
        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .isPackageKey,
            .isUbiquitousItemKey,
            .ubiquitousItemIsExcludedFromSyncKey
        ]
        let probes = candidates.map { kind, url in
            guard let values = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: keys) else {
                return ICloudLocationProbe(
                    kind: kind,
                    url: url,
                    isDirectory: false,
                    isSymbolicLink: false,
                    isPackage: false,
                    isUbiquitous: false,
                    isExcludedFromSync: false
                )
            }
            return ICloudLocationProbe(
                kind: kind,
                url: url,
                isDirectory: values.isDirectory == true,
                isSymbolicLink: values.isSymbolicLink == true,
                isPackage: values.isPackage == true,
                isUbiquitous: values.isUbiquitousItem == true,
                isExcludedFromSync: values.ubiquitousItemIsExcludedFromSync == true
            )
        }
        return activeLocations(from: probes)
    }

    public static func discover(maximumEntriesPerLocation: Int = defaultEntryLimit) throws -> ICloudDiscoveryReport {
        let locations = configuredLocations()
        return try discover(
            locations: locations,
            enabledRuleIDs: Set(CacheRules.all.map(\.id)),
            maximumEntriesPerLocation: maximumEntriesPerLocation,
            isExcluded: { CloudSafety.isExcluded($0) }
        )
    }

    static func discover(
        locations: [ICloudLocation],
        enabledRuleIDs: Set<String>,
        maximumEntriesPerLocation: Int,
        isExcluded: (URL) -> Bool?
    ) throws -> ICloudDiscoveryReport {
        var exclusions: [DiscoveredExclusion] = []
        var seenPaths = Set<String>()
        var inspectedEntries = 0
        var truncatedLocationCount = 0
        var failedLocationCount = 0

        for location in locations {
            try Task.checkCancellation()
            do {
                let scan = try CacheScanner.scanExistingExclusions(
                    root: location.url,
                    enabled: enabledRuleIDs,
                    maximumEntries: maximumEntriesPerLocation,
                    isExcluded: isExcluded
                )
                inspectedEntries += scan.visitedEntries
                if scan.wasTruncated {
                    truncatedLocationCount += 1
                }
                for hit in scan.hits where seenPaths.insert(hit.url.standardizedFileURL.path).inserted {
                    exclusions.append(
                        DiscoveredExclusion(
                            url: hit.url,
                            locationKind: location.kind,
                            rule: hit.rule,
                            fileCount: hit.fileCount,
                            bytes: hit.bytes
                        )
                    )
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                failedLocationCount += 1
            }
        }

        exclusions.sort { left, right in
            left.url.standardizedFileURL.path < right.url.standardizedFileURL.path
        }
        return ICloudDiscoveryReport(
            locations: locations,
            exclusions: exclusions,
            inspectedEntries: inspectedEntries,
            truncatedLocationCount: truncatedLocationCount,
            failedLocationCount: failedLocationCount
        )
    }
}
