<img src="docs/images/icon.png" width="80" height="80" alt="CloudOmit">

# CloudOmit

English · [简体中文](README.zh-CN.md)

**Keep your projects in iCloud Drive and their rebuildable caches on your Mac.** CloudOmit is a native macOS menu bar app that shows the transfer activity macOS reports, detects active iCloud sync locations, previews cache folders read-only, and lets you review exclusions without moving projects or changing development paths.

[**Download v0.1.2**](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2) · [DMG](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.dmg) · [ZIP](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.zip) · [SHA-256](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/SHA256SUMS.txt) · [User guide](docs/Guide.md) · [MIT](LICENSE)

macOS 14+ · Apple silicon + Intel · SwiftUI & AppKit · English / 简体中文

> **Not for people who are unsure what they are doing.** CloudOmit changes iCloud sync state. **Excluding a folder may remove its cloud copy and copies on other devices; restoring only requeues the current local contents for sync — it is not undo and cannot recover older versions.** If you cannot tell whether a folder can be regenerated, do not use this tool, or ask someone experienced to check first. Keep an independent backup of important work. Automatic exclusion and local backups are off by default, and a blocking safety notice must be acknowledged before first use.

![CloudOmit overview with illustrative data and a translucent glass interface](docs/images/overview-en.png)

*The interface is from the real app build; projects, file paths and transfer readings are examples. The backdrop is plain solid white used to show the translucent material, not a capture of your desktop.*

## What problem it solves

CloudOmit grew out of a real iCloud troubleshooting case. Many code projects lived in iCloud Drive or iCloud-synced Documents, and dependencies, virtual environments and build products (`node_modules`, `DerivedData`, `.venv`, and similar caches) produced a very large number of small files. macOS repeatedly showed **“Uploading 62,032 items”** at **8.49 GB / 8.81 GB**; the count moved between roughly fifty and sixty thousand items, and every day the final batch looked like it was uploading forever. Switching Wi‑Fi, using a phone hotspot, restarting apps, and ordinary connectivity checks did not reliably resolve it. Connectivity could work while iCloud’s own background queue, metadata submission, or cloud state still made no progress. It would therefore be wrong to claim that every stall is purely a network problem — or that removing one directory will always repair iCloud.

CloudOmit targets the **avoidable part of that workload**:

- **Projects stay where they are.** It does not move projects out of iCloud, change project paths, replace directories with symlinks, delete `node_modules` and force a reinstall, edit private iCloud databases, or restart sync daemons.
- **Only reviewed rebuildable caches can be excluded.** It sets the public Foundation `ubiquitousItemIsExcludedFromSync` property on eligible cache subfolders inside a project you explicitly register. Source code, notes, package bundles, `.git`, credentials and other protected content are not eligible targets.
- **Less work for iCloud to carry.** Dependencies and build artifacts that can be regenerated no longer have to travel through iCloud, while your project source and documents can remain in place and in sync. The size shown is a local logical-size estimate, not a promise about iCloud quota.
- **Inspect first.** Automatic discovery is read-only; existing caches require review; automatic handling is opt-in per project. CloudOmit checks identity, ancestors, cloud state and the directory tree, then revalidates before and after a change.

**What it does not do:** CloudOmit is not an iCloud repair service. It cannot force an upload, fix iCloud’s daemon or server state, or guarantee that every stuck queue finishes. If the iCloud service, account state or system background processing itself is unhealthy, use Apple’s support path; CloudOmit does not replace system diagnosis and does not claim a single root cause for every stall.

## What is new in v0.1.2

- **Notification click opens live transfers:** a prolonged lack of progress can notify you even when the main window is closed. Clicking the notification activates CloudOmit and opens **Transfers**.
- **One-click rule presets:** the Rules page now offers **Recommended** (default selection), **Enhanced** (common dependency and build caches), and **Strongest** (all built-in rules). Presets only change what is detected; “Confirm first” rules still require review and are never made automatic.
- **Clearer documentation and screenshots:** README now covers no-install alternatives, `.DS_Store` troubleshooting, and the new UI. All preview screenshots share a solid white backdrop, and the Transfers page has a new screenshot.
- **Validation:** all 70 XCTest cases pass, including preset nesting and coverage.

## What is new in v0.1.1

