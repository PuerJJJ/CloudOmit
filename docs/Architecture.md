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
  coalesced full, scoped, and adaptive event-only scans, filters events
  strictly inside excluded rows using cached excluded paths, applies
  `AutomationContext`, confirms manual, bulk, and specified-folder operations,
  records per-folder failures, queues at most one pending review request, and
  serializes changes through `busy`/`scanning`/`locked`. A background read-only
  scan does not disable folder actions; foreground mutation busy does, and a
  queued review re-resolves desired state before reopening confirmation.
- `CloudOmitApp.swift`, `ManagerView.swift`, `FolderViews.swift`,
  `RulesView.swift`, `TransfersView.swift`, `PreferencesView.swift`, and
  `DiscoveryView.swift` render state and collect choices. `FolderViews.swift`
  contains review/exclusion lists, bulk selection, the Failed view with
  retry/recheck actions, and bounded Activity history; `RulesView.swift`
  previews specified folders alongside rules. `GlassUI.swift` provides the
  optional translucent material and window configuration;
  `SafetyConsentView.swift` implements the blocking first-run notice. Login
  startup uses `SMAppService` and is unrelated to automatic exclusion.
- [`FinderBridge.swift`](../Sources/App/FinderBridge.swift) accepts the strict
  `cloudomit://review` URL shape and AppKit Services, resolves one local folder
  URL, and forwards it to review. [`FinderSync.swift`](../Sources/Finder/FinderSync.swift)
  only offers menu actions inside iCloud Drive, Documents, or Desktop and opens
  that review URL. Neither extension path writes exclusion state directly.

**中文：** App 层只负责界面、确认、批量选择、逐目录失败记录、窗口和调度；后台只读扫描不阻塞目录操作，前台变更进行中才阻塞，进行中最多排队一个复核请求并在恢复时按当前状态重新解析。Finder/Service 也只是发起复核请求，真正校验和修改都在 Core。

### Core target (`Sources/Core`)

- [`Library.swift`](../Sources/Core/Library.swift) defines `Library`, `Project`
  (including optional relative `specifiedFolders`), `LogEntry`, persisted
  `FolderFailure` records, root validation, `ScanResult.inspect` full/scoped
  scanning records, and private atomic JSON persistence. Older libraries
  without `folderFailures` get one bounded migration pass over retained history.
- [`Rules.swift`](../Sources/Core/Rules.swift) and
  [`Scanner.swift`](../Sources/Core/Scanner.swift) provide the curated rule
  catalog and read-only discovery. Rules match directories; evidence can come
  from self markers, sibling extensions, ancestor markers, or `CACHEDIR.TAG`.
  The scanner skips protected names/extensions, VCS/secret directories, bundles,
  packages, aliases, symlinks, and cloud placeholders, and prunes nested hits.
  `CacheScanner.specifiedFolder` treats an explicit project-relative path as a
  whole-folder manual target, never a glob or sibling-project match; it rejects
  symlink ancestors and unsafe path components and reports a protected item
  found in the tree. A scoped scan searches only overlapping paths and returns
  the nearest matched ancestor; an excluded specified parent covers its
  subtree. Directory enumeration opens directories with `open`/`fdopendir` and
  reads entries with `readdir`, using relative `fstatat` calls on the open
  directory descriptor instead of building a URL and prefetching Foundation
  resource keys for every entry. `EntryMetadata` computes file-type, dataless,
  placeholder, protected-name, and bundle-name flags once per entry from the
  `stat` data and its lowercased basename. Directory walks build child URLs and
  strings only when needed, and discovery skips `d_type` non-directory entries
  without an extra `lstat`; per-candidate cloud state is checked separately
  through `CloudSafety`.
- [`ICloudDiscovery.swift`](../Sources/Core/ICloudDiscovery.swift) detects
  active public iCloud locations (iCloud Drive, plus Documents and Desktop when
  ubiquitous) and scans for already-excluded known cache directories using the
  same scanner and public `CloudSafety.isExcluded`. Its result is read-only,
  bounded by a per-location entry budget (250,000 by default), and never
  persisted or applied automatically. Incomplete or failed locations are
  reported as display state only.
- [`Decisions.swift`](../Sources/Core/Decisions.swift) contains pure path
  containment, outermost-path reduction used by bulk review, and the
  `AutomationContext.decision` precedence table. It has no I/O.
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

