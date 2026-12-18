# Contributing to CloudOmit

English | [简体中文](#简体中文)

CloudOmit changes iCloud exclusion state, so a small logic change can affect
real data. Contributions should be narrow, testable, and conservative about
what becomes eligible for automatic handling.

## Before you start

- Use macOS 14 or later, Xcode, and XcodeGen 2.41.0 or later. The deployment
  target and Swift 5 settings live in [`project.yml`](project.yml).
- Read [`SECURITY.md`](SECURITY.md), [`docs/Guide.md`](docs/Guide.md), and
  [`docs/Architecture.md`](docs/Architecture.md) before changing safety,
  automation, backups, or persistence.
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
  applies only to strictly created, clearly eligible directories. Ambiguous,
  changed, shared, incomplete, or new-but-unproven items go to review.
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
  discard, or broaden saved exclusions and restore exceptions.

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
  [`Sources/Core/Decisions.swift`](Sources/Core/Decisions.swift), baseline
  readiness, repair identity, and persistent restore exceptions.
- **Rules/scanner:** positive and negative project-marker evidence, protected
  contents, placeholders, bundles, nested-hit pruning, custom-pattern bounds,
  and cancellation.
- **Watcher:** strict created-directory classification, rename/removal/link
  rejection, overflow and dropped-event rescans, root mapping, pre-existing
  directories, and stop/restart callback suppression.
- **Backup:** exact manifest/byte verification, private permissions, source
  mutation detection, destination tampering, and rejection of cloud or
  symlinked destinations.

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
- 自动处理必须由每个项目显式开启，并建立在完整的基线之上；只处理严格新建、证据充分且不明确的目录，其余进入复核。
- 手动恢复产生的持久例外优先于自动修复或再次排除。
- 不得为了“让流程通过”而削弱路径包含、iCloud 范围、符号链接、同卷、身份、云状态、敏感内容、资源包、硬链接、快照、预检或回读校验。
- 不移动目录、不修改文件内容、不创建替代符号链接；备份不等于操作授权。
- FSEvents 丢失、溢出、根目录变化、挂载变化、重命名、克隆、删除和链接事件都应触发完整重扫或人工复核，不能猜测为新目录。
- 本地状态必须私有、原子写入并在失败时停止操作；损坏的状态不能让程序继续自动修改。

### 测试与隐私

- 仅使用临时目录、合成数据和测试注入后端；不要在真实 iCloud 资料库上运行测试。
- 规则、决策优先级、FSEvents、备份、状态持久化及安全写入流程的改动必须补充对应测试。
- 禁止关闭 Gatekeeper、SIP 等系统保护，禁止使用他人账号或生产资料库。
- 问题、PR、日志和截图中不得包含真实路径、文件名、账号、凭据、备份、偏好设置或 `Library.json`；请使用 `<HOME>/<redacted-folder>` 等占位符。
- 安全问题请按 [`SECURITY.md`](SECURITY.md) 私下报告。

### 提交 PR

保持改动聚焦，说明行为变化、安全与隐私影响、已执行的验证及已知限制。新增界面文字同时提供英文和简体中文，不提交构建产物或个人数据。
