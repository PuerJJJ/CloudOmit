<img src="docs/images/icon.png" width="80" height="80" alt="CloudOmit">

# CloudOmit

English · [简体中文](README.zh-CN.md)

**Keep your projects in iCloud Drive and their rebuildable caches on your Mac.** CloudOmit is a native macOS menu bar app that shows the transfer activity macOS reports, detects active iCloud sync locations, previews cache folders read-only, and lets you review exclusions without moving projects or changing development paths.

[**Download v0.1.2**](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2) · [DMG](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.dmg) · [ZIP](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.zip) · [SHA-256](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/SHA256SUMS.txt) · [User guide](docs/Guide.md) · [MIT](LICENSE)

macOS 14+ · Apple silicon + Intel · SwiftUI & AppKit · English / 简体中文

> **Not for people who are unsure what they are doing.** CloudOmit changes iCloud sync state. **Excluding a folder may remove its cloud copy and copies on other devices; restoring only requeues the current local contents for sync — it is not undo and cannot recover older versions.** If you cannot tell whether a folder can be regenerated, do not use this tool, or ask someone experienced to check first. Keep an independent backup of important work. Automatic exclusion and local backups are off by default, and a blocking safety notice must be acknowledged before first use.

**Only need to check or change one folder's sync flag?** You do not need to download CloudOmit. [Use Apple's public Foundation API directly](#foundation-tutorial) on macOS 11.3 or later with `xcrun swift`; the script below is deliberately restricted to a disposable empty test folder and is not a replacement for the app's guarded workflow.

<a id="foundation-tutorial"></a>
## Check, exclude, or restore iCloud sync without installing CloudOmit

CloudOmit is optional for this task. This self-contained tutorial uses only Apple's public Foundation resource-value API and the Swift interpreter from Xcode Command Line Tools. It requires no CloudOmit download, third-party package, private framework, or iCloud password, and runs on macOS 11.3 or later (the documented read/write availability of the key).

**The API.** `URLResourceKey.ubiquitousItemIsExcludedFromSyncKey` is Swift's imported name for `NSURLUbiquitousItemIsExcludedFromSyncKey`; Apple documents it as read/write on macOS 11.3+ and iOS 14.5+. Read the value as `URLResourceValues.ubiquitousItemIsExcludedFromSync`, whose type is `Bool?`. Write it by assigning the property on a `URLResourceValues` value and calling `URL.setResourceValues(_:)`. A `nil` value means unknown: this tutorial never treats `nil` as `false`. Do not confuse it with the backup key: `URLResourceKey.isExcludedFromBackupKey` / `URLResourceValues.isExcludedFromBackup` controls whether backups include an item, not whether iCloud Drive syncs it; changing the backup key does not stop iCloud sync, and the sync key does not manage backups.

> **Use only a disposable test folder.** Create a brand-new folder inside an actively synced iCloud Drive (or iCloud-synced Documents/Desktop) parent, name it with the `CloudOmit-Sync-Test` prefix, and keep it completely empty. Never point this script at a real project, a folder containing files, or anything you cannot lose. Excluding can remove the cloud copy and copies on other devices. Restoring only requeues the current local contents; it is not undo and cannot recover older versions. Keep independent backups of important work.

**Create the empty test folder.** In Finder, create `CloudOmit-Sync-Test-1` under iCloud Drive (or under a folder there). Alternatively, when the default iCloud Drive folder exists:

```sh
mkdir "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1"
```

Do not reuse a folder that has held anything important, and do not open the test folder in apps that may create hidden files. The script requires zero directory entries; if `.DS_Store` or anything else appears, it refuses to run. Remove that test folder and make a new one instead.

**Save this script as `/tmp/icloud-sync.swift`:**

```swift
import Foundation

// Test only with a new, empty, disposable folder whose name starts with
// "CloudOmit-Sync-Test" inside an actively synced, non-excluded iCloud parent.
// Usage: xcrun swift icloud-sync.swift <absolute-path> [status|exclude|restore]
// "status" is the default and is read-only.

enum Action: String {
    case status
    case exclude
    case restore
}

struct State {
    let ubiquitous: Bool
    let excluded: Bool?
}

enum ScriptError: Error, CustomStringConvertible {
    case message(String)

    var description: String {
        switch self {
        case .message(let text):
            return text
        }
    }
}

func readState(_ url: URL) throws -> State {
    let keys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isAliasFileKey,
        .isPackageKey,
        .isUbiquitousItemKey,
        .ubiquitousItemIsExcludedFromSyncKey
    ]
    let fresh = URL(fileURLWithPath: url.path, isDirectory: true)
    let values = try fresh.resourceValues(forKeys: keys)
    guard let isDirectory = values.isDirectory,
          let isSymbolicLink = values.isSymbolicLink,
          let isAliasFile = values.isAliasFile,
          let isPackage = values.isPackage,
          let isUbiquitous = values.isUbiquitousItem else {
        throw ScriptError.message("required resource values were nil (unknown) for \(url.path)")
    }
    guard isDirectory, !isSymbolicLink, !isAliasFile, !isPackage else {
        throw ScriptError.message("not a plain directory (directory=\(isDirectory), symlink=\(isSymbolicLink), alias=\(isAliasFile), package=\(isPackage)): \(url.path)")
    }
    let excluded = values.ubiquitousItemIsExcludedFromSync
    return State(ubiquitous: isUbiquitous, excluded: excluded)
}

func describe(_ state: State) -> String {
    let excluded = state.excluded.map { $0 ? "true" : "false" } ?? "unknown (nil; not treated as false)"
    return "isUbiquitousItem=\(state.ubiquitous), ubiquitousItemIsExcludedFromSync=\(excluded)"
}

func validateTarget(_ rawPath: String) throws -> (url: URL, state: State) {
    guard rawPath.hasPrefix("/"), !rawPath.utf8.contains(0) else {
        throw ScriptError.message("path must be absolute and contain no NUL bytes")
    }
    let target = URL(fileURLWithPath: rawPath, isDirectory: true).standardizedFileURL
    let resolved = target.resolvingSymlinksInPath()
    guard resolved.path == target.path else {
        throw ScriptError.message("path contains a symbolic link or does not resolve to itself: \(rawPath)")
    }
    let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).resolvingSymlinksInPath().standardizedFileURL.path
    guard target.path != "/", resolved.path != home else {
        throw ScriptError.message("refusing to use root or home directory: \(target.path)")
    }
    guard target.lastPathComponent.hasPrefix("CloudOmit-Sync-Test") else {
        throw ScriptError.message("refusing target: folder name must start with CloudOmit-Sync-Test")
    }
    let parent = target.deletingLastPathComponent()
    let parentState = try readState(parent)
    guard parentState.ubiquitous, parentState.excluded == false else {
        throw ScriptError.message("parent is not an active, non-excluded iCloud item: \(parent.path) [\(describe(parentState))]")
    }
    let initialState = try readState(target)
    let children = try FileManager.default.contentsOfDirectory(
        at: target,
        includingPropertiesForKeys: nil,
        options: []
    )
    guard children.isEmpty else {
        throw ScriptError.message("refusing non-empty target (\(children.count) item(s), including hidden items): \(target.path)")
    }
    return (target, initialState)
}

func setExcluded(_ excluded: Bool, at url: URL) throws {
    var mutable = URL(fileURLWithPath: url.path, isDirectory: true)
    var values = URLResourceValues()
    values.ubiquitousItemIsExcludedFromSync = excluded
    try mutable.setResourceValues(values)
}

func verify(_ url: URL, action: Action, attempts: Int = 20, interval: TimeInterval = 0.25) throws -> State {
    let expected: String
    switch action {
    case .exclude:
        expected = "isUbiquitousItem=false and ubiquitousItemIsExcludedFromSync=true"
    case .restore:
        expected = "isUbiquitousItem=true and ubiquitousItemIsExcludedFromSync=false"
    case .status:
        expected = "read-only status"
    }
    var lastObservation = "no observation"
    for attempt in 1...attempts {
        do {
            let state = try readState(url)
            lastObservation = "[\(describe(state))]"
            switch action {
            case .exclude:
                if state.ubiquitous == false, state.excluded == true { return state }
            case .restore:
                if state.ubiquitous == true, state.excluded == false { return state }
            case .status:
                return state
            }
        } catch {
            lastObservation = "read error: \(error.localizedDescription)"
        }
        if attempt == attempts {
            throw ScriptError.message("verification failed after \(attempts) fresh reads: last observation \(lastObservation); expected \(expected). The local state may still be settling; this is not confirmation of iCloud or other-device state.")
        }
        Thread.sleep(forTimeInterval: interval)
    }
    throw ScriptError.message("verification failed: no final state observed")
}

func run() throws {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard arguments.count == 1 || arguments.count == 2 else {
        throw ScriptError.message("usage: xcrun swift icloud-sync.swift <absolute-path> [status|exclude|restore] (status is the default and is read-only)")
    }
    let actionName = arguments.count == 2 ? arguments[1] : "status"
    guard let action = Action(rawValue: actionName) else {
        throw ScriptError.message("unknown action '\(actionName)'; use status (default), exclude, or restore")
    }
    let (target, initial) = try validateTarget(arguments[0])
    print("Target: \(target.path)")
    print("Before: [\(describe(initial))]")
    switch action {
    case .status:
        guard let excluded = initial.excluded else {
            throw ScriptError.message("excluded state is unknown (nil); nil is not treated as false. Read-only: no changes made.")
        }
        print("Read-only status: excludedFromSync=\(excluded), isUbiquitousItem=\(initial.ubiquitous). No changes made.")
    case .exclude:
        guard let excluded = initial.excluded else {
            throw ScriptError.message("current excluded state is unknown (nil); refusing to write. No changes made.")
        }
        if excluded {
            print("Already marked excluded; no write made.")
            return
        }
        guard initial.ubiquitous else {
            throw ScriptError.message("target is not an active ubiquitous item (isUbiquitousItem=false, excluded=false); refusing to write.")
        }
        try setExcluded(true, at: target)
        let verified = try verify(target, action: .exclude)
        print("After (fresh read, verified): [\(describe(verified))]")
        print("Excluded locally. iCloud and other devices update asynchronously; cloud or other-device copies may be removed.")
    case .restore:
        guard let excluded = initial.excluded else {
            throw ScriptError.message("current excluded state is unknown (nil); refusing to write. No changes made.")
        }
        if !excluded {
            guard initial.ubiquitous else {
                throw ScriptError.message("target is neither excluded nor reported as ubiquitous (state unclear); refusing to write.")
            }
            print("Already not excluded; no write made.")
            return
        }
        try setExcluded(false, at: target)
        let verified = try verify(target, action: .restore)
        print("After (fresh read, verified): [\(describe(verified))]")
        print("Restore requested for current local contents only; older versions are not restored. iCloud and other devices update asynchronously.")
    }
}

do {
    try run()
} catch let error as ScriptError {
    FileHandle.standardError.write(Data(("Error: " + error.description + "\n").utf8))
    exit(1)
} catch {
    FileHandle.standardError.write(Data(("Error: " + error.localizedDescription + "\n").utf8))
    exit(1)
}
```

**Run it.** The first two commands are read-only; `status` is the default when the action is omitted. Proceed to `exclude` only when `status` reports `excludedFromSync=false, isUbiquitousItem=true`.

```sh
# Read-only status (the default)
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1"
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1" status

# Explicit changes; check the printed path first
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1" exclude
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1" restore
```

**What the script refuses and verifies.**

- **Read-only by default:** no action or `status` only reads; only an explicit `exclude` or `restore` writes. Unknown actions and extra arguments are rejected.
- **Wrong-target guards:** the path must be absolute; it must resolve to itself with no symbolic link in the path; it must not be `/` or your home directory; the last path component must start with `CloudOmit-Sync-Test`; and the target must be a plain directory, not a symbolic link, Finder alias, or package.
- **Active-parent and empty-folder guards:** the immediate parent must report `isUbiquitousItem=true` and `ubiquitousItemIsExcludedFromSync=false`. The target must have zero entries, including hidden files.
- **Strict boolean handling:** every required resource value must be present. `ubiquitousItemIsExcludedFromSync == nil` is reported as unknown and refused for writes, never converted to `false`.
- **Preconditions and fresh readback:** `exclude` requires `isUbiquitousItem=true` and `excluded=false` first, then writes `true`. `restore` requires `excluded=true` first, then writes `false`. After the write, the script verifies through fresh `URL` instances. It treats exclusion as locally verified only when a fresh read reports `isUbiquitousItem=false` and `excluded=true`, and restore as verified only when a fresh read reports `isUbiquitousItem=true` and `excluded=false`. It reads up to 20 times, 0.25 s apart (about five seconds). A different combination, a read error, or `nil` ends with a non-zero exit and the last observed values; it does not claim success.

**Limits: local flag versus iCloud and other devices.** `URL.setResourceValues(_:)` not throwing, and even a successful fresh readback, confirm only the local resource value/state. iCloud upload, download, cloud-copy removal, and propagation to other devices are asynchronous and outside this API; they may happen later, or be delayed by account, network, or service state. A verified local flag is not proof that iCloud or another device has converged, that the cloud copy is gone, or that sync finished. This script cannot force an upload, repair iCloud, read private databases, or tell whether other devices have unique changes. CloudOmit adds registered-project rules, identity/ancestor/cloud-state/tree checks, optional backups, preflight, and post-write revalidation that this small script does not attempt.

**Official Apple documentation:** [`URLResourceValues.ubiquitousItemIsExcludedFromSync`](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [`URLResourceKey.ubiquitousItemIsExcludedFromSyncKey`](https://developer.apple.com/documentation/foundation/urlresourcekey/ubiquitousitemisexcludedfromsynckey) · [`NSURLUbiquitousItemIsExcludedFromSyncKey`](https://developer.apple.com/documentation/foundation/nsurlubiquitousitemisexcludedfromsynckey) · [`URL.setResourceValues(_:)`](https://developer.apple.com/documentation/foundation/url/setresourcevalues(_:)) · [`isExcludedFromBackup`](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup).

![CloudOmit overview with illustrative data and a translucent glass interface](docs/images/overview-en.png)

*The interface is from the real app build; projects, file paths and transfer readings are examples. The backdrop is plain solid white used to show the translucent material, not a capture of your desktop.*

## What problem it solves

CloudOmit grew out of a real iCloud troubleshooting case. Many code projects lived in iCloud Drive or iCloud-synced Documents, and dependencies, virtual environments and build products (`node_modules`, `DerivedData`, `.venv`, and similar caches) produced a very large number of small files. macOS repeatedly showed **“Uploading 62,032 items”** at **8.49 GB / 8.81 GB**; the count moved between roughly fifty and sixty thousand items, and every day the final batch looked like it was uploading forever. Switching Wi‑Fi, using a phone hotspot, restarting apps, and ordinary connectivity checks did not reliably resolve it. Connectivity could work while iCloud’s own background queue, metadata submission, or cloud state still made no progress. It would therefore be wrong to claim that every stall is purely a network problem — or that removing one directory will always repair iCloud.

CloudOmit targets the **avoidable part of that workload**:

- **Projects stay where they are.** It does not move projects out of iCloud, change project paths, replace directories with symlinks, delete `node_modules` and force a reinstall, edit private iCloud databases, or restart sync daemons.
- **Only reviewed rebuildable caches can be excluded.** It sets the public Foundation `ubiquitousItemIsExcludedFromSync` property on eligible cache subfolders inside a project you explicitly register. Source code, notes, package bundles, `.git`, credentials and other protected content are not eligible targets. On the current source branch, a manually specified folder is also possible, with separate whole-folder confirmation and the same protection checks; see [Release status](#release-status).
- **Less work for iCloud to carry.** Dependencies and build artifacts that can be regenerated no longer have to travel through iCloud, while your project source and documents can remain in place and in sync. The size shown is a local logical-size estimate, not a promise about iCloud quota.
- **Inspect first.** Automatic discovery is read-only; existing caches require review; automatic handling is opt-in per project. CloudOmit checks identity, ancestors, cloud state and the directory tree, then revalidates before and after a change.

**What it does not do:** CloudOmit is not an iCloud repair service. It cannot force an upload, fix iCloud’s daemon or server state, or guarantee that every stuck queue finishes. If the iCloud service, account state or system background processing itself is unhealthy, use Apple’s support path; CloudOmit does not replace system diagnosis and does not claim a single root cause for every stall.

<a id="release-status"></a>
## Release status: current source checkout vs tagged v0.1.2

The download links on this page point to the tagged **v0.1.2** release. The current source checkout contains newer, unreleased work that is **not** in that download.

### Current source checkout (unreleased; not in the v0.1.2 download)

- **Specified folders:** on the Rules page, paste an absolute folder path inside a registered project or use **Choose folder…** to add a **Specified folder**, shown in Local folders as `/relative/path` with a “Specific folder” badge. These targets are manual-review only and never automatic. A specified folder is treated as a whole folder, including source and documents; protected content, packages, placeholders or unsafe items inside it block the operation. Its exclusion requires a separate confirmation from cache selections. If an excluded specified folder contains nested cache candidates, the parent covers them.
- **Bulk review:** select multiple rows in Local folders using the visible checkboxes or row clicks, then use **Exclude selection…** or **Restore selection…** with one confirmation; the confirmation lists up to six full paths plus a count for any remainder. Only the outermost of overlapping paths is acted on, all selected rows must share the same current state, and specified folders cannot be mixed with cache rows (they are reviewed and confirmed separately). The page shows per-status counts, a live result summary and search clear and **Reset filters** controls; when caches and specified folders are mixed it offers separate **Select caches** and **Select specified** buttons instead of a merged select-all, and clearer disabled, empty and footer messages explain what is needed. If a read-only background scan is running, one requested action is queued and opens after it finishes instead of every control flickering disabled.
- **Filters:** filter by **Status** (Review, Excluded, Exceptions, Failed), **Project**, **Folder type** (All types, Specific folders, Custom rules, or a specific rule), and free-text **path, rule or error** search. The Failed view adds a **Reason** filter with per-reason counts, grouped by failure reason.
- **Failures vs preflight:** folder failures are persisted separately from the 300-entry activity log and survive log rotation and **Clear all history** (backups and unresolved folder failures are kept). The UI distinguishes **Preflight failed** from **Exclusion failed** and **Restore failed**: preflight failures offer **Check again**, write failures offer **Retry exclusion…** or **Retry restore…**, and a failure clears only when that same folder is recorded successful or passes preflight. A later scan’s preflight failure does not overwrite an earlier exclusion/restore failure for the same folder.
- **Lighter scanning and rendering:** large-tree traversal uses local `readdir`/`fstatat` metadata with fewer repeated name normalizations. Background rescans ignore events strictly inside already-excluded folders and adaptively space repeated event-only rescans of active rows; full, rule, new-folder and explicit checks are not delayed by that spacing. Folder and transfer lists use lazy, lower-allocation aggregates and coalesced updates, and a transfer row checks whether its Finder reveal button applies away from the render path. Rules, discovery and settings avoid repeated recomputation, and safe settings refresh when the app appears or becomes active.
- **Safety still applies:** writes still require a registered project, identity, ancestor, cloud-state and tree checks, and revalidation before and after the change. Specified folders are never automatic; restore exceptions still prevent automatic re-exclusion; protected content, bundles, placeholders, shared items and unsafe links still block changes.

![Local folders: synthetic interface showing status counts, visible results, checkboxes, and separately selected and confirmed caches and specified folders](docs/images/exclusions-en.png)

### Tagged v0.1.2 (the download above)

- **Notification click opens live transfers:** a prolonged lack of progress can notify you even when the main window is closed. Clicking the notification activates CloudOmit and opens **Transfers**.
- **One-click rule presets:** the Rules page offers **Recommended** (default selection), **Enhanced** (common dependency and build caches), and **Strongest** (all built-in rules). Presets only change what is detected; “Confirm first” rules still require review and are never made automatic.
- **Clearer documentation and screenshots:** README covers no-install alternatives, `.DS_Store` troubleshooting, and the new UI. All preview screenshots share a solid white backdrop, and the Transfers page has a screenshot.
- **Validation:** the tagged v0.1.2 release reported all 70 XCTest cases passing, including preset nesting and coverage. It includes the v0.1.1 features: a blocking first-run safety notice; public-API detection of active iCloud Drive, Documents and Desktop locations plus read-only discovery of already-excluded known caches; translucent glass window material with an opaque fallback; compact combined menu bar metrics; and local-metadata scanning with independently scrollable, editable Rules. In the single warm synthetic 100,000-file benchmark, the full scan dropped from `10.66 s` to `1.61 s` and the scoped incremental scan from `52.46 ms` to `7.02 ms`; these are single samples on one machine, not a universal speed promise. See the [changelog](CHANGELOG.md) and [performance notes](docs/Performance.md).

## Download and install

The release provides one universal build for Apple silicon and Intel Macs as either DMG or ZIP, plus `SHA256SUMS.txt`:

```sh
cd ~/Downloads
shasum -a 256 CloudOmit-0.1.2-universal.dmg
```

1. Download the installer and checksum file from the same [release page](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2). Compare the SHA-256 digest with the matching line; use the ZIP filename if you downloaded the ZIP.
2. Open the DMG and drag CloudOmit into Applications, or unzip and move the app there, then launch from Finder.
3. **The public build is ad hoc signed, not Developer ID signed or notarized by Apple.** Gatekeeper may block it on first launch. Only if you trust the source and the checksum matches, follow the [user guide](docs/Guide.md) to use **System Settings → Privacy & Security → Open Anyway** for this app if offered. **Do not disable Gatekeeper, SIP, or strip security metadata.** If you cannot verify the download or do not accept an ad hoc signed build, build it from source instead; the current unreleased branch features listed above require building from source.

## First launch and first five minutes

A blocking safety notice appears first and explains that exclusion can remove cloud and other-device copies; source code, documents, photos, databases, `.git`, credentials and anything you cannot rebuild are not caches; restore only requeues current local contents and cannot bring back history; CloudOmit cannot force uploads or repair iCloud’s background service; and local backups are off by default, so important data needs an independent backup. Continue stays disabled until the acknowledgement checkbox is checked. No monitoring, discovery scan or exclusion starts before that confirmation. While confirmation is pending the menu bar shows `exclamationmark.shield.fill`, the popover routes to the notice, and quitting changes nothing.

![First-run safety notice](docs/images/consent-en.png)

1. **Look read-only first.** After accepting the safety notice, Overview lists detected active iCloud locations and known cache folders already marked excluded. Detection never adds projects or changes sync state. To review or restore a discovered folder, add its parent project under Projects. You can also click a detected location chip on Overview to open the project picker there.
2. **Choose one project.** Use **Projects → Add project** inside iCloud Drive, or an iCloud-enabled Documents or Desktop. No real project is registered initially, and the first scan is read-only. A Git repository containing `.git` is fine as a root; its metadata is protected.
3. **Review before changing.** Check paths, file counts and estimated logical size under **Local folders**. Try a disposable cache first. Enable verified local copies under **Settings → Backup** if needed. Backups are off by default, and the estimate is not a promise of equal iCloud quota reduction.
4. **Opt in per project.** Only clearly new caches that match default built-in rules and pass the checks are eligible for automatic handling, such as `node_modules` next to a package manifest. Startup checks can reapply a missing flag only to the same recorded directory identity when current checks still pass. Rebuilt folders, custom rules, ambiguous events, existing cloud copies, or unknown upload/sharing state need review or are refused.
5. **Restore or pause.** Restore records a persistent exception before requesting sync, so automation will not immediately exclude it again. It only requeues current local contents, not history. Pausing, removing a project or quitting does not undo exclusion flags; restore first if you want those folders to sync again.

<img src="docs/images/menubar-en.png" alt="Compact menu bar example showing speed, percentage and batch items" width="366">

![Menu bar popover with sample readings](docs/images/menu-en.png)

![Live transfers page captured on a solid white preview background](docs/images/transfers-en.png)

## Features and safety boundaries

- **Built-in rules and manual review:** 97 built-in rules, with 11 enabled for detection by default. Broader artifacts such as `build`, `dist` and `.venv` require manual confirmation. Use **Recommended**, **Enhanced**, or **Strongest** on the Rules page for an immediate selection; custom patterns are kept. [Full rule table](docs/Rules.md). The Rules list scrolls independently; toggling a rule saves immediately and requests a follow-up scan. Specified folders, bulk actions, filters and persisted failure views from the current branch are described under [Release status](#release-status).
- **No path tricks:** CloudOmit sets a public property only. It does not move projects, replace directories with symlinks, access private iCloud databases, or restart daemons. It cannot force uploads, repair iCloud background services, or infer a network fault from a stall alone.
- **Revalidated writes:** identity, ancestors, cloud state and the tree are checked again before and after a change. Shared items, placeholders, bundles, protected content and unsafe links can block an operation. Readback confirms a local flag, not server convergence.
- **Optional Finder integration:** enable CloudOmit Finder in macOS extension settings or use Finder’s Services menu. Both routes open a review in the host app. Menu placement, login items and availability depend on macOS and signing; use the main window when unavailable.
- **Glass and appearance options:** choose **Translucent Glass (Default)** or **Classic Opaque** in **Settings → General → Window Material**. Appearance (System, Light, Dark) is separate. Translucent glass lets the desktop show through frosted surfaces; the real app uses system materials, while screenshots here use solid white.
- **On-device data:** global progress uses public system notifications; file details are limited to registered projects; discovery results stay in memory. Paths, rules, restore exceptions, unresolved folder failures and up to 300 activity entries remain local, and backups may contain full file contents. No analytics or iCloud password is requested.

![Settings showing window material and combined menu bar options](docs/images/settings-en.png)

## If you do not want to install software

CloudOmit is optional. To test the sync-exclusion property itself, use the [public-API tutorial above](#foundation-tutorial) on a disposable empty folder; it intentionally refuses non-empty folders. The cleanest built-in alternative for real projects is to keep code projects outside iCloud and sync source through Git:

1. **Copy the project out of iCloud first.** In Finder, copy the project from iCloud Drive to a local folder such as `~/Developer`, open the copy, run the build or tests you need, and confirm that the copy is complete. Do not delete the iCloud copy until the local copy has been verified and backed up.
2. **Use local dependencies.** Recreate or reinstall dependencies in the local project, then keep the repository in a Git remote (or another backup you control). Generated folders such as `node_modules`, `DerivedData`, `.venv`, `build`, and `dist` no longer pass through iCloud.
3. **If the project must remain in iCloud**, Finder has no supported per-subfolder “ignore iCloud” switch. The public Foundation property exists (see [the tutorial above](#foundation-tutorial)), but that small script is not a safe bulk workflow for real caches. Without a tool such as CloudOmit, the reliable workaround is to develop from a local clone and keep only source or small documents in iCloud. Some toolchains can redirect cache locations to a local disk; never rely on a symlink unless you have verified that the toolchain supports it.
4. **For an immediate stall**, back up first, close apps writing to the project, and use the `.DS_Store` steps below. None of these steps can repair an unhealthy iCloud service; if sync remains stuck after a restart, contact Apple Support.

## iCloud appears stuck on `.DS_Store`

`.DS_Store` is hidden Finder metadata, not project source or a cache directory, and it is not a large file. CloudOmit only evaluates directory rules and does not delete individual files, so it cannot exclude or clean `.DS_Store`; its appearance in a transfer queue is often a symptom of Finder or iCloud sync state rather than a large file.

If the project is already backed up and its files are downloaded locally:

```sh
# Preview only. Replace the path with the affected project folder.
project="$HOME/Library/Mobile Documents/com~apple~CloudDocs/YourProject"
find "$project" -name .DS_Store -type f -print

# After checking the list and confirming the backup, remove Finder metadata only.
find "$project" -name .DS_Store -type f -delete
killall Finder
```

Wait for iCloud to settle, then reopen the app or restart the Mac if the queue is still unchanged. Do not use a broad `rm -rf`, delete `.git`, edit private iCloud databases, or disable Gatekeeper/SIP. If `.DS_Store` keeps being recreated and blocks progress, move the project outside iCloud as described above rather than fighting the metadata file.

<details><summary>Rules panel</summary>

![Built-in rules with manual confirmation labels](docs/images/rules-en.png)

</details>

## Build and verify

Use Xcode 26+ with the macOS 26 SDK or newer and XcodeGen 2.41+. There are no third-party Swift dependencies. Generate the project and run the CloudOmit scheme in Xcode.

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES test
open CloudOmit.xcodeproj
```

The tagged v0.1.2 validation reported all 70 XCTest cases passing, including rule-preset nesting and coverage. The same report recorded that the exported Rules page had 6168 pt of scrollable content in a 306 pt viewport, showed **Recommended 11 / Enhanced 83 / Strongest 97**, and scrolled to the bottom Build Artifacts/Testing sections. It also records a real disposable-iCloud exclusion/rejoin check, an FSEvents automation harness run, and read-only discovery over 115,732 directory entries across three locations; those checks were not verified on another iCloud device or Intel hardware. The current source checkout contains 76 XCTest methods under `Tests/`, adding specified-folder, excluded-parent coverage, persisted/legacy-migrated failure and preflight cases to the earlier suites; run the command above to verify this unreleased branch locally. See [validation limits](docs/Validation.md) and [offline reproduction](docs/Validation.md#reproduce-offline-checks--复现离线检查).

[User guide](docs/Guide.md) · [Validation & release commands](docs/Validation.md) · [Performance](docs/Performance.md) · [Architecture](docs/Architecture.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md)

## References

Independent implementation. Related projects and API references consulted for design, not runtime dependencies: [Apple Foundation](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [Cargo #16728](https://github.com/rust-lang/cargo/pull/16728) · [exclude-icloud-artifacts](https://github.com/amosavian/exclude-icloud-artifacts) · [SyncGlass](https://github.com/alberti42/SyncGlass).

CloudOmit is not affiliated with Apple. iCloud and macOS are trademarks of Apple Inc.
