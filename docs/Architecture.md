# CloudOmit Architecture

English | [简体中文](#简体中文)

CloudOmit is a macOS 14+ menu-bar utility that changes the iCloud exclusion
state of explicitly managed subfolders. It does not move directories, rewrite
file contents, or replace projects with symlinks. Its architecture is built
around one rule: discovery and hints may be heuristic, but every state change
must pass a fail-closed Core safety transaction.

## Module boundaries

```text
CloudOmit (SwiftUI/AppKit app)
  Workspace (@MainActor) ──────┐
  Views / FinderBridge           │
                                 ▼
CloudOmitFinder (Finder Sync) ──► review request (cloudomit://) ──► Workspace

CloudOmitCore (static library)
  Library / Project state
  Rules + CacheScanner (read-only discovery)
  Decisions (pure eligibility/precedence)
  CloudSafety + CloudSafetyEngine (validation and mutation)
  ICloudDiscovery (read-only location and existing-exclusion detection)
  BackupStore (verified local copies)
  FolderWatcher (FSEvents adapter)
  TransferMonitor (observational progress)
```

### App target (`Sources/App`)

- [`Workspace.swift`](../Sources/App/Workspace.swift) is the `@MainActor`
  coordinator. It owns UI-visible state, loads/saves `Library`, schedules
  coalesced scans, applies `AutomationContext`, confirms manual operations, and
  serializes changes through `busy`/`locked`.
- `CloudOmitApp.swift`, `ManagerView.swift`, `FolderViews.swift`,
  `RulesView.swift`, `TransfersView.swift`, `PreferencesView.swift`, and
  `DiscoveryView.swift` render state and collect choices. `GlassUI.swift`
  provides the optional translucent material and window configuration;
  `SafetyConsentView.swift` implements the blocking first-run notice. Login
  startup uses `SMAppService` and is unrelated to automatic exclusion.
- [`FinderBridge.swift`](../Sources/App/FinderBridge.swift) accepts the strict
  `cloudomit://review` URL shape and AppKit Services, resolves one local folder
  URL, and forwards it. [`FinderSync.swift`](../Sources/Finder/FinderSync.swift)
  only offers menu actions inside iCloud Drive, Documents, or Desktop and opens
  that review URL. Neither extension path writes exclusion state directly.

**中文：** App 层只负责界面、确认、窗口和调度；Finder/Service 也只是发起复核请求，真正校验和修改都在 Core。

### Core target (`Sources/Core`)

- [`Library.swift`](../Sources/Core/Library.swift) defines `Library`, `Project`,
  `LogEntry`, root validation, scanning records, and private atomic JSON
  persistence.
- [`Rules.swift`](../Sources/Core/Rules.swift) and
  [`Scanner.swift`](../Sources/Core/Scanner.swift) provide the curated rule
  catalog and read-only discovery. Rules match directories; evidence can come
  from self markers, sibling extensions, ancestor markers, or `CACHEDIR.TAG`.
  The scanner skips protected names/extensions, VCS/secret directories, bundles,
  packages, aliases, symlinks, and cloud placeholders, and prunes nested hits.
  Directory enumeration uses local `lstat` metadata and does not request
  iCloud URL attributes for every file; per-candidate cloud state is checked
  separately through `CloudSafety`.
- [`ICloudDiscovery.swift`](../Sources/Core/ICloudDiscovery.swift) detects
  active public iCloud locations (iCloud Drive, plus Documents and Desktop when
  ubiquitous) and scans for already-excluded known cache directories using the
  same scanner and public `CloudSafety.isExcluded`. Its result is read-only,
  bounded by an entry budget, and never persisted or applied automatically.
- [`Decisions.swift`](../Sources/Core/Decisions.swift) contains pure path
  containment and the `AutomationContext.decision` precedence table. It has no
  I/O.
- [`Safety.swift`](../Sources/Core/Safety.swift) exposes `CloudSafety.identity`,
  `validateRoot`, `isExcluded`, and `change`. `CloudSafetyEngine` performs all
  filesystem/iCloud checks and the mutation transaction. A protocol backend
  separates live macOS APIs from deterministic tests.
- [`BackupStore.swift`](../Sources/Core/BackupStore.swift) creates and verifies
  optional local backups. It snapshots source and destination, checks the
  relative manifest, permissions, links, file sizes and bytes, and rejects
  cloud destinations, root symlinks, source changes, and destination tampering.
- [`FolderWatcher.swift`](../Sources/Core/FolderWatcher.swift) wraps FSEvents and
  classifies batches into changed paths, strictly new directories, and a
  full-rescan signal.
- [`TransferMonitor.swift`](../Sources/Core/TransferMonitor.swift) observes
  public `Progress` notifications and URL resource state. Its output is
  deduplicated, bounded, in-memory feedback rather than an exact job ledger.

**中文：** Core 不依赖 UI，分为只读发现、纯决策、安全写入、备份、事件监听与传输观测几层；所有变更走同一个安全入口。

## Default protection and decision flow

The safe defaults visible in code are:

- A new `Library` has zero projects. `Project.automatic` is `false`,
  `Library.paused` is `false`, and `BackupMode.off` is the default.
- Adding a project calls `CloudSafety.validateRoot` and performs a read-only
  inspection. Existing eligible folders are recorded, not excluded.
- The curated catalog is conservative: only a small set of well-known cache
  rules is enabled by default without confirmation; most ecosystem rules,
  vendored dependencies, build products, broad patterns, and `CACHEDIR.TAG`
  handling require manual review. Custom globs are opt-in and always require
  confirmation, even on projects with automation enabled.
- Protection is applied both during discovery and again at write time.
  Sensitive names (VCS metadata, credentials, keys, databases), bundles/packages,
  symlink ancestors or external symlinks, hard links, special files, dataless
  items, shared items, unresolved conflicts, cross-volume paths, and changed
  identities stop or defer the operation.

After scanning, [`Workspace.swift`](../Sources/App/Workspace.swift) evaluates each
row with `AutomationContext.decision`:

| Highest matching condition | Decision |
| --- | --- |
| Restore exception or currently excluded | `skip` |
| Not armed, no settled baseline, not auto-eligible, or no current identity | `review` |
| Previously managed path with the same recorded identity | `repair` |
| Different identity for a previously managed path | `review` |
| Strictly new path, never seen, in an armed project | `exclude` |
| Everything else | `review` |

“Armed” requires the project's opt-in automatic flag, an unpaused library, an
active watcher, no pending uncertain full scan, and a ready baseline. A baseline
becomes ready only after a complete project scan with no inspection failures.
A failed automatic attempt adds the identity to the in-memory `blockedAuto`
set so it is not retried in a tight loop.

Manual restore is recorded before the filesystem call. `Project.record` removes
the managed entry and adds a persistent exception; `Project.exempts` covers the
path and overlapping descendants/ancestors. This exception survives restart
and takes precedence over repair/re-exclusion while `Library.json` is retained.

**中文：** 默认没有根目录，添加目录只读；自动处理需逐项目开启且基线完整。自定义规则始终需要确认；已有、证据不足、状态不明或身份变化的目录进入人工复核，手动恢复例外优先。

## Safety write transaction

`CloudSafety.change(root:target:identity:excluding:automatic:backup:)` is the
only production path that changes `ubiquitousItemIsExcludedFromSync`. Its
transaction is:

1. **Containment and identity.** Normalize URLs, validate the root against an
   allowed iCloud base (`com~apple~CloudDocs`, Documents, or Desktop), require a
   strict descendant on the same device, reject symlink components, sensitive
   names, packages, and dataless items, then match the caller's expected
   `dev-ino-birth` identity.
2. **Classify current cloud state.** Already-target items are a no-op; active
   versus excluded-local states must be unambiguous. Restore additionally
   requires the parent to remain synced. Shared items and unresolved conflicts
   stop the operation.
3. **Validate and snapshot the tree.** Manual and automatic exclusion require a
   fully local, active tree. Automatic exclusion refuses anything already
   uploaded, still downloading, or not provably local. Validation covers every
   entry, same-volume identity, links, permissions/type, protected content, and
   special files.
4. **Optional backup.** `off` skips copies. `manual` copies only non-automatic
   operations. `always` copies every operation. Backup failure prevents the
   state change.
5. **Preflight again.** After a backup (which takes time), revalidate root and
   target chain, identity, cloud classification, and the complete tree snapshot.
   Any change aborts before mutation.
6. **Mutate only the cloud flag.** Set
   `URLResourceValues.ubiquitousItemIsExcludedFromSync` on the target.
7. **Confirm by readback.** Poll iCloud attributes until the final state is
   confirmed (production defaults: 40 attempts, 0.5 s apart). Failure returns
   `verificationFailed`, with the backup URL when one exists.
8. **Verify afterward.** Revalidate root/chain identities and compare the
   post-change tree structurally with the pre-change snapshot. Any discrepancy
   is reported as failed verification even if the write call returned success.

Backups are created under `~/Library/Application Support/CloudOmit/Backups` in
unique `0700` directories. They are local-only, reject known iCloud/cloud
locations, copy to exclusive destinations, and verify both the exact manifest
and regular-file bytes.

**中文：** 每次修改依次经过身份与路径校验、云状态分类、整树快照、可选备份、再次预检、写入系统标志、回读确认和写后复核；任何异常都失败关闭。

## FSEvents and runtime state lifecycle

[`FolderWatcher.swift`](../Sources/Core/FolderWatcher.swift) creates an
`FSEventStream` from `kFSEventStreamEventIdSinceNow` with file events, watch-root
events, CF types, and 0.1 s latency. It records each root's logical and resolved
paths, maps physical events back to the caller's path, classifies on a private
utility queue, and delivers accepted batches on the main queue.

Classification rules:

- Events outside the roots and `HistoryDone` are ignored; flags for duplicate
  paths are ORed.
- `MustScanSubDirs`, user/kernel drops, event-ID wrap, root changed, mount,
  unmount, malformed batches, or overflow past the per-batch limits force a
  full rescan and suppress new-directory claims.
- A path counts as a new directory only for an explicit `Created + IsDir` event
  whose flags are limited to creation and benign metadata changes. Renames,
  clones, removals, links, or ambiguous flags never qualify.
- Directories created before a watcher started are removed from the
  new-directory set. Stopping or restarting deactivates the old session and
  synchronizes its callback queue, so queued callbacks cannot reach a new
  generation.

[`Workspace.swift`](../Sources/App/Workspace.swift) adds application-level
coalescing:

- Each watcher start/restart gets a new `trackingGeneration`; callbacks from an
  old generation are ignored.
- New paths are accepted only while watching, unpaused, not busy, with a ready
  baseline and project automation enabled. Pause disables automatic actions,
  not read-only observation.
- Event bursts are reduced to tracked ancestors or outermost paths. Over 96
  changed candidates, or any uncertain batch, promotes the work to a full scan.
- Scans are debounced for 2 s (after 12 s of continuous events the delay drops
  to 0.1 s). Pending full rescans wait until roughly 45 s after the previous
  full sweep.
- `busy` permits only one scan/action task at a time. New signals arriving
  during it set pending flags and are scheduled by `finished()`.
- A project scan saves updated `seen`/`knownIdentities` state before executing
  queued actions; each action rechecks pause, lock, and pending-full state.

Startup loads `Library.json`, validates registered identities and starts monitoring.
The first scan previews existing items; only eligible, explicitly enabled same-identity repairs may run at startup. If state cannot be
loaded, `locked` disables all changes. If a save fails, the watcher stops and
automation remains locked to avoid acting from unrecorded state. Removing a
project stops its watcher and clears its rows/rules/exceptions in app state, but
does not undo exclusions already applied by iCloud. Quitting calls
`Workspace.stop()`, cancels deferred work, stops FSEvents, and clears transfer
state; it also does not reverse exclusions.

### Startup gate, discovery, and rendering isolation

- [`CloudDelegate`](../Sources/App/CloudOmitApp.swift) requires the
  `safetyNoticeAccepted.v1` preference before calling `Workspace.start()`.
  Until the checkbox is confirmed, the menu bar shows a shield and pending
  panel, Finder/Service requests are queued, and no watcher, project scan,
  discovery scan, or exclusion runs. Quitting from the notice changes nothing.
- After consent, `Workspace.refreshDiscovery()` reads active locations on the
  main actor (constant-time public resource checks) and runs
  `ICloudDiscovery.discover()` on a utility detached task. Results are
  display-only, in-memory, generation-checked, and cancellable in `stop()`.
- `ManagerView` no longer observes `TransferMonitor` as a whole. Only the
  transfer summary and Transfers page use small observed subviews, so frequent
  progress updates do not rebuild the Rules page. Rule changes are serialized
  through `pendingFull` while a scan is active; the Rules list stays enabled
  and scrollable. `RulesView` uses a regular `VStack` of its fixed 97-row
  catalog rather than a nested lazy layout.
- `GlassUI.swift` configures the window as transparent for native
  behind-window material or classic opaque, honors Reduce Transparency, and
  keeps a translucent fallback fill behind macOS 26 glass cards. `PreviewExport`
  is compiled in Debug only and never reads real project or account data.

**中文：** FSEvents 只负责提示；丢失、根变化和异常事件会升级为全量重扫，只有严格的新建目录事件可参与自动处理。重启会作废旧回调，暂停只停止自动操作，退出或移除监控都不会自动恢复已排除目录。首次启动先经安全提示确认；自动发现仅使用公开属性与有上限的只读扫描，不落盘、不自动更改。传输进度更新只重绘对应子视图，规则页在后台扫描时仍可滚动和修改。

## Persistent state and privacy

`Library.json` is the only project/history database. It is stored at
`~/Library/Application Support/CloudOmit/Library.json`, written atomically with
the parent directory created as `0700` when needed and the file set to `0600`.
Load/save reject symlinked state paths, and save rejects a
ubiquitous/cloud-synced parent. The file contains:

- project absolute URLs and stable root identities;
- selected/custom rules and `automatic`;
- `seen`, `knownIdentities`, `managed`, and persistent `exceptions`;
- global `paused` and backup mode; and
- up to 300 recent log entries, including messages, failure status, and an
  optional backup URL.

Those fields reveal folder names, paths, project structure, and which copies
exist. Backups can contain full file contents and are equally sensitive.
Runtime fields (`rows`, readiness dates, changed/new sets, blocked identities,
tracking generation) are intentionally not persisted and are rebuilt after
restart; persistent exceptions and managed identities are retained.

The monitor subscribes to public `Progress` notifications beneath the current
user's `~/Library/Mobile Documents` while running (the subscription covers that
iCloud root, not only selected project roots). It keeps aggregate progress separate
and limits file rows and bounded metadata inspection to registered project paths.
Its readings and
fingerprints stay in memory, expire, and are cleared by `stop()`; they are not
written to `Library.json`. The app code contains no telemetry, upload endpoint,
or Apple-account/credential handling. Its only external URL is a user-opened
link to the project release page.

**中文：** `Library.json` 会保存真实路径、规则、管理身份、恢复例外和最多 300 条记录，备份还会保存文件内容，均属于敏感本地数据。Progress 订阅覆盖整个 iCloud 根而非仅所选项目；传输观测及基线等运行态只在内存中，退出时清理，不写入数据库或上传。

## Failure and trust boundaries

- Finder/Service URLs, custom patterns, filesystem metadata, iCloud attributes,
  and FSEvents are untrusted inputs. The Core layer revalidates them rather than
  trusting UI state.
- The safety transaction reduces time-of-check/time-of-use races by snapshotting,
  rechecking after backup, and validating again after the write; it does not
  claim atomicity across iCloud. A reported verification failure means the
  eventual state is unknown even if the local API call succeeded once.
- Exclusion may remove cloud and other-device copies. Restore requeues current
  local content but cannot recover historical or already-removed versions.
- A local CloudOmit backup is an additional safeguard, not an independent
  backup, version history, or rollback guarantee.

**中文：** 所有外部输入都要在 Core 重新校验；即便系统写调用成功，未通过回读和写后复核仍视为失败。排除可能移除云端或其他设备副本，恢复也不会找回历史版本。