- **Blocking first-run safety notice:** a fresh install — and the first launch after upgrading from v0.1.0 — shows the risk notice before anything runs. Project watching, scans and changes do not start until “I Understand — Continue” is enabled by the checkbox. The menu bar shows a shield and a pending panel until then; quitting leaves the system untouched.
- **Automatic iCloud location detection:** public URL resource values identify active **iCloud Drive, Documents, and Desktop** sync locations. Only active, non-excluded locations are shown; no private database is read.
- **Read-only detection of existing exclusions:** in the background, CloudOmit looks for known cache folders that macOS already marks as excluded and shows their count, file count and logical size on Overview. It never auto-adds a project or restores/excludes anything. If an entry limit is reached or a location cannot be read, the UI says results may be incomplete.
- **Translucent glass material:** the default window uses native translucent glass, with **Settings → General → Window Material** offering **Translucent Glass (Default)** or **Classic Opaque**. macOS Reduce Transparency automatically falls back to opaque for readability.
- **Smaller, more complete menu bar display:** default **Speed + % + Items** shows a compact monospaced line such as `↓ 1.2 MB/s · 72% · 162` or `↑ 2.2 MB/s · 72% · 162`; both directions appear when both are active. Uploading uses `icloud.and.arrow.up`; a completed upload briefly shows `checkmark.icloud.fill`. The item count is the reported batch total, not remaining files. Icon Only, Percentage, Transfer Speed, and Item Count remain available in Settings.
- **Rule Center and responsiveness fixes:** scanning now walks local file metadata instead of asking the iCloud FileProvider for URL attributes per file; the Rules page is no longer disabled for the whole duration of a background scan, scrolls independently, and merges rapid rule edits into a follow-up scan.
- **Measured speed-up:** on the same synthetic 100,000-file benchmark, the full scan dropped from `10.66 s` to `1.61 s`, and the scoped incremental scan from `52.46 ms` to `7.02 ms`. These are single warm samples on one machine, not a universal speed promise. See [performance notes](docs/Performance.md).

## Download and install

The release provides one universal build for Apple silicon and Intel Macs as either DMG or ZIP, plus `SHA256SUMS.txt`:

```sh
cd ~/Downloads
shasum -a 256 CloudOmit-0.1.2-universal.dmg
```

1. Download the installer and checksum file from the same [release page](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2). Compare the SHA-256 digest with the matching line; use the ZIP filename if you downloaded the ZIP.
2. Open the DMG and drag CloudOmit into Applications, or unzip and move the app there, then launch from Finder.
3. **The public build is ad hoc signed, not Developer ID signed or notarized by Apple.** Gatekeeper may block it on first launch. Only if you trust the source and checksum matches, follow the [user guide](docs/Guide.md) to use **System Settings → Privacy & Security → Open Anyway** for this app if offered. **Do not disable Gatekeeper, SIP, or strip security metadata.** If you cannot verify the download or do not accept an ad hoc signed build, build it from source instead.

## What happens on first launch

A safety notice window appears first and explains that:

- exclusion can remove cloud and other-device copies;
- source code, documents, photos, databases, `.git`, credentials and anything you cannot rebuild are not caches;
- restore only requeues current local contents and cannot bring back history;
- CloudOmit cannot force uploads or repair iCloud’s background service; and
- local backups are off by default, so important data needs an independent backup.

The Continue button remains disabled until the acknowledgement checkbox is checked. No monitoring, discovery scan or exclusion starts before that confirmation; quitting from the notice changes nothing. While confirmation is pending the menu bar shows `exclamationmark.shield.fill` and the popover routes to the notice.

![First-run safety notice](docs/images/consent-en.png)

## First five minutes

1. **Look read-only first.** After accepting the safety notice, Overview lists detected iCloud locations and existing known cache folders already marked excluded. Detection never adds projects or changes sync state. To review or restore a discovered folder, add its parent project under Projects.
2. **Choose one project.** Use **Projects → Add project** inside iCloud Drive, or an iCloud-enabled Documents or Desktop. No real project is registered initially, and the first scan is read-only. A Git repository containing `.git` is fine as a root; its metadata is protected. You can also click a detected location chip on Overview to open the project picker there.
3. **Review before changing.** Check paths, file counts and estimated logical size under **Local folders**. Try a disposable cache first. Enable verified local copies under **Settings → Backup** if needed. Backups are off by default, and the estimate is not a promise of equal iCloud quota reduction.
4. **Opt in per project.** Only clearly new caches that match default built-in rules and pass the checks are eligible for automatic handling, such as `node_modules` next to a package manifest. Startup checks can reapply a missing flag only to the same recorded directory identity when current checks still pass. Rebuilt folders, custom rules, ambiguous events, existing cloud copies, or unknown upload/sharing state need review or are refused.
5. **Restore or pause.** Restore records a persistent exception before requesting sync, so automation will not immediately exclude it again. It only requeues current local contents, not history. Pausing, removing a project or quitting does not undo exclusion flags; restore first if you want those folders to sync again.

<img src="docs/images/menubar-en.png" alt="Compact menu bar example showing speed, percentage and batch items" width="366">