**中文：** Core 不依赖 UI，分为只读发现、纯决策、安全写入、备份、事件监听与传输观测几层；指定目录按显式相对路径整树手动处理，扫描支持限定范围。目录遍历通过 `open`/`fdopendir`/`readdir` 与相对 `fstatat` 读取本地元数据，每条目只计算一次文件类型、未下载、占位、受保护名称和资源包名称标志，避免逐项创建 URL 和查询 Foundation 资源属性；所有变更仍走同一个安全入口。

## Default protection and decision flow

The safe defaults visible in code are:

- A new `Library` has zero projects. `Project.automatic` is `false`,
  `Project.specifiedFolders` has no entries, `Library.paused` is `false`, and
  `BackupMode.off` is the default.
- Adding a project calls `CloudSafety.validateRoot` and performs a read-only
  inspection. Existing eligible folders are recorded, not excluded.
- Specified folders are explicit project-relative paths previewed on Rules and
  reviewed in Local folders. Adding or removing one only updates that rule
  record (clearing baseline readiness and requesting a project scan); it never
  excludes or restores a folder by itself. Removing a specified rule leaves any
  existing exclusion in place. Specified-folder rows are always manual-only and
  require whole-folder confirmation, including source files and documents.
  Active specified trees are rechecked for protected content and recorded as a
  preflight failure when blocked.
- The curated catalog is conservative: only a small set of well-known cache
  rules is enabled by default without confirmation; most ecosystem rules,
  vendored dependencies, build products, broad patterns, and `CACHEDIR.TAG`
  handling require manual review. Custom globs and specified folders are
  manual-only, even on projects with automation enabled.
- Protection is applied both during discovery and again at write time.
  Sensitive names (VCS metadata, credentials, keys, databases), bundles/packages,
  symlink ancestors or external symlinks, hard links, special files, dataless
  items, shared items, unresolved conflicts, cross-volume paths, and changed
  identities stop or defer the operation. For a specified folder these checks
  cover the entire tree, not just a cache pattern match.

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

Rows whose rule starts with `/` are specified folders: `eligible` is false for
them, so they always remain in `review` and never enter automatic actions.
Automatic candidates also require an enabled built-in rule that is enabled by
default and does not require confirmation.

“Armed” requires the project's opt-in automatic flag, an unpaused library, an
active watcher, no pending uncertain full scan, and a ready baseline. A baseline
becomes ready only after a complete project scan with no scan issues. An
unreadable rule/managed candidate or an unreadable/missing specified folder
counts as an issue and clears readiness. A readable active specified folder
with protected content still yields a row and a preflight failure, and is not
auto-eligible. A failed automatic attempt adds the identity to the in-memory
`blockedAuto` set so it is not retried in a tight loop.

Manual restore is recorded before the filesystem call. `Project.record` removes
the managed entry and adds a persistent exception; `Project.exempts` covers the
path and overlapping descendants/ancestors. This exception survives restart
and takes precedence over repair/re-exclusion while `Library.json` is retained.

### Manual, bulk, specified-folder, and failure review

- Choosing **Exclude folder…**, a Finder/Service request, or selecting a
  non-rule folder inside a registered project resolves it through review. If it
  is not an enabled cache rule match, a valid explicit folder can proceed only
  as a manual specified-folder target, after the whole-folder warning and
  confirmation; it is then saved to `specifiedFolders` before the change.
- Bulk review accepts only selected rows that all currently have the same
  excluded state. Overlapping targets are reduced to outermost paths, and
  specified folders cannot be mixed with cache rows in one review. The UI
  selects caches only when a mixed result list is shown; specified folders are
  confirmed separately. `FolderList` computes one `FilterModel` snapshot per
  render from rows and failures (counts, visible rows, grouped reasons,
  patterns, and totals) and enforces homogeneous selection: adding a row of a
  different kind replaces a selection of the other kind, mixed-kind submit is
  disabled, and only visible rows with one excluded state can be submitted.
  One confirmation covers the batch, then each folder runs through `perform`
  sequentially. A per-folder failure is recorded and does not undo or stop
  other selected folders; a lock or failed state save stops further work.
- Operation failures and scan-time specified-folder preflight failures are
  stored in `Library.folderFailures` keyed by the target’s absolute path, with
  project ID, relative key, optional rule, requested direction, message, date,
  and an optional `preflight` marker. Runtime operations record
  exclusion/restore failures; scan-time specified checks record preflight
  failures. A non-preflight failure is not overwritten by a later successful
  scan; preflight state is replaced when the reason changes and cleared when
  the recheck passes.
