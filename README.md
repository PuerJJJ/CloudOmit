<img src="docs/images/icon.png" width="80" height="80" alt="CloudOmit">

# CloudOmit

English · [简体中文](README.zh-CN.md)

**Keep your projects in iCloud Drive and their rebuildable caches on your Mac.** CloudOmit is a native menu bar app that shows the transfer activity macOS reports and lets you review cache folders without renaming or moving your projects.

[**Download v0.1.0**](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.0) · [DMG](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.0/CloudOmit-0.1.0-universal.dmg) · [ZIP](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.0/CloudOmit-0.1.0-universal.zip) · [SHA-256](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.0/SHA256SUMS.txt) · [User guide](docs/Guide.md) · [MIT](LICENSE)

macOS 14+ · Apple silicon + Intel · SwiftUI & AppKit · English / 简体中文

> **Before excluding anything:** iCloud may remove the cloud copy and the copy on other devices. Check for unique work elsewhere and keep an independent backup. Restore queues the **current local contents** for sync, not an older version. Automatic exclusion and local backups are off by default.

![CloudOmit overview with simulated upload and cache counts](docs/images/overview-en.png)

*The interface is real. The projects, file names and transfer data in the screenshots are examples.*

## Install without compiling

1. Download the DMG or ZIP and the checksum list from the same [release](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.0). Check your download against the corresponding line. For example:

```sh
cd ~/Downloads
shasum -a 256 CloudOmit-0.1.0-universal.dmg
```

2. Open the DMG and drag CloudOmit into Applications, or unzip and move the app there. Launch it from Finder.
3. **The public build is ad hoc signed, not Developer ID signed or notarized.** Gatekeeper may block it. Only if you trust the source and the digest matches, try opening once, then use **System Settings → Privacy & Security → Open Anyway** for this app if offered. Do not disable macOS security features. You can also build from source.

## First five minutes

1. **Watch first.** The menu bar shows system-reported iCloud Drive activity. In Settings choose an icon, percentage, speed or item count. A batch count can go up or down; it is **not** the number of files left. Neither 100% nor a quiet menu proves a second device has the latest file.
2. **Choose one project.** Use **Projects → Add project** inside iCloud Drive, or an iCloud-enabled Documents or Desktop. No roots are preselected. The first scan is read-only. A Git repository is fine as a root; its metadata is protected.
3. **Review candidates.** Look at the paths, counts and estimated logical size under **Local folders**. Try a disposable cache first. Enable verified local copies under **Settings → Backup** before making changes if needed. CloudOmit does not promise a matching reduction in iCloud quota.
4. **Opt in per project.** Only clearly new, recognized caches such as `node_modules` beside a package manifest are eligible. Startup checks can reapply a missing flag to a previously managed folder only if its identity and safety checks still match. Replacements, custom rules, ambiguous events and already-uploaded items need review or are refused.
5. **Restore or pause.** Restore records an exception before requesting sync. Pausing, removing a project or quitting does not undo exclusions. Restore first if you want those folders to sync again.

<img src="docs/images/menu-en.png" alt="Menu bar popover with sample readings" width="310">

## How it works

- **97 built-in rules; 11 enabled for detection.** Project markers, directory-only patterns and per-project switches keep broad outputs such as `build`, `dist` and `.venv` out of automatic handling. [Full rule list](docs/Rules.md).
- **No path tricks.** CloudOmit sets Foundation’s public `ubiquitousItemIsExcludedFromSync` property. No moved projects, replacement symlinks, private iCloud databases or daemon restarts. The app cannot repair iCloud, force an upload or determine a network fault from a stall.
- **Conservative writes.** Identity, ancestors, cloud status and the directory tree are checked again before a change. Shared items, placeholders, bundles, protected data and unsafe links can block an operation. A successful readback verifies a local flag, not server convergence.
- **Finder integration is optional.** Enable CloudOmit Finder in macOS extension settings, or use Finder’s Services menu. Both routes open a review in the host app. Menu placement, login items and availability depend on macOS and signing. Use the app if these integrations are unavailable.
- **On-device state.** Global progress uses public system notifications; file details are scoped to registered projects. Settings, paths, exceptions and up to 300 activity entries are local. Backups may include full file contents. No analytics, third-party server or iCloud password.

<details><summary>Rules panel</summary>

![Built-in rules with manual confirmation labels](docs/images/rules-en.png)

</details>

## Build & verify

Use Xcode 26+ with the macOS 26 SDK or newer and XcodeGen 2.41+. No third-party Swift dependencies. Run the CloudOmit scheme in Xcode after generating the project.

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES test
open CloudOmit.xcodeproj
```

[Validation & release commands](docs/Validation.md) · [100,000-file benchmark](docs/Performance.md) · [Architecture](docs/Architecture.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md)

## References

Independent implementation. Related projects and API references consulted for design, not runtime dependencies: [Apple Foundation](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [Cargo #16728](https://github.com/rust-lang/cargo/pull/16728) · [exclude-icloud-artifacts](https://github.com/amosavian/exclude-icloud-artifacts) · [SyncGlass](https://github.com/alberti42/SyncGlass).

CloudOmit is not affiliated with Apple. iCloud and macOS are trademarks of Apple Inc.