![Menu bar popover with sample readings](docs/images/menu-en.png)

![Live transfers page captured on a solid white preview background](docs/images/transfers-en.png)

## Features and safety boundaries

- **Built-in rules and manual review:** 97 built-in rules, with 11 enabled for detection by default. Broader artifacts such as `build`, `dist` and `.venv` require manual confirmation. Use **Recommended**, **Enhanced**, or **Strongest** on the Rules page for an immediate selection; custom patterns are kept. [Full rule table](docs/Rules.md). The Rules list scrolls independently; toggling a rule saves immediately and requests a follow-up scan.
- **No path tricks:** CloudOmit sets a public property only. It does not move projects, replace directories with symlinks, access private iCloud databases, or restart daemons. It cannot force uploads, repair iCloud background services, or infer a network fault from a stall alone.
- **Revalidated writes:** identity, ancestors, cloud state and the tree are checked again before and after a change. Shared items, placeholders, bundles, protected content and unsafe links can block an operation. Readback confirms a local flag, not server convergence.
- **Optional Finder integration:** enable CloudOmit Finder in macOS extension settings or use Finder’s Services menu. Both routes open a review in the host app. Menu placement, login items and availability depend on macOS and signing; use the main window when unavailable.
- **Glass and appearance options:** choose **Translucent Glass (Default)** or **Classic Opaque** in **Settings → General → Window Material**. Appearance (System, Light, Dark) is separate. Translucent glass lets the desktop show through frosted surfaces; the real app uses system materials, while screenshots here use solid white.

![Settings showing window material and combined menu bar options](docs/images/settings-en.png)

- **On-device data:** global progress uses public system notifications; file details are limited to registered projects; discovery results stay in memory. Paths, rules, restore exceptions and up to 300 activity entries remain local, and backups may contain full file contents. No analytics or iCloud password is requested.

## If you do not want to install software

CloudOmit is optional. The cleanest built-in alternative is to keep code projects outside iCloud and sync source through Git:

1. **Copy the project out of iCloud first.** In Finder, copy the project from iCloud Drive to a local folder such as `~/Developer`, open the copy, run the build or tests you need, and confirm that the copy is complete. Do not delete the iCloud copy until the local copy has been verified and backed up.
2. **Use local dependencies.** Recreate or reinstall dependencies in the local project, then keep the repository in a Git remote (or another backup you control). Generated folders such as `node_modules`, `DerivedData`, `.venv`, `build`, and `dist` no longer pass through iCloud.
3. **If the project must remain in iCloud**, macOS Finder has no supported per-subfolder “ignore iCloud” switch. Without a tool such as CloudOmit, the reliable workaround is to develop from a local clone and keep only source or small documents in iCloud. Some toolchains can redirect cache locations to a local disk; never rely on a symlink unless you have verified that the toolchain supports it.
4. **For an immediate stall**, back up first, close apps writing to the project, and use the `.DS_Store` steps below. None of these steps can repair an unhealthy iCloud service; if sync remains stuck after a restart, contact Apple Support.

## iCloud appears stuck on `.DS_Store`

`.DS_Store` is hidden Finder metadata, not project source or a cache directory. CloudOmit only evaluates directory rules and does not delete individual files, so it cannot exclude or clean `.DS_Store`; its appearance in a transfer queue is often a symptom of Finder or iCloud sync state rather than a large file.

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

Current source checkout: all 70 XCTest cases pass, including rule-preset nesting and coverage in addition to discovery, menu bar summary and rule-scroll implementation. The exported Rules page had 6168 pt of scrollable content in a 306 pt viewport, showed **Recommended 11 / Enhanced 83 / Strongest 97**, and scrolled to the bottom Build Artifacts/Testing sections. The v0.1.1 release run separately passed real disposable-iCloud exclusion/restore and FSEvents checks and read-only discovery over 115,732 directory entries across three locations. See [validation limits](docs/Validation.md) and [offline reproduction](docs/Validation.md#reproduce-offline-checks--复现离线检查).

[User guide](docs/Guide.md) · [Validation & release commands](docs/Validation.md) · [Performance](docs/Performance.md) · [Architecture](docs/Architecture.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md)

## References

Independent implementation. Related projects and API references consulted for design, not runtime dependencies: [Apple Foundation](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [Cargo #16728](https://github.com/rust-lang/cargo/pull/16728) · [exclude-icloud-artifacts](https://github.com/amosavian/exclude-icloud-artifacts) · [SyncGlass](https://github.com/alberti42/SyncGlass).

CloudOmit is not affiliated with Apple. iCloud and macOS are trademarks of Apple Inc.