- A failure clears when the folder operation succeeds, when the folder is found
  already in the requested state, or when its specified rule/project is
  removed. A successful project scan also prunes failure targets that are
  definitely missing (`lstat` reports `ENOENT`/`ENOTDIR`), while existing or
  unreadable targets retain their diagnostics. Clearing Activity does not clear
  folder failures or backups. The
  Activity log keeps at most the 300 newest entries; failure records are
  persisted separately and survive log rotation.

**中文：** 默认没有根目录，添加目录只读；自动处理需逐项目开启且基线完整。自定义规则和指定目录始终仅手动处理：规则页只预览指定路径，确认整目录前再次检查，受保护内容记为预检失败；移除规则不会恢复已有排除。`FolderList` 每次渲染只生成一次 `FilterModel` 快照，并限制选择为可见的同类型目录，提交时还要求所选目录处于同一排除状态；传输行在异步工具任务中检查访达定位目标，不阻塞每次 SwiftUI 渲染；批量选择仅处理同状态的最外层目标，指定目录与缓存分开确认，逐个执行并分别记录失败；失败记录独立于最多 300 条的活动中保存。已有、证据不足、状态不明或身份变化的目录进入人工复核，手动恢复例外优先。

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
3. **Validate and snapshot the tree.** The target must be active and fully
   materialized for exclusion. Manual exclusion may include already local-only
   or excluded descendants (and checks Finder `.DS_Store` metadata separately),
   but still validates the complete tree and refuses shared/unknown-sharing
   items, unresolved conflicts, incomplete downloads, placeholders, protected
   content, packages, hard links, special files, and unsupported links.
   Automatic exclusion requires every entry to be fully local and active, with
   known non-shared state, upload state known to be false, and no ongoing
   download; otherwise it refuses the operation. Valid internal relative
   symlinks are allowed and left untouched; external, absolute, or dangling
   links are rejected. Restore requires an excluded-local target, fully local
   contents, and a parent that remains synced and non-shared.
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

Specified-folder and bulk operations use this same transaction per folder.
Before automatically checking a cache, Workspace rechecks the enabled rule and
default/confirmation flags; before a specified-folder change it revalidates the
whole tree, requires the rule to remain listed, and rejects a blocked protected
item. A bulk confirmation is not a rollback group: each target succeeds or
fails independently and is recorded separately.

**中文：** 每次修改依次经过身份与路径校验、云状态分类、整树快照、可选备份、再次预检、写入系统标志、回读确认和写后复核；任何异常都失败关闭。手动排除可在活跃目标下包含已仅本机/已排除的子项，但整树仍拒绝共享、冲突、未下载、受保护内容、资源包、硬链接和不支持的链接；自动排除要求整树本地、活跃、非共享、未上传且未在下载。批量与指定目录对每个目录分别执行同一事务，一次确认不代表回滚组。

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
- Row changes maintain `excludedPaths` alongside `trackedPaths` and sorted row
  positions. Events strictly inside an already excluded tracked row are skipped
  during event intake; only an event on the row itself can matter (for example
  an external iCloud flag change). These cached sets only filter or schedule
  read-only work and never authorize a mutation.
- Scans are debounced for 2 s (after 12 s of continuous events the delay drops
  to 0.1 s). Pending full rescans wait until roughly 45 s after the previous
  full sweep. Event-driven incremental scans with only changed active rows are
  treated as event-only rescans and back off with bounded spacing
  (`min(10 s, 2 s × eventBurst)`, reset after 30 s without one); new
  directories, project/rule edits, full rescans, and explicit actions bypass
  that backoff. `eventBurst` is capped, and any project rescan or pending
  creation disables event-only classification for that pass.
- Only changed scopes are rescanned when a safe incremental scan is possible;
  `ScanResult.inspect(project, under:)` inspects explicit specified folders
  first, skips non-overlapping paths, and lets an excluded specified parent
  cover nested cache rows. Rule, custom-pattern, and specified-folder edits
  clear project readiness and force a full project scan. Uncertain batches and
  project-level requests also use a full scan.
- `busy` permits only one scan or foreground action at a time, while `scanning`
  distinguishes a read-only background scan from a foreground mutation.
  `blocksFolderActions` is true for lock, pending queued action, or non-scan
  busy, so background scanning leaves folder controls usable without allowing
  a second task. New signals arriving during a busy period set pending flags
  and are scheduled by `finished()`.
- New single-folder reviews, selection reviews, and rechecks arriving while
  `busy` are placed in one `PendingReview` slot; a second request is refused
  with a visible problem rather than replacing the first. When the scan
  finishes, `finished()` clears busy/scanning and resumes the queued request.
  A queued selection re-resolves the captured IDs against current rows and
  keeps only rows that still need the requested direction. If none remain, it
  reports a visible message and does not open confirmation; otherwise the
  confirmation uses the remaining current rows. Single reviews and rechecks
  re-enter the normal review path, which revalidates project containment, rule
  state, and safety before any change. `stop()` clears the queued request.
