# CloudOmit User Guide

English | [简体中文](Guide.zh-CN.md)

**Version:** CloudOmit 0.2.0 · macOS 14 or later<br>
**License:** MIT<br>
**Project and releases:** [GitHub releases](https://github.com/PuerJJJ/CloudOmit/releases)

CloudOmit is an independent macOS utility for deliberately excluding selected
folders in iCloud Drive or iCloud-synced Desktop and Documents locations from
iCloud synchronization. This guide explains the safety model, everyday
workflow, recovery limits, and common problems.

> **Version 0.2.0:** This guide covers the released v0.2.0 app, including
> manually specified whole-folder targets, multi-select batch actions and list
> filters, and persistent per-folder failure/preflight records with retry.
> Historical notes identify behavior that was not yet present in v0.1.2.

> **Before you begin:** exclusion is a cloud-state change. Excluding a folder
> may remove its cloud copy and the copy available on other devices. A later
> restore can requeue the folder, but it is not a recovery of earlier versions.
> Keep an independent backup of anything you cannot afford to lose.

## 1. What CloudOmit does

CloudOmit works only with project folders you explicitly register. It is
designed to omit eligible cache subfolders from iCloud rather than move the
project, replace it with a symlink, or exclude the project root. It does not
move project directories, create symlinks, or act as a general file deleter,
archive, version-history tool, or backup service.

Important defaults and boundaries:

- CloudOmit starts with **zero selected roots**. With no selected root, it has
  no folder scope in which to act.
- The first launch does not change folders. Existing candidates
  require manual confirmation.
- There are two kinds of manual targets: a cache folder matched by an enabled
  rule, and a **specified folder**—an exact project-relative path such as
  `/App` that covers that folder and its whole tree. Specified folders are
  never automatic and are never interpreted as globs.
- Before anything is monitored or changed on a fresh installation, a blocking
  safety notice explains the risks. CloudOmit starts only after you check the
  acknowledgement and continue; choosing Quit leaves the system untouched.
- CloudOmit automatically detects active iCloud sync locations (iCloud Drive,
  plus Documents and Desktop when Desktop & Documents sync is enabled) with
  public URL resource values. It also performs a **read-only** search for
  known cache folders that macOS already marks as excluded. Detection never
  adds a project, excludes, or restores anything automatically.
- A project root must be a strict subfolder of iCloud Drive, or of an
  iCloud-synced Desktop or Documents location. The iCloud containers
  themselves cannot be roots.
- A project may be a source repository that contains `.git` or another
  protected metadata directory. Registration is read-only and does not exclude
  the project. Scanning skips `.git` and other protected paths, and only a
  strict descendant cache subfolder can become a target.
- A rule-matched candidate must match an enabled cache rule for that project,
  and every target (including a specified folder) must pass CloudOmit's checks
  for its whole tree. It must be fully present locally, not
  shared, free of unresolved conflicts, and free of protected sensitive
  content, package bundles, hard-linked files, external symbolic links, or
  other unsupported items. Uncertain or unsynchronized cases are refused or
  sent to review.
- Automation is opt-in. It is separate from starting the app at login.
- If exclusion or restoration is interrupted, do not assume it finished.
  Check the result in CloudOmit and in iCloud before changing anything else.

Exclusion is intentionally conservative, but it is not risk-free. A manual
exclusion may proceed when a cloud copy already exists, even if optional upload
information is unavailable; iCloud may then remove that copy and the copy on
other devices. Automatic exclusion is stricter and requires a known absent
cloud copy throughout the candidate tree. A restore asks iCloud to process the
current local content again; it cannot recreate a historical version or
recover content that another device removed.

## 2. Install and verify the app

CloudOmit 0.2.0 is distributed as a universal build for Apple silicon and
Intel Macs in DMG and ZIP form. Obtain it only from the project's release page.

The release is **ad hoc signed and not notarized by Apple**. macOS may therefore
block the first launch with a Gatekeeper warning. This is a property of the
distribution, not proof that the download is safe.

1. Download the release artifact from the project page.
2. Compare its SHA-256 digest with `SHA256SUMS.txt` published with that same
   release. The release includes both a universal DMG and ZIP. For example:

   ```sh
   shasum -a 256 /path/to/CloudOmit-release-file
   ```

   The exact downloaded filename may differ between DMG and ZIP releases.
3. Proceed only if the checksum matches and you trust the published project and
   artifact.
4. After installing the app, try to open it once. If macOS blocks launch, use
   **System Settings > Privacy & Security > Open Anyway** for CloudOmit
   (wording varies by macOS version), and authenticate, only after you have
   verified the checksum and chosen to trust the build.

Do not disable Gatekeeper, System Integrity Protection, or any other macOS
security protection to run CloudOmit. Do not remove quarantine or security
metadata with terminal commands as a workaround. If you cannot verify the
download or are not comfortable with an ad hoc signed build, do not run it.

CloudOmit requires macOS 14 or later.

## 3. First launch, window layout, and permissions

CloudOmit has a menu bar item (`MenuBarExtra`) for quick at-a-glance access and
a management window with a sidebar. The menu bar item summarizes status; use
the sidebar to review scopes, decisions, and settings.

### First-run safety notice

CloudOmit is intended for people who can tell source code and important
documents from rebuildable caches. If you do not understand iCloud exclusions
or cannot judge whether a folder can be rebuilt, do not use this tool. A
blocking notice appears before monitoring starts. It explains that iCloud may
remove cloud and other-device copies, that restore cannot bring back history,
and that backups are off by default. The Continue button stays disabled until
the acknowledgement checkbox is selected. Nothing is scanned or changed before
that confirmation. The menu bar item shows a shield and routes to the notice
while confirmation is pending.

### Menu bar display and icons

The default **Menu Bar Display** is **Speed + % + Items**. It shows a smaller
monospaced metric line, for example `↓ 1.2 MB/s · 72% · 162` for a download or
`↑ 2.2 MB/s · 72% · 162` for an upload; when both directions are active, both
speeds appear. The item count is the batch total reported by macOS, **not the
number of files remaining**, and the speed is the system-reported transfer
rate. You can switch to Icon Only, Percentage, Transfer Speed, or Item Count
in Settings > General.

The menu bar icon distinguishes states: `icloud.and.arrow.up` while uploading,
`checkmark.icloud.fill` briefly when an upload finishes, and
`icloud.and.arrow.down` while downloading. Error or stalled evidence shows an
exclamation icon; paused rules show a pause icon; a refresh returns to the
idle iCloud icon. A finished icon only reflects locally observed progress, not
confirmation that every device has the file.

### Window material

In **Settings > General > Window Material**, choose **Translucent Glass**
(default) to let the desktop show through a frosted window and glass cards, or
**Classic Opaque** for a solid window. Appearance (System, Light, Dark) is set
separately. If macOS Accessibility has **Reduce Transparency** enabled,
CloudOmit automatically uses the opaque appearance. Real glass uses native
materials; every README screenshot uses the same solid white backdrop behind
the window.

### Sidebar areas

| Area | What it is for |
| --- | --- |
| **Overview** | Current status, totals, detected iCloud locations, existing exclusions found read-only, and items needing attention. |
| **Transfers** | Observed transfer activity and progress. |
| **Projects** | Registered project roots and each project's automatic-exclusion switch. |
| **Local folders** | Review, excluded, exception, and failed folders, with status counts for the current project scope, filters, multi-select, and batch exclude/restore . |
| **Rules** | Built-in detection rules, custom manual patterns, and specified folders for the selected project. |
| **Activity** | The local record of actions and errors. |
| **Settings** | Preferences, login item, backup mode, permissions help, and integrations. |

Control wording can vary with the macOS version and app state. Rely on the
meaning above rather than assuming an unshown button or automated action.

The Rules list scrolls independently and its toggles remain usable while a
background project check continues. A rule change is saved immediately and
requests a follow-up scan; it does not mean an old scan is still blocking the
window. Rule controls are disabled only when local settings are locked. The
**Recommended**, **Enhanced**, and **Strongest** presets set the built-in
selection in one click (11, 83, and 97 rules); presets do not bypass
confirmation for rules marked **Confirm first** and keep custom patterns and
specified folders. The same page shows **Specified folders** and **Custom
patterns** cards and an **Add rule** bar accepting an absolute folder path,
**Choose folder…**, or a folder-name pattern.

### Permissions and integrations

Grant only the access that macOS says is needed for a feature you intend to
use. Permissions are controlled in macOS, and CloudOmit should continue to
fail closed or defer an action when required access is missing.

- **File and iCloud access:** macOS may ask for access to the folders or
  services CloudOmit needs to inspect or manage. Approve only a scope you have
  reviewed. For project inspection and changes, CloudOmit accesses only the
  roots you select. Its Transfers view uses public iCloud `Progress`
  publications and file observations, with file-level rows limited to
  registered projects; aggregate progress reported at the iCloud root is shown
  separately. If macOS blocks a folder, allow CloudOmit in **Files & Folders**;
  do not grant extra access merely because an unrelated prompt appears.
- **Open at login:** CloudOmit uses `SMAppService` for login-item behavior.
  Turning this on starts the app after login; it does **not** opt you into
  automatic exclusion.
- **Finder Sync:** the Finder Sync extension is best-effort. macOS may require
  you to enable it in System Settings or Extensions, and it may not be offered
  in every Finder context. Its Exclude action still requires the folder to be
  a strict descendant of a registered project and to match that project's
  enabled rules; Restore is available for an already excluded directory. Every
  request opens a review and still requires confirmation. If the extension is
  unavailable, use the main app.
- **Services:** macOS Services can expose a context action when Finder offers
  it. Availability depends on macOS and the selected item. Services are a
  convenience, not a guarantee that every context is eligible, and they follow
  the same rule matching, confirmation, and safety checks as the main window.
- **Notifications:** notification access is requested only when you turn on
  notifications in Settings and can be changed later in macOS. Clicking a
  prolonged-no-progress notification opens **Transfers**; delivery and banner
  style still depend on macOS settings.

CloudOmit uses public macOS and Foundation interfaces: local filesystem
metadata, URL resource values for iCloud state (including the excluded-from-
sync property), and the public `Progress` subscription and observation APIs
for transfer activity. It does not edit private iCloud databases or use
undocumented Apple interfaces, and it does not send folder paths or transfer
data to a CloudOmit server. iCloud remains responsible for synchronization,
upload/download, and removing cloud copies.

Do not grant a permission merely because it is requested. If a request or
integration is unexpected, decline it, quit CloudOmit, and verify the download.

## 4. Safe management workflow

### Before selecting a root

1. Confirm the folder is inside iCloud Drive or an iCloud-synced Desktop or
   Documents location, and that you intend the selected cache folder to stop
   synchronizing through iCloud.
2. Make sure the folder and everything needed inside it are fully local, not
   online-only placeholders.
3. Confirm it is not shared and does not contain another person's data. Choose
   a cache or build subfolder, not source code or secrets, as the target. A
   registered project may be a Git working tree containing `.git`; `.git`,
   other protected metadata, secrets, package bundles, and unsupported links
   are skipped or protected, and the project root is never the target.
4. Keep an independent backup if the contents matter. CloudOmit's optional
   backup is an additional safeguard, not a replacement for Time Machine,
   versioned source control, or an off-device backup.
5. Close applications that are writing to the folder and let existing iCloud
   activity settle.

### Selecting and reviewing

Select the project folder you want to inspect as a root. A project root may
contain `.git` and other protected files; CloudOmit only scans beneath it for
rule matches and will not exclude the root itself. Only strict descendants can
be targets, so choose the smallest useful project scope rather than a broad
parent merely for convenience.

Existing folders are not changed just because the app launched or a root was
added. Review the proposed scope and each candidate. Confirm an existing
candidate manually only when you understand the iCloud consequence. Backups do
not authorize a change on your behalf.

Auto-detection on Overview is an additional preview, not permission to change
those folders. Already-excluded items found there were marked by macOS or an
earlier action; CloudOmit only lists their path, known cache rule, file count,
and logical size. Add the parent project under Projects if you want to review,
restore, or manage them.

If CloudOmit reports an item as not synced, cloud state unclear or unknown,
changed, replaced, not fully local, shared, conflicted, sensitive, bundled, or
otherwise needing review, leave it unchanged until you understand why. A rule
match never overrides these checks. Do not try to force an action by removing
metadata, changing permissions, or disabling macOS protections.

### Active and excluded folders

**Active** means macOS reports the folder as an iCloud item and not excluded
from sync; active candidates appear under **Review** and still synchronize
(blue folder icon). **Excluded** means macOS reports the folder as no longer in
iCloud and carrying the public excluded-from-sync flag; the local folder
remains and appears under **Excluded** (orange drive icon). Mixed or
contradictory states are **unclear** and are refused or left for review.
**Exceptions** lists restored paths that are active again and exempt from
automation; **Failed** lists current failure records.

**Exclude folder…** in Local folders lets you choose any folder inside a
registered project. It uses an enabled rule when one matches; otherwise, after
confirmation, it becomes a specified folder covering that whole folder. Finder
Sync and Services requests resolve the same way.

### After confirming an exclusion

Watch **Transfers**, then verify the actual outcome:

- the folder is still where you expect it locally;
- CloudOmit no longer lists it as an active exclusion candidate you did not
  intend to manage;
- iCloud shows the state you expected;
- other devices do not depend on a cloud copy that has been removed; and
- any project that unexpectedly depended on the folder still works.

The absence of an error banner is not proof that every device received the
change. iCloud propagation can continue after local UI work appears complete.

## 5. Manual and automatic handling, baselines, and review

Newly discovered folders that were already present when the baseline is
established are not automatically excluded; they go to manual review (apart
from the same-identity repair case below). CloudOmit changes a folder only
after you confirm it in the main app, including for Finder Sync and Services
requests. Before writing, it rechecks the project root, target chain, identity,
complete tree, and current iCloud state; a change during review or backup
aborts the operation.

Any exclusion request—whether from the main review UI, Finder Sync, Services,
or an incoming URL review action—requires the folder to be a strict descendant
of a registered project and to match that project's currently enabled cache
rule. Custom patterns are manual-only: you may exclude a custom-rule match
after confirmation, but automatic handling never uses one. Restore does not
require a current rule match; it remains available for an already excluded
directory.

Automation is opt-in per project and also subject to the global **Pause rules**
control. Enabling a project's **Auto-exclude new caches** switch requires
confirmation. Automation is separate from **Open at Login** and is never
implied by registering a root.

After automation is enabled, a baseline prevents pre-existing folders from
being treated as newly created work. Before any automatic action, a complete
full scan of the project must finish without scan issues. Adding a project or
enabling automation or changing its rules clears that readiness, and uncertain
Finder events force a full recheck. A new automatic candidate must:

- be created after the baseline is ready and not have been seen before;
- match an enabled built-in rule that is enabled by default and does not
  require confirmation; custom patterns and rules marked **Confirm first**
  always require manual confirmation;
- be a safe, fully local iCloud tree with no shared or unknown-sharing item,
  unresolved conflict, download in progress, placeholder/dataless item,
  protected content, package bundle, unsupported link, or change during
  validation; and
- report a known absent cloud copy for its files and directories, rather than
  an uploaded or unknown upload state.

The check uses the local `isUploaded` flag. A new cache may already be **uploading** while that flag is still false. Automation can interrupt such an upload. The local flag is not a server guarantee; cloud and other-device copies can still be removed. Leave automation off if that is not acceptable.

| Situation | Expected behavior |
| --- | --- |
| Pre-existing or previously unseen rule-matched folder | Requires manual confirmation. |
| New folder created after the baseline in an opted-in project | May be handled automatically only when every automatic condition above passes. |
| Previously managed path whose current identity still matches and has no restore exception | May be automatically re-excluded as a repair only when automation is armed and all safety checks pass. |
| Replaced path or identity mismatch | Goes to review instead of being handled automatically. |
| Shared or unknown-sharing item, uploaded or unknown-upload state, unresolved conflict, incomplete/dataless data, or other unclear required state | Refused or sent to review; never silently handled as automatic work. |
| Folder the user manually restored | Persistent exception; automatic re-exclusion is blocked for that path and overlapping parent or child candidates. |

Manual confirmation is broader than automation. A matching folder with known
non-shared state can be excluded when it is active and fully downloaded even
if a cloud copy already exists, and some optional upload fields do not have to
be known. That raises the risk that another device still depends on the cloud
copy, so check every other device before confirming. When CloudOmit cannot
establish the state required for the requested operation, it refuses rather
than guessing. Automatic handling never performs a restore.

### Specified folders, custom patterns, and built-in rules

- **Built-in rules** match directory names or path suffixes, case-sensitively,
  at any depth under the project; many also require evidence such as a manifest
  or marker. They are toggled per project, and presets only change built-ins.
- **Custom patterns** are manual-only additions. In the Rules UI a custom
  pattern is a single folder name or glob using `*` (any characters inside one
  name) and `?` (one character). It cannot contain `/`, `\`, or `:`, is limited
  to 64 characters, needs at least two literal letters or digits, rejects a
  short fragment wrapped in both leading and trailing wildcards, accepts only
  `*` and `?` as wildcards, and cannot duplicate a built-in or custom pattern.
  It matches directories at any depth, never files, and never overrides
  protections.
- **Specified folders**  are exact project-relative paths
  shown as `/relative/path` under **Rules > Specified folders** and tagged
  **Specific folder** in Local folders. Add one with **Choose folder…** or an
  absolute path in **Add rule**. It must already exist inside the registered
  project as a directory with no symbolic link in its path; a path through a
  placeholder or other unsafe component will fail inspection. It selects that
  one folder and its entire tree, is never treated as a glob or applied to a
  same-named folder elsewhere, and is always manual-only. A whole-folder target
  containing protected content, a bundle, hard link, unsafe link, placeholder,
  shared item, or other unsupported entry is refused; do not delete protected
  data such as `.git` or `.env` to force it—remove the specified rule and use a
  safe cache subfolder instead.
- Removing a rule or specified folder from Rules changes detection only; it
  does not restore or alter existing exclusions.

### Nested paths

Targets must be strict descendants of a registered project root, so the root
itself is never a target. Discovery stops at the outermost matched directory
and does not list nested matches beneath it. Batch selections and confirmation
also reduce overlapping targets to the outermost folder. While a parent target
is active, nested caches or specified folders can appear as separate rows; once
the parent is excluded, its tree is covered and nested rows are hidden or
skipped. To restore a nested item, every ancestor up to the project must be
active again, so restore an excluded parent first. Restore exceptions apply to
the exact path and overlapping parent or child paths. A project root that
overlaps an existing registered root is rejected.

### Protections, placeholders, and `.DS_Store`

- **Protected content:** CloudOmit skips repository metadata, secrets, bundles,
  and unsafe items while scanning and refuses any target whose path chain or
  tree contains them. This includes VCS data (`.git`, `.svn`, `.hg`, `.bzr`),
  credential and secret files or folders (for example `.env`, `.npmrc`, `.ssh`,
  `.aws`, `id_rsa`, `secrets`, `credentials.json`, `auth.json`,
  `service-account*`), private keys and certificates (`.pem`, `.key`, `.p12`,
  `.p8`, `mobileprovision`, `keystore`, `.kdbx`, and similar), database files
  (`.sqlite`, `.db`, `.realm`, and similar), package/resource bundles (`.app`,
  `.framework`, `.bundle`, `.xcodeproj`, `.xcresult`, `.photoslibrary`,
  `.pages`, and similar), hard-linked files, special files, and unsafe symbolic
  links. Only relative symbolic links that resolve inside the target are
  allowed. One protected item blocks the whole target; CloudOmit never
  partially excludes it. A row under Review is therefore a candidate, not a
  guarantee that the write will pass.
- **Placeholders and incomplete downloads:** A target must be fully downloaded.
  Cloud-only placeholders (dataless items, `*.icloud`, `.placeholder` /
  `*.placeholder`) and pending downloads or uploads in unsupported states are
  refused; scanning skips placeholders for candidates and counts. If an
  operation is refused or fails for a placeholder, download the folder in
  Finder, wait for iCloud to finish, then use **Check now** or **Check again** /
  retry. Do not delete `.icloud` placeholders, edit metadata, or change
  permissions to force an exclusion. Removing and rebuilding a disposable cache
  is an alternative only when you know its contents are rebuildable.
- **Local `.DS_Store`:** CloudOmit targets directories only and never excludes or
  deletes `.DS_Store`. During a **manual** exclusion, a local-only `.DS_Store`
  that is not shared, not uploading or downloading, and is materialized is
  tolerated and left in place. Automatic exclusion does not get that exception,
  and a `.DS_Store` that is shared, conflicted, or transferring still fails the
  normal checks. If iCloud appears stuck on `.DS_Store`, treat it as a possible
  symptom: back up, close apps writing to the project, let sync settle, and, if
  needed, remove only that Finder metadata with a targeted `find` (see the
  README steps). Do not use broad `rm -rf`, edit iCloud internals, or weaken
  macOS protections; CloudOmit cannot repair iCloud's background service.
- **Permissions:** macOS controls access to iCloud Drive, Desktop, and
  Documents. CloudOmit works only with folders you select and does not request
  extra permissions on its own. A "Permission denied" failure can also mean the
  path is missing, is not a directory, contains a symbolic link or placeholder,
  or crosses a protected component. If macOS blocked the folder, allow
  CloudOmit in **System Settings > Privacy & Security > Files & Folders**,
  confirm the path still exists, then **Check again**. Do not use `chmod`, ACL
  edits, or removed metadata as a workaround.

### Review queues, filters, and batch actions

**Local folders** has status tabs **Review** (active candidates, not exempt),
**Excluded** (local-only targets), **Exceptions** (restored paths currently
active), and **Failed**. Each tab shows a count for the current **Project**
scope; choosing a project narrows both the counts and the lists. Use the
**Project** picker, the **Folder type** picker (All types, Specific folders,
Custom rules, or a built-in pattern), and the search field (path, rule, or
failure message) to narrow the list. A summary line shows how many rows are
visible out of the total for the tab, together with the active filters, and
**Reset filters** clears the folder type, search text, failure reason, and the
current selection (it leaves the project scope unchanged). Changing status,
project, category, or search clears the current selection. The Failed tab adds
a **Reason** picker with counts per reason and sorts newest first.

Select rows with the checkbox or by clicking the row; selection is limited to
rows currently visible. Selecting a cache row and then a specified-folder row
(or the reverse) replaces the selected type instead of adding to it, because
specified folders and caches are confirmed separately. When the visible list
contains both types, the footer shows separate **Select caches (N)** and
**Select specified (N)** buttons, each toggling its own group; otherwise it
shows one button for the visible rows. Use **Clear selection** to switch types.
When a list is empty, the empty state offers **Reset filters** if active
filters hide results and **Show all projects** if a project scope is selected.

A bulk action is available only when the selected rows are all one type (caches
or specified folders) and share the same current state. Combining types in one
selection disables the action with a warning. The action is **Exclude
selection…** in Review/Exceptions and **Restore selection…** in Excluded. One
bulk confirmation shows the count, up to six paths (plus "+N"), a whole-folder
warning if any specified folder is included, the risk statement, and the backup
policy. Confirming runs each target in order; overlapping targets collapse to
the outermost folder. A failure on one target does not cancel the rest, so a
batch can partially succeed; check the Excluded and Failed views afterward.

Each row also has its own **Exclude** or **Restore** action. It always opens the
same confirmation for that individual row (with the whole-folder warning for a
specified folder) and never writes immediately, even though only one folder is
involved. **Exclude folder…** likewise opens a review and confirmation.

### Background scans and performance

Background scans are read-only while they inspect project folders. While one is
running, Local folders selection, row actions, **Exclude folder…**, Failed
recheck/retry actions, and Rules toggles remain usable. Locked Read-only mode or
an already pending queued review disables them; selection, row actions, and
Failed actions are also disabled while a non-scan foreground operation runs.
Structural project operations—
adding or removing a project, changing its **Auto-exclude new caches** switch,
or browsing a detected location from the project prompt—may still be disabled
while any background work is busy. A row action, bulk action, recheck, or
retry requested during a read-only scan is queued instead of being lost: the
footer notes that the confirmation will open after the background check
finishes, and the confirmation appears when the scan completes. Only one review
request can be queued at a time; a second request reports that another review
is already waiting and asks you to retry later. When the scan ends, a queued
bulk request keeps only rows that still need the requested change. If none
remain because they already reached the target state or are no longer listed,
CloudOmit shows a message instead of opening confirmation; otherwise the
confirmation reflects the remaining current rows.

To keep repeated background work proportionate, CloudOmit filters out
file-system events inside folders that are already excluded and local-only:
changes beneath such a folder are covered by the excluded parent and do not
trigger rescans, while an event on the excluded row itself (for example an
external iCloud flag change) is still considered. When a rescan is needed,
CloudOmit scans only the changed scopes where that is safe; continuous churn in
active rows backs off to a bounded spacing between incremental scans, and
repeated full rescans are coalesced so they do not run back-to-back. New
directory events, rule changes, full rescans, and explicit actions bypass that
churn backoff. This is adaptive background work, not an instant timer and not
zero CPU, disk, memory, or file-system-event activity; a change may not appear
the moment it happens. Use **Check now** or recheck when you need a fresh
result.

### Failures, preflight, and safe recovery

Before writing, CloudOmit revalidates the root, ancestor chain, target identity,
file-system and cloud state, and complete tree; after any backup it runs a fresh
preflight comparison, and any change in that window aborts before the write.
After writing it re-reads the public flag until macOS reports the final state
and verifies that the root, path chain, and tree structure did not change.
Readback confirms the local flag only, not that iCloud or other devices have
converged.

The **Failed** view  groups failures by **Reason** (the leading
message label), and shows the date, full path, full message, and **Show in
Finder**. **Preflight failed** items come from read-only checks—for example a
specified folder that is missing, unsafe, or contains protected content—and
offer **Check again**; they clear automatically when a later check passes. A
specific operation failure is labeled **Exclusion failed** or **Restore failed**
and offers **Retry exclusion…** or **Retry restore…**, which always opens
confirmation again instead of writing immediately. Older records that do not
name the operation show **Failed** and offer **Exclude…** or **Restore…** only
while the folder is still listed; that row action also opens the normal
confirmation. **Check again** and **Retry…** clicked during a read-only
background scan are queued and resume after the scan, and only one review can
be queued at a time. A preflight failure does not overwrite a recorded
operation failure.

Failure history is bounded and kept per folder path, not per attempt:

- `Library.json` keeps one latest failure record per absolute folder path:
  project, relative key, rule, operation when known, reason/message, date, and
  preflight flag. A newer failure replaces the older record for that path; a
  successful retry or matching status change clears it.
- After a successful project scan, records whose paths are definitely missing
  are pruned automatically. A path that still exists or cannot be inspected
  keeps its record. A configured specified folder that has disappeared can
  still be reported as a preflight failure so its rule can be reviewed.
- Failure records are separate from the 300-entry Activity log. They survive
  Activity log rotation and **Clear all history** (which keeps backups and
  unresolved folder failures), but are removed when their project is removed or
  when a matching specified-folder rule is removed. An older version's log is
  migrated once, newest first, from entries still present in that 300-entry
  history; ambiguous or already-resolved legacy entries are not revived.
- An automatic failure also blocks that folder identity from automatic retry
  for the rest of the session, so it stays in review/failed for a manual
  decision. In the tagged v0.1.2 release there is no Failed view; failures
  appear only in Activity.

Safe recovery:

1. Read the Failed reason, full message, and date, and use **Show in Finder**.
   Decide whether the problem is a preflight check, a refused exclusion or
   restore, or an unconfirmed post-write state.
2. Fix the cause outside CloudOmit: finish downloads, wait for active
   transfers, resolve sharing or conflicts in Finder/iCloud, grant macOS folder
   access, or choose a narrower target when protected content blocks a whole
   folder.
3. Use **Check again** for preflight failures or **Retry…** for an operation
   failure. If the error says the system did not confirm the state, the folder
   changed during the operation, or the write failed, state may already have
   changed: run **Check now**, inspect the folder in Finder and iCloud plus any
   backup path shown, and verify on other devices before retrying. A verified
   backup may exist under `Backups` even when the change was aborted after
   backup.
4. A failed restore keeps the persistent exception recorded and the folder
   remains under Excluded until a retry succeeds; after success the active
   folder appears under Exceptions. Restore missing or excluded parents first.
   Do not delete `Library.json`, backups, or metadata, and do not disable macOS
   protections to force success.

If CloudOmit opens in **Read-only mode**, it could not load or save
`Library.json`; changes and automation are disabled to protect your settings
(the sidebar shows the state and an error banner explains why). Check free disk
space and access to `~/Library/Application Support/CloudOmit`, make sure the
file and folder are not symbolic links, then relaunch. Keep a private copy of
the state before any cleanup: deleting `Library.json` deletes rules, failure
records, and restore exceptions, and removing the support folder also deletes
backups.

## 6. Backup modes and data locations

CloudOmit stores its state and optional backups locally:

```text
~/Library/Application Support/CloudOmit/Library.json
~/Library/Application Support/CloudOmit/Backups/
```

The CloudOmit application-support directory and `Library.json` are created with
owner-only permissions. `Library.json` records project paths and settings,
built-in rule selections, custom patterns, specified folders, baselines and
recorded identities, up to 300 newest Activity entries, restore exceptions, and
the current per-folder failure records. Clearing Activity keeps failure records
and backups; removing a project clears that project's failure records. The
backup root uses owner-only permissions, and copied entries preserve their
source permissions.
These files are not encrypted and can reveal folder names, paths, and project
information. Do not attach them to bug reports, screen-share them, or place
them in a public or shared location.

Backup modes behave as follows:

- **Off (default):** no CloudOmit backup is created.
- **Manual:** when you confirm a manual exclusion or restore, CloudOmit first
  creates and verifies a local backup of that target. Automatic operations do
  not create backups in this mode. There is no separate backup-only command;
  confirming the manual action is the request.
- **Always:** every state-changing exclusion or restore, manual or automatic,
  is preceded by a verified local backup.

A backup is a new directory under the fixed local backup root. CloudOmit
rejects cloud-synced destinations, paths inside the source, symlinked
destination paths, external links, hard-linked files, and sources that change
during copying. It copies file data, permissions, and valid internal relative
links, then verifies the result byte-for-byte and against the file metadata
before proceeding. If backup creation or verification fails, the change is
aborted before CloudOmit writes the exclusion state. Because backup runs before
the final preflight, a verified backup can also exist when preflight then aborts
the change.

Backups are not automatically pruned, and clearing Activity does not delete
them. CloudOmit has no built-in restore-from-backup command: use Finder to
recover a copy manually. If a post-write verification fails after the state
change has already been attempted, inspect the folder, iCloud state, and any
reported backup path before retrying. The backup location is on the same Mac,
is not a substitute for an independent backup, and is not a guarantee of
indefinite recovery. Copy anything you need to keep before deleting app data,
removing a project, or uninstalling.

## 7. Manual restore and persistent exceptions

Use CloudOmit's manual restore flow when you want iCloud to process a managed
folder again:

1. Select the excluded folder and start **Restore iCloud Sync**. CloudOmit
   records and saves a **persistent exception** before attempting the change.
2. If restore is refused before writing or fails during preflight or backup,
   the exception remains recorded and the folder stays under **Excluded**, with
   the reason under **Failed** . If a write, readback, or
   post-write verification fails, state may already have changed; inspect the
   error, any backup path shown, and the current state before using
   **Retry restore…**. After a successful restore, the active folder appears
   under **Exceptions**. Retry always reopens confirmation.
3. Wait for iCloud to finish processing it. Restore requeues current local
   content; it does not restore historical versions or recover files that were
   already lost.
4. Verify locally, in iCloud, and on another device if available.

Restore requires the target to be recognized as a locally excluded iCloud item
and its stored contents to be fully local. Its ancestor chain up to the
registered project must still be active in iCloud with a known non-shared
state; restore a parent first if a nested target's parent is excluded.
CloudOmit refuses when ancestors are not active, an item is shared or
conflicted, content is incomplete, or required state is unclear. There is no
automatic restore.

If the folder is large or the account is out of iCloud storage, processing may
remain incomplete. Keep the folder fully local and avoid deleting local data or
changing metadata while it is pending. Check network, iCloud account, quota,
and Apple's iCloud status. CloudOmit cannot promise completion when iCloud
rejects or delays the request.

The exception is persistent while CloudOmit retains its state. It prevents
automatic re-exclusion of that restored item and overlapping parent or child
candidates. If you later decide that the folder should be managed again,
select it under **Local folders > Exceptions** and confirm an exclusion. The
exception is removed only if the new manual exclusion passes the current rule
and safety checks. Removing the project or wiping CloudOmit's application data
also removes the record, so keep it if the exception matters.

## 8. Public APIs, progress, and activity semantics

CloudOmit uses public macOS and Foundation interfaces for the iCloud
properties it reads and changes: URL resource values such as
`isUbiquitousItem`, `ubiquitousItemDownloadingStatus`,
`ubiquitousItemIsUploading`, `ubiquitousItemIsUploaded`,
`ubiquitousItemIsDownloading`, `ubiquitousItemIsShared`,
`ubiquitousItemHasUnresolvedConflicts`, and
`ubiquitousItemIsExcludedFromSync`. It changes only the public
excluded-from-sync property through a URL resource value. For transfer activity
it uses `Progress.addSubscriber(forFileURL:withPublishingHandler:)`, public
`Progress` observations, and URL resource values—not private iCloud databases
or undocumented Apple interfaces.

Transfer rows are coalesced and deduplicated by direction and stable file
identity. File-level observations are filtered to registered projects, while
aggregate iCloud progress reported at the iCloud root is kept separate. The
display is useful feedback, not an exact count of every outstanding file or
byte. A transfer may remain at a value while discovery continues, change as
the system reports new URL information, or appear complete before iCloud has
propagated the result to every device. **Indeterminate** means CloudOmit has
insufficient evidence, not that the transfer failed; stalled and error states
are also observations rather than proof about other devices.

Use the transfer view to understand activity, not as an audit-grade job
counter. For important work, verify the final local and iCloud state. Likewise,
**Activity** records CloudOmit actions and errors, up to the newest 300
entries; it is not a version history of your files and cannot recreate data
removed by iCloud or another device. Clearing Activity does not remove
backups or unresolved failure records.

**Activity** can be filtered by All, Successful, or Failed and searched by
message; successful entries with a backup offer **View backup**. The **Failed**
view is not the Activity log: it reads the persistent per-folder failure
records , one latest record per absolute path, and offers reason
filtering, **Check again**, or **Retry…**. Clearing Activity keeps those records
until a successful retry, matching status change, project removal, or removal of
the matching specified-folder rule.

## 9. Uninstall, cleanup, and recovery boundaries

Removing a project from **Projects** stops watching it and deletes that
project's saved rules, exceptions, and current failure records, but does not
reverse existing exclusions. Quitting or deleting CloudOmit does **not** reverse exclusions
that macOS or iCloud has already applied. Uninstalling is not a restore
command.

Before uninstalling:

1. Turn automation off and let active operations settle.
2. Review **Local folders > Excluded** and manually restore anything that
   should return to iCloud. A restored item becomes a persistent exception
   while app state is retained.
3. Wait for iCloud processing and verify the folder and its cloud copy.
4. If you may need rollback or a record of exceptions, copy the appropriate
   CloudOmit data—including `Library.json` and `Backups` if used—to a safe
   private location.
5. Turn off the login item if it is enabled.

Then quit and delete the app. Check macOS login items and Extensions settings
afterward so no stale CloudOmit entry remains. Only then remove
`~/Library/Application Support/CloudOmit` if you do not need its backups,
history, rules, or persistent exceptions. Removing that data can remove the
only CloudOmit record that a restored folder is exempt.

If the app is already gone, do not run guessed terminal cleanup commands or
edit iCloud internals. Use supported iCloud controls, or reinstall a verified
CloudOmit build if you need its restore workflow, and verify the result on every
important device. Independent backups are the only reliable path for data that
iCloud no longer has.

## 10. Important limitations

- CloudOmit changes iCloud eligibility; it does not provide cloud version
  recovery or a recycle bin.
- A specified folder covers its entire tree; one protected, bundled, shared,
  hard-linked, placeholder, or unsafe item refuses the whole target. CloudOmit
  never partially excludes a target.
- Failure records keep only the latest failure per folder path, and Activity
  keeps 300 entries; earlier attempts are not retained. A batch can partially
  succeed.
- Background scanning is adaptive: events inside excluded local-only subtrees
  are filtered, incremental rescans are scoped, continuous churn is spaced out,
  and full rescans are coalesced. This reduces repeated work but does not mean
  instant updates or zero CPU, disk, or memory use.
- CloudOmit never targets or deletes `.DS_Store`; a local-only `.DS_Store` is
  tolerated only in manual exclusion, and CloudOmit cannot repair a stalled
  iCloud transfer.
- Version 0.2.0 adds specified folders, bulk review, filters, persistent
  failures and adaptive scanning on top of v0.1.2. Historical notes about the
  older download remain clearly identified.
- Restore requeues an item and may take time; it is not a promise that a missing
  cloud or device copy still exists.
- A project containing `.git` can be registered, but the project root and
  `.git` are never targets. Targets containing protected or secret content,
  package bundles, hard-linked files, external symbolic links, shared data,
  unresolved conflicts, or incomplete local downloads are rejected.
- Finder Sync and Services are best-effort integrations and can be unavailable.
- Manual exclusion can act when a cloud copy exists; automatic exclusion
  requires a known absent cloud copy and refuses unknown required state.
- Local backups are unencrypted, stored on the same Mac, manually retained, and
  have no built-in restore command.
- Transfer progress is observational and deduplicated, not an exact outstanding
  item count.
- The release is ad hoc signed and not notarized. Verify its digest and make
  your own trust decision; never weaken macOS security.

## 11. FAQ

### Does CloudOmit delete my local project or replace it with a symlink?

No. Management is designed not to move project directories or create
symlinks. It changes iCloud exclusion state. However, exclusion can remove the
cloud copy and another device's copy, so it is not a harmless “local-only”
toggle. It is also not a deletion tool or an archive.

### Why did nothing happen when I launched the app?

Opening the app does not change folders. CloudOmit begins with zero selected
roots, existing candidates need manual confirmation, and automation is
opt-in. Ineligible, uncertain, changed, or replaced folders go to review, and
previously restored items remain exceptions.

### Which folders are eligible?

The root must be a strict subfolder of iCloud Drive or an iCloud-synced
Desktop or Documents location, with an active iCloud chain. A rule candidate
must be a strict descendant that matches an enabled cache rule, is fully local,
has known non-shared state, and passes the tree checks; a specified folder is
an explicitly chosen strict descendant that needs no rule match but is always
manual and still passes the same checks for its whole tree. Automatic handling
adds the baseline, new-creation, built-in-rule, and known-absent-cloud-copy
conditions. If you are unsure, leave it for review.

### Can I register a Git project that contains `.git`?

Yes. Registering the project is read-only and only defines the scan scope.
CloudOmit skips `.git` and other protected paths, never excludes the project
root, and only considers matched cache subfolders. A candidate whose own tree
contains `.git` or other sensitive content is rejected.

### What happens if a folder is not synced or its cloud state is unknown?

CloudOmit refuses or sends it to review instead of guessing. Non-iCloud items,
shared or unknown-sharing items, unresolved conflicts, incomplete/dataless
content, and required missing or contradictory state are not safe targets.
Automatic handling also refuses when an upload copy exists or upload state is
unknown. Manual exclusion may still proceed when a cloud copy already exists,
so verify other devices first; restore also requires the target and its
ancestors to be in the expected known state.

### What does the “same identity” rule mean?

CloudOmit may recognize a returning path as the same recorded item it managed
before and automatically exclude it again. Identity is the folder's recorded
filesystem identity (device, inode, and birth information), not a content
hash. A replaced folder gets a different identity and returns to review.
CloudOmit still checks the current tree and aborts if it changes during an
operation, but it does not maintain a content-hash history. This rule never
overrides a manual-restore exception.

### Does a manual restore recover an older version?

No. Manual restore requeues the folder for iCloud processing. It cannot bring
back an older cloud version, restore something already removed elsewhere, or
guarantee that iCloud accepts the upload. Verify processing and keep an
independent backup.

### I restored a folder. Will automation exclude it again?

Not while its persistent manual-restore exception is retained. If you later
want it managed again, select it under **Local folders > Exceptions** and
confirm a new manual exclusion; the exception is removed only if that
exclusion passes current checks. Deleting app data or removing the project may
erase the exception record.

### What is the difference between Off, Manual, and Always backups?

Off creates no CloudOmit backup. Manual creates and verifies one before each
confirmed manual exclusion or restore, but not for automatic operations.
Always does so before every state-changing managed operation, automatic or
manual. Backups are stored under
`~/Library/Application Support/CloudOmit/Backups`, are not pruned
automatically, and are not a substitute for Time Machine or another
independent backup. There is no built-in restore-from-backup command.

### Why does the transfer display not match the number of files?

CloudOmit derives it from public `Progress` subscriptions/observations and URL
resource values, with duplicates removed. It is not an exact count of
outstanding files or bytes. An indeterminate row means the available evidence
is insufficient, and iCloud may still be propagating after the UI looks
finished.

### What does automatic iCloud detection do on startup?

CloudOmit reads public URL resource values to list iCloud Drive, plus
Documents and Desktop when they are actively synced. It then performs a
bounded, read-only scan of those locations for known cache directories that
already carry the excluded-from-sync flag. Overview shows their logical size
and file count. This detection does not register a project, change a flag,
restore a folder, or read iCloud's private databases. If the read-only scan
reaches its entry limit or a location cannot be read, the panel says results
may be incomplete. Add a parent project to review or restore a discovered
folder.

### Why do I see two different cloud icons in the menu bar?

`icloud.and.arrow.up` means an upload is in progress. `checkmark.icloud.fill`
appears when the observed upload finishes (briefly, while the completed
reading remains active). A generic iCloud icon means no recent activity is
reported. The default combined text shows upload/download speed, percentage,
and batch item count together; item count is not remaining work. You can
change this under Settings > General > Menu Bar Display.

### Does the window have a transparent glass effect?

Yes. **Settings > General > Window Material** defaults to **Translucent
Glass**; choose **Classic Opaque** if you prefer a solid surface. macOS
Accessibility **Reduce Transparency** automatically falls back to opaque. The
glass background depends on the desktop behind the window, while the README
preview uses solid white to avoid showing personal desktop content.

### Will opening CloudOmit at login enable automatic exclusions?

No. `SMAppService` controls login startup only. Automation is a separate,
opt-in setting. Enabling a Finder Sync extension or a Service also does not
grant permission to run automatically.

### Why do Finder Sync or Services not appear?

They are best-effort macOS integrations. The extension may not be enabled,
approved, or offered in the current Finder context, and a Service may not be
available for the selection. Use CloudOmit's management window instead.

### Why does macOS say CloudOmit cannot be opened?

Version 0.2.0 is ad hoc signed and not notarized. First verify the SHA-256
digest against `SHA256SUMS.txt` from the official release. Only if it matches
and you trust the build, use **System Settings > Privacy & Security > Open
Anyway** after attempting to open the app. Never disable Gatekeeper or System
Integrity Protection, and never strip quarantine or other security metadata.

### Can I uninstall CloudOmit to undo an exclusion?

No. Deleting the app does not reverse an exclusion already applied. Restore
managed folders first, wait for iCloud, and verify. Then remove the app and
optionally its support data. Preserve support data if you need its backup,
history, or persistent exceptions.

### Can CloudOmit backups or Activity recover data removed from iCloud?

Do not rely on them for that. Activity is a record, not file versioning.
CloudOmit backups are verified local copies, not guaranteed historical
recovery, and there is no built-in restore-from-backup command. Restore only
requeues current local content.

### What is the difference between a specified folder and a custom pattern?

A specified folder is one exact path inside the selected project, shown as
`/relative/path`; it targets only that folder and its whole tree, is always
manual, and is never interpreted as a glob. A custom pattern is a reusable
folder-name glob using `*` and `?` (for example `tool-cache-*`) that matches
directories at any depth, is also manual-only, and does not change built-in
rules. A built-in rule is toggled per project and is the only kind automation
can use, and only default, confirmation-free rules on an opted-in project.

### How do select all and batch actions work?

In **Local folders**, each status tab shows a count for the current **Project**
scope, and the folder-type and search filters narrow the visible rows; the
summary line shows visible versus total. Select rows with checkboxes or by
clicking them. Choosing a cache row and then a specified-folder row (or the
reverse) replaces the selected type; use **Clear selection** or the other select
button to switch deliberately. When both types are visible, the footer offers
separate **Select caches (N)** and **Select specified (N)** buttons; otherwise
one button selects the visible results. A bulk action requires one homogeneous
type (caches or specified folders) in one current state; mixing disables the
action with a warning. Exclude or restore the selection with one confirmation;
overlapping targets collapse to the outermost folder. Targets run one by one, so
a batch can partially succeed—check Excluded and Failed. Each row's individual
**Exclude** or **Restore** always opens the same confirmation and never writes
immediately. During a read-only background scan these actions stay available: a
single click is queued with a visible note and opens confirmation after the
scan, and only one review can be queued at a time. If the list is empty,
**Reset filters** clears type, search, and reason filters, and **Show all
projects** clears the project scope.

### What do Review, Excluded, Exceptions, and Failed mean?

Review: active, non-exempt folders that still sync and need confirmation.
Excluded: local-only folders that macOS reports as flagged excluded-from-sync.
Exceptions: restored, active paths exempt from automation. Failed: current
per-folder failure records, including preflight failures for specified folders
that may not appear as rows. Active versus excluded comes from the public iCloud
and exclusion flags; contradictory states are unclear and refused.

### How long are failed items and Activity kept?

`Library.json` keeps one latest failure record per folder path; a new failure
replaces the old one, and success or a matching status change clears it.
Removing a project or its matching specified-folder rule clears its failure
records. Clearing Activity keeps failures and backups. Activity keeps only the
newest 300 entries; legacy failure migration replays that history once and
cannot revive entries already rotated out. In the tagged v0.1.2 release,
failures appear only in Activity and there is no Failed view.

### Why does Review show the same number of folders as Failed?

They are different views of the same folders, not two copies of stale records.
**Review** is the current sync state: an active candidate that still needs
confirmation. **Failed** is the latest per-folder operation or preflight result.
An active candidate blocked because its tree still contains an undownloaded
placeholder can therefore appear in both tabs. Check the reason and confirm
that the path exists. Once the cause is fixed, the next successful check clears
the failure. A successful project scan prunes ordinary failure records whose
targets definitely no longer exist; existing or unreadable targets are retained,
and a configured specified folder that disappears may still be reported as a
preflight failure. The “How long are failed items and Activity kept?”
answer above lists removal rules.

### What should I do about placeholders, `.DS_Store`, or permission errors?

For placeholders or "not fully materialized" failures, download the folder in
Finder and wait for iCloud to finish, then Check again or retry; do not delete
`.icloud` placeholders or edit metadata. CloudOmit never targets or deletes
`.DS_Store`; a local-only, non-shared, non-transferring `.DS_Store` is tolerated
in manual exclusion but not automatic exclusion. If a `.DS_Store` transfer is
stuck, back up, close writing apps, let sync settle, and use the targeted
removal shown in the README rather than broad deletion. For permission errors,
allow CloudOmit in Files & Folders if macOS blocked access, confirm the path
exists and is not a link or placeholder, then Check again; do not use `chmod` or
remove protections.

### What if an operation fails or the app is in Read-only mode?

Preflight failures are read-only check problems: use **Check again**. Exclusion
or restore failures offer **Retry…**, which reopens confirmation. If the write,
readback, or post-write check failed, state may already have changed: use
**Check now**, inspect the folder, iCloud, other devices, and any backup path,
then decide. A failed restore keeps its exception. Read-only mode means
`Library.json` could not be loaded or saved; check disk space and access to the
CloudOmit support folder, leave it non-symlinked, and relaunch. Do not delete
state or backups if you may need rules, failures, or exceptions.

### What should I do if I find a security or safety problem?

Follow [SECURITY.md](../SECURITY.md). Do not include personal information,
real folder paths, credentials, backups, or unsanitized logs in a report.
