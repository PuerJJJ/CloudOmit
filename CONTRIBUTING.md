# Contributing to CloudOmit

English | [简体中文](#简体中文)

CloudOmit changes iCloud exclusion state, so a small logic change can affect
real data. Contributions should be narrow, testable, and conservative about
what becomes eligible for automatic handling.

## Before you start

- Use macOS 14 or later, Xcode, and XcodeGen 2.41.0 or later. The deployment
  target and Swift 5 settings live in [`project.yml`](project.yml).
- Read [`SECURITY.md`](SECURITY.md), [`docs/Guide.md`](docs/Guide.md),
  [`docs/Architecture.md`](docs/Architecture.md), and the current
  [`docs/HANDOFF.md`](docs/HANDOFF.md) before changing safety, automation,
  backups, or persistence. Update the handoff when release state, verification
  evidence, known limitations, or the local handoff procedure changes.
- Report suspected vulnerabilities privately as described in `SECURITY.md`.
  Do not open a public issue containing exploit details or real user data.

## Build and validate

`CloudOmit.xcodeproj` is generated from `project.yml`; do not hand-edit the
generated project. The standard Debug validation is:

```sh
xcodegen generate
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' \
  ONLY_ACTIVE_ARCH=YES test
```

To run one suite while iterating, insert a filter such as
`-only-testing:CloudOmitTests/SafetyTests` before the final `test` action.

If release output, signing, packaging, or the bundle layout changes, also run
`bash Scripts/package.sh` and `bash Scripts/verify-release.sh` on a universal
Release build. The release workflow requires the tag version to match
`MARKETING_VERSION`.

## Safety and design boundaries

Keep the responsibilities defined in [`docs/Architecture.md`](docs/Architecture.md):
SwiftUI/AppKit orchestration stays in `Sources/App`, while filesystem and
iCloud safety decisions stay in `Sources/Core`.

Changes must preserve these defaults and invariants:

- Start with no managed roots. Adding or scanning a root is read-only; existing
  candidates still require explicit confirmation.
- Automatic handling is opt-in per project, requires a settled baseline, and
  applies only to strictly created, clearly eligible directories that match an
  enabled built-in rule enabled by default without confirmation. Ambiguous,
  changed, shared, incomplete, uploaded/unknown-upload, custom-pattern,
  specified-folder, or new-but-unproven items go to review.
- Specified folders are explicit, non-glob, project-relative whole-folder
  manual targets. Adding one previews/records it without changing sync state;
  it is never automatic-eligible, is revalidated for symlink ancestors,
  protected content, and the complete safety tree before a change, and must be
  confirmed separately from cache rows. Removing a rule, project, or activity
  record must not restore an exclusion or delete a backup.
- Bulk review must accept only selected, same-direction, outermost targets and
  keep one confirmation per batch. It must not mix specified folders with cache
  rows, must recheck lock/safety per folder, and must record failures per folder
  without implying a rollback of successful siblings.
- Per-folder failures persisted in `Library.json` are distinct from the bounded
  300-entry Activity log. Do not hide, prematurely clear, or broaden them;
  clearing Activity keeps failures and backups. Preserve fail-closed behavior
  and the bounded, non-reviving legacy migration.
- Scoped scans may only narrow read-only work. Inspect explicit specified
  folders first, let an excluded specified parent cover nested caches, count
  unreadable candidates/specified folders as issues, and clear baseline
  readiness when project rules or specified folders change.
- Background read-only scans must leave folder actions usable; foreground
  mutation busy must block new actions. At most one queued review request may
  wait, and resuming it must re-resolve desired state against current rows and
  re-run the normal review/safety validation rather than applying a stale
  selection.
- Cached excluded/tracked path filtering and adaptive event-only rescan
  backoff may only filter, skip, or delay read-only work. Uncertain batches,
  overflow, new directories, rule/project/specified-folder edits, and explicit
  actions must still trigger the required full or project scan, and filtered
  events must never authorize a mutation.
- Low-allocation scanner traversal, per-entry classification flags, FolderList
  snapshots/homogeneous selection, and Discovery/Rules/Preferences rendering
  changes must preserve protection, rule matching, confirmation, and selection
  boundaries; performance or rendering work is not a reason to weaken checks.
- A manual restore records a persistent exception. That exception takes
  precedence over automatic repair or re-exclusion.
- Never loosen containment, iCloud-base, symlink, same-volume, identity,
  cloud-state, protected-content, package, hard-link, snapshot, preflight, or
  readback checks merely to make a workflow succeed.
- Exclusion changes the iCloud exclusion flag only. Do not move folders, edit
  file contents, create replacement symlinks, or treat a backup as permission
  to make a change.
- Treat FSEvents as hints. Overflow, dropped events, root changes, mounts,
  unmounts, stale callbacks, renames, clones, removals, and links must fail
  toward a full rescan or review.
- Persisted state must remain private, atomic, and fail closed. Corrupt state
  locks changes; save failure stops automation. Do not silently migrate,
  discard, or broaden saved exclusions, specified folders, folder failures, and
  restore exceptions.

Add tests when changing rules, decision precedence, watcher classification,
backup verification, persistence, or any step in the safety transaction.

## Tests and security testing

Use disposable temporary directories and synthetic names. Core tests should use
the injected safety backend and other test hooks in
[`Sources/Core/Safety.swift`](Sources/Core/Safety.swift); do not point tests at a
real iCloud library.

Useful coverage includes:

- **Safety:** root/container boundaries, path traversal and symlink ancestors,
  cross-volume and identity mismatches, shared/conflicting/dataless items,
  sensitive names, packages, hard links, external symlinks, source changes
  during backup/preflight, readback timeout, and post-write tampering.
- **Decisions:** precedence in
  [`Sources/Core/Decisions.swift`](Sources/Core/Decisions.swift), outermost
  reduction, baseline readiness, repair identity, specified-folder
  non-eligibility, and persistent restore exceptions.
- **Rules/scanner:** positive and negative project-marker evidence, protected
  contents, placeholders, bundles, nested-hit pruning, custom-pattern bounds,
  scoped/incremental rescans, nearest matched parent behavior, specified-folder
  path validation and protected-item reporting, excluded-parent coverage,
  low-allocation descriptor traversal/name classification parity, and
  cancellation.
- **Watcher:** strict created-directory classification, rename/removal/link
  rejection, overflow and dropped-event rescans, root mapping, pre-existing
  directories, and stop/restart callback suppression.
- **Backup:** exact manifest/byte verification, private permissions, source
  mutation detection, destination tampering, and rejection of cloud or
  symlinked destinations.
- **Failure state and activity:** persistence across log rotation and restart,
  preflight versus operation failures, clear-on-success/status-change behavior,
  removing a specified rule or project, bounded Activity clearing that keeps
  failures/backups, and bounded legacy migration that does not revive resolved
  errors.
- **Bulk review:** same-direction/outermost filtering, refusing mixed specified
  folders and cache rows, one confirmation per batch, sequential per-folder
  results, independent failure recording, and (where testable) queued-review
  desired-state re-resolution and event-only rescan backoff/bypass behavior.

For security or data-safety testing:

- Test only data you own or are explicitly authorized to use, preferably in a
  disposable local test account with synthetic iCloud content.
- Never disable Gatekeeper, System Integrity Protection, or other macOS
  protections.
- Stop if real account access, sensitive data, or an unexpected destructive
  effect appears.
- Do not attach real logs, paths, filenames, screenshots, backups,
  `Library.json`, preferences, credentials, or account details to an issue,
  pull request, or review comment. Use placeholders such as
  `<HOME>/<redacted-folder>`.

## Reproduction and smoke tests for user-facing changes

User-facing changes need a way to reproduce the behavior before/after and a
small smoke test that can be repeated safely. Include the steps in the PR
description and keep evidence synthetic.

- State the visible behavior and minimal numbered steps using disposable
  temporary folders or synthetic projects; do not use real project names,
  paths, accounts, backups, or `Library.json`.
- Add or update XCTest coverage for testable logic (rules, specified-folder
  validation, scan scoping, failure state, bulk filtering/precedence, decision
  eligibility, backups, and watcher classification).
- For UI or app-integration changes, smoke-test the Debug build with synthetic
  fixtures or the Debug-only `--render-preview` path, which must not read real
  projects or iCloud locations. Do not treat a synthetic preview as proof about
  real iCloud behavior.
- Exercise both success and refusal/failure paths: specified folder preview is
  read-only and manual-only, protected content produces a preflight failure,
  mixed cache/specified bulk selection is refused, stale/ambiguous items stay
  in review, and retry or recheck clears only the matching folder failure after
  success.
- Verify failure state across a relaunch and after **Clear all history** (backups
  and unresolved failures remain), and verify a failed folder does not roll back
  or hide successful siblings in a batch.
- If a real-iCloud smoke test is necessary, use only a dedicated test account
  and disposable fixture as described in `docs/Validation.md`, and note what
  was not exercised (other devices, physical Finder/menu clicks, quarantine
  launch, UI timing) rather than implying it was verified.

## Pull requests

Keep each pull request focused. Describe:

1. the behavior changed and why;
2. the safety or privacy impact;
3. tests and other validation performed; and
4. any known limitation or follow-up.

Include English and Simplified Chinese text for new user-facing strings.
Confirm the privacy checkbox in the pull-request template and do not include
generated build output or personal data.

---

## 简体中文

CloudOmit 会改变 iCloud 的排除状态，因此改动应小而明确，并保持保守的自动处理边界。

### 开发与验证

- 需要 macOS 14 或更高版本、Xcode 和 XcodeGen 2.41.0 或更高版本。
- `CloudOmit.xcodeproj` 由 [`project.yml`](project.yml) 生成，不要直接手改。
- 提交前运行 `xcodegen generate`，再运行本文中的 Debug 测试命令；只跑单个测试集时可加
  `-only-testing:CloudOmitTests/<SuiteName>`。
- 如果改动发布包、签名或打包流程，还需构建通用 Release 并运行
  `bash Scripts/package.sh` 与 `bash Scripts/verify-release.sh`。

### 必须保持的安全边界

- 保持 UI 与核心安全逻辑分离；文件系统与 iCloud 判断留在 `Sources/Core`。
- 默认没有受管根目录；添加或扫描根目录不得更改文件；已有候选项必须人工确认。
- 自动处理必须由每个项目显式开启，并建立在完整的基线之上；只处理严格新建、匹配已启用且默认启用且无需确认的内置规则的目录；自定义模式、指定目录、已上传/上传未知、共享、不完整或来源不明的目录进入复核。
- 指定目录是显式、非通配符、项目内相对路径的整目录手动目标。添加时只预览/记录，不改变同步状态；它永不符合自动条件，修改前重新检查符号链接祖先、受保护内容和整树安全，并且必须与缓存分开确认。移除规则、项目或活动记录不得恢复已有排除或删除备份。
- 批量复核只接受已选中、同方向的最外层目标，每批一次确认；不得混合指定目录和缓存，要逐目录重新检查锁定/安全，并分别记录失败，不能让成功目录看起来被回滚。
- `Library.json` 中的逐目录失败记录独立于最多 300 条的活动日志；不得隐藏、提前清除或扩大失败状态。清空活动会保留失败和备份；旧记录迁移必须有界且不能复活已解决的错误。
- 范围扫描只能缩小只读工作：先检查显式指定目录，已排除的指定父目录覆盖嵌套缓存，不可读的候选项/指定目录计入问题，规则或指定目录变化会清除基线。
- 后台只读扫描不得阻塞目录操作，前台变更忙碌时才应阻止新操作；最多排队一个复核请求，恢复时必须按当前行重新解析目标状态并重新执行正常复核/安全校验，不能直接套用过时选择。
- 缓存已排除/已跟踪路径过滤与事件型增量扫描自适应退避只能过滤、跳过或延迟只读工作；不确定批次、溢出、新建目录、规则/项目/指定目录改动和显式操作仍必须触发所需的全量或项目重扫，被过滤事件绝不能授权修改。
- 低开销扫描遍历、逐条目分类标志、`FolderList` 快照/同类型选择限制，以及发现/规则/设置页渲染改动都必须保持既有保护、规则匹配、确认和选择边界；性能或渲染工作不能成为削弱检查的理由。
- 手动恢复产生的持久例外优先于自动修复或再次排除。
- 不得为了“让流程通过”而削弱路径包含、iCloud 范围、符号链接、同卷、身份、云状态、敏感内容、资源包、硬链接、快照、预检或回读校验。
- 不移动目录、不修改文件内容、不创建替代符号链接；备份不等于操作授权。
- FSEvents 丢失、溢出、根目录变化、挂载变化、重命名、克隆、删除和链接事件都应触发完整重扫或人工复核，不能猜测为新目录。
- 本地状态必须私有、原子写入并在失败时停止操作；损坏的状态不能让程序继续自动修改。

### 测试与隐私

- 仅使用临时目录、合成数据和测试注入后端；不要在真实 iCloud 资料库上运行测试。
- 规则、决策优先级、指定目录校验、范围扫描、低开销遍历/名称分类、失败状态、活动清理、批量筛选/优先级、排队复核目标状态解析、事件型重扫退避/绕过、FSEvents、备份、状态持久化及安全写入流程的改动必须补充对应测试；难以自动化的界面时序需在 PR 中说明手动合成检查。
- 禁止关闭 Gatekeeper、SIP 等系统保护，禁止使用他人账号或生产资料库。
- 问题、PR、日志和截图中不得包含真实路径、文件名、账号、凭据、备份、偏好设置或 `Library.json`（包括逐目录失败记录）；请使用 `<HOME>/<redacted-folder>` 等占位符。
- 安全问题请按 [`SECURITY.md`](SECURITY.md) 私下报告。

### 用户可见改动的复现与冒烟测试

- 在 PR 中使用可丢弃的临时目录或合成项目写清改动前后的最小复现步骤；不要使用真实项目名、路径、账号、备份或 `Library.json`。
- 可自动验证的逻辑（规则、指定目录校验、扫描范围、失败状态、批量筛选/优先级、决策资格、备份、FSEvents）应补充或更新 XCTest。
- UI 或应用集成改动需用 Debug 构建配合合成数据或仅 Debug 的 `--render-preview` 做冒烟测试；预览不得读取真实项目、库或 iCloud 位置，也不能当作真实 iCloud 行为的证明。
- 同时覆盖成功与拒绝/失败路径：指定目录预览只读且仅手动、受保护内容产生预检失败、缓存与指定目录混合全选被拒绝、陈旧或不明项目留在复核、重试或重新检查只在成功后清除对应目录的失败。
- 验证重启后以及“清空全部活动”后失败状态仍符合预期（备份和未解决失败保留），并确认批量中一个目录失败不会回滚或隐藏其他成功目录。
- 如确需真实 iCloud 冒烟测试，只能按 `docs/Validation.md` 使用专用测试账号和一次性合成项目，并说明未验证的内容（其他设备、实体菜单点击、隔离下载首次启动、界面时序等），不要暗示已验证。

### 提交 PR

保持改动聚焦，说明行为变化、安全与隐私影响、已执行的验证及已知限制。新增界面文字同时提供英文和简体中文，不提交构建产物或个人数据。