- A project scan saves updated `seen`/`knownIdentities` state and preflight
  failures before executing queued actions; each action rechecks pause, lock,
  and pending-full state, and project save failure stops further work.

Startup loads `Library.json`, validates registered identities and starts monitoring.
The first scan previews existing items; only eligible, explicitly enabled same-identity repairs may run at startup. If state cannot be
loaded, `locked` disables all changes. If a save fails, the watcher stops and
automation remains locked to avoid acting from unrecorded state. Removing a
project stops its watcher and clears its rows/rules/specified folders/failures
in app state, but does not undo exclusions already applied by iCloud. Quitting
calls `Workspace.stop()`, cancels deferred work, stops FSEvents, and clears
transfer state; it also does not reverse exclusions.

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
  and scrollable. `RulesView` builds one `DisplaySnapshot` per body pass
  (search filtering, sorted specified folders, family grouping, and enabled
  built-in count) and renders it in a `LazyVStack`; predefined presets are
  computed once, and adding a specified folder clears an active search so the
  new row is visible.
- `FolderList` builds its single `FilterModel` snapshot per render rather than
  recomputing filters per control, and normalizes list/toggle selection to
  visible rows of one kind; submission additionally requires one excluded
  state. Transfer rows perform the Finder-reveal existence check in an
  asynchronous utility task instead of blocking each SwiftUI render. `DiscoveryPanel` computes
  its exclusion summary in one pass over discovered exclusions while excluding
  tracked paths, uses saturating totals, renders at most four rows in a
  separate `Equatable` list view plus a remaining count, and uses
  `ViewThatFits` for location chips. `PreferencesView` is split into focused
  section subviews (General, Backup, Login Item, Notifications, Finder,
  Permissions & Help, About) with local state; backup-folder and Finder status
  refresh on appear/activation and only assign state when changed.
- `GlassUI.swift` configures the window as transparent for native
  behind-window material or classic opaque, honors Reduce Transparency, and
  keeps a translucent fallback fill behind macOS 26 glass cards. `PreviewExport`
  is compiled in Debug only and never reads real project or account data.

**中文：** FSEvents 只负责提示；丢失、根变化和异常事件会升级为全量重扫，只有严格的新建目录事件可参与自动处理。行状态变化时同步维护 `excludedPaths`，已排除行内部的纯子项事件会被过滤，只有行本身的事件才可能相关；这些缓存集合只用于过滤和调度只读工作，绝不授权修改。仅含活跃行变化的事件型增量扫描会按 `eventBurst` 做有上限的退避（上限 10 秒，30 秒无此类扫描后重置），新建目录、规则/项目改动、全量重扫和显式操作不适用退避；待处理全量重扫仍等待约 45 秒。安全时仅重扫变更范围；规则、自定义模式或指定目录改动会清除基线并触发项目全量重扫；已排除的指定父目录覆盖其嵌套缓存。`busy` 同时覆盖扫描与前台操作，`scanning` 区分后台只读扫描，因此目录操作只在锁定、已有排队复核或前台变更时才禁用。进行中最多排队一个复核请求；恢复时选中项会按当前行状态重新解析，只保留仍需执行所选方向的行；若没有剩余目标则给出提示而不打开确认，否则确认框只包含剩余的当前行，再走正常的安全复核路径。重启会作废旧回调，暂停只停止自动操作，退出或移除监控都不会自动恢复已排除目录。首次启动先经安全提示确认；自动发现仅使用公开属性与有上限的只读扫描，不落盘、不自动更改。传输进度更新只重绘对应子视图，规则页在后台扫描时仍可滚动和修改；规则页用单次 `DisplaySnapshot` 与懒加载列表，发现摘要单次遍历并最多显示 4 行，设置页拆分为多个局部状态子视图。

## Persistent state and privacy

`Library.json` is the only project/history database. It is stored at
`~/Library/Application Support/CloudOmit/Library.json`, written atomically with
the parent directory created as `0700` when needed and the file set to `0600`.
Load/save reject symlinked state paths, and save rejects a
ubiquitous/cloud-synced parent. The file contains:

- project absolute URLs and stable root identities;
- selected/custom rules, relative `specifiedFolders`, and `automatic`;
- `seen`, `knownIdentities`, `managed`, and persistent `exceptions`;
- `folderFailures`, keyed by target absolute path, with project ID, relative
  key, optional rule, optional requested direction, message, date, and optional
  preflight marker;
- global `paused` and backup mode; and
- up to 300 newest log entries, including messages, failure status, and an
  optional backup URL.

Those fields reveal folder names, paths, project structure, failure text, and
which copies exist. Backups can contain full file contents and are equally
sensitive. The 300-entry Activity history is bounded; `folderFailures` is
persisted separately (one record per target path) so failure state survives log
rotation and **Clear all history**. Clearing Activity keeps backups and
unresolved folder failures. A legacy library without `folderFailures` gets one
migration replay over the retained newest-first log; it disambiguates absolute
paths when available, does not guess ambiguous projects, and does not revive an
error after a later success for the same unique project/key. An explicitly
empty failure map stays empty.

Runtime fields (`rows`, readiness dates, changed/new sets, blocked identities,
tracking generation) are intentionally not persisted and are rebuilt after
restart; persistent exceptions, managed identities, specified folders, and
folder failures are retained.

The monitor subscribes to public `Progress` notifications beneath the current
user's `~/Library/Mobile Documents` while running (the subscription covers that
iCloud root, not only selected project roots). It keeps aggregate progress separate
and limits file rows and bounded metadata inspection to registered project paths,
with fixed in-memory caps on tracked roots, files, fingerprints, and per-tick
scan work. Its readings and fingerprints stay in memory, expire, and are cleared
by `stop()`; they are not written to `Library.json`. The app code contains no
telemetry, upload endpoint, or Apple-account/credential handling. Its only
external URL is a user-opened link to the project release page.

**中文：** `Library.json` 会保存真实路径、规则、相对指定目录、管理身份、恢复例外、逐目录失败记录和最多 300 条活动记录，备份还会保存文件内容，均属于敏感本地数据。活动记录有上限；`folderFailures` 按目标绝对路径单独持久化，不受日志轮转或“清空全部活动”影响，清空活动仍保留备份和未解决失败。Progress 订阅覆盖整个 iCloud 根而非仅所选项目；传输观测及基线等运行态只在内存中，有固定上限，退出时清理，不写入数据库或上传。

## Failure and trust boundaries

- Finder/Service URLs, chosen folders, custom patterns, specified-folder paths,
  filesystem metadata, iCloud attributes, and FSEvents are untrusted inputs.
  The Core layer revalidates them rather than trusting UI state. A queued
  review is only a deferred request: its selection is re-resolved against
  current rows and revalidated for rule, containment, and safety state before
  confirmation or mutation, and cached excluded/tracked path sets only filter
  events or schedule scans.
- The safety transaction reduces time-of-check/time-of-use races by snapshotting,
  rechecking after backup, and validating again after the write; it does not
  claim atomicity across iCloud. A reported verification failure means the
  eventual state is unknown even if the local API call succeeded once.
- A per-folder failure is diagnostic state, not a rollback or proof that the
  filesystem is unchanged. Preflight and backup failures happen before mutation;
  write, readback, and post-write verification failures may leave state changed
  or unknown. In a bulk confirmation, successful siblings are not reverted when
  another target fails.
- Specified-folder rules never authorize automatic changes, and removing a
  rule, removing a project, quitting, or clearing Activity never restores an
  existing iCloud exclusion or deletes backups.
- Exclusion may remove cloud and other-device copies. Restore requeues current
  local content but cannot recover historical or already-removed versions.
- A local CloudOmit backup is an additional safeguard, not an independent
  backup, version history, or rollback guarantee. Activity and failure history
  are bounded diagnostics, not an audit ledger or file version history.

**中文：** 所有外部输入（包括显式选择的目录和指定目录路径）都要在 Core 重新校验；排队复核只是延迟请求，恢复时会按当前行重新解析并再次检查规则、归属和安全状态；缓存的已排除/已跟踪路径集合只用于事件过滤或扫描调度。即便系统写调用成功，未通过回读和写后复核仍视为失败。逐目录失败记录只是诊断状态，不代表回滚或文件未变：预检/备份失败发生在写入前，写入、回读或写后复核失败时状态可能已改变或未知；批量操作中个别成功目录不会因其他目录失败而回滚。指定目录规则从不授权自动更改；移除规则或项目、退出、清空活动都不会恢复已有排除或删除备份。排除可能移除云端或其他设备副本，恢复也不会找回历史版本；活动记录有固定上限，失败记录按路径单独保存，二者都是诊断信息而非审计账本。
