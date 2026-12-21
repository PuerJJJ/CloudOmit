# Changelog · 更新记录

## Unreleased

- Documentation only: added [Engineering handoff](docs/HANDOFF.md), recorded v0.2.0 release asset checks, and added the FAQ explaining why Review and Failed can contain the same active folders. 仅文档更新：新增工程交接，补充 v0.2.0 发布产物校验记录，并说明「待确认」和「处理失败」为何可能包含同一批活跃目录。 No application binary changed. 不改变应用二进制。

## [0.2.0](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.2.0) — 2026-12-21

- Added manual-only **Specified folders**: preview explicit project-relative subfolders on Rules, confirm whole-folder exclusion separately in Local folders, and keep protected content blocked during preflight. Specified folders never run automatically, and removing a rule does not restore existing exclusions. 新增仅手动处理的“指定目录”：在规则页预览显式项目内相对子目录，到「排除管理」单独确认整目录排除，预检继续阻止受保护内容；指定目录不参与自动处理，移除规则不会恢复已有排除。
- Added bulk review with one confirmation per batch for same-direction outermost folders (caches and specified folders are confirmed separately), plus persisted per-folder failure records with reason filters and retry/recheck actions. Clearing Activity keeps unresolved failures and backups, and scoped rescans let an excluded specified folder cover nested caches while project rule edits clear baseline readiness. 新增批量复核，每批一次确认同方向的最外层目录（缓存与指定目录分开确认），并新增持久逐目录失败记录、原因筛选和重试/重新检查；清空活动保留未解决失败与备份，范围重扫允许已排除指定父目录覆盖嵌套缓存，规则改动会清除基线。

- Refined scanning, event handling, review queueing, and list rendering: the scanner traverses directories through an open descriptor with relative `fstatat` metadata and computes per-entry file-type, placeholder, protected-name, and bundle-name flags once from the basename; Workspace caches excluded paths to filter events strictly inside excluded rows, adapts event-only incremental rescan spacing, separates background scanning from foreground busy, and permits one queued pending review that re-resolves desired state when resumed; FolderList builds one filter snapshot per render and restricts selection to visible homogeneous rows; Discovery, Rules, and Preferences use lighter snapshots/lists and split section state. 优化扫描、事件处理、复核排队与列表渲染：扫描器通过已打开目录描述符和相对 `fstatat` 读取元数据，并基于小写名称一次计算类型、占位、受保护名称与资源包名称标志；Workspace 缓存已排除路径以过滤已排除行内部事件、为事件型增量重扫自适应退避、区分后台扫描与前台忙碌，并允许一个排队复核请求在恢复时重新解析目标状态；FolderList 每次渲染生成一次筛选快照，并只允许选择可见的同类型同状态行；发现、规则和设置页采用更轻量的快照/列表与分区状态。
- The final local source passed 77 XCTest cases (including pruning missing failure records). A paired repeated warm comparison on the same synthetic 100,000-file harness measured a full-scan median of `446.628 ms` in the previous comparison source and `406.740 ms` in the final source (7 runs each; incremental `1.814 ms` → `1.733 ms`). Two default single runs of the final source varied (`590.323 ms`/`2.813 ms` and `454.877 ms`/`2.056 ms`, full/incremental). These are local observed samples, not a statistical guarantee; details are in [Performance](docs/Performance.md). 最终源码本地通过 77 项 XCTest（包括清理已删除目标的失败记录）。同一 10 万文件合成测试程序上的配对重复热缓存对比显示，完整扫描中位数从前一轮对比源码的 `446.628 ms` 降至最终源码的 `406.740 ms`（各 7 次，增量 `1.814 ms` → `1.733 ms`）。最终源码两次默认单次运行存在波动（完整/增量分别为 `590.323 ms`/`2.813 ms` 与 `454.877 ms`/`2.056 ms`）。这些是本地观测样本，不是统计保证；详见[性能记录](docs/Performance.md)。
- Unresolved failure records for targets that no longer exist are removed after a successful project scan, while records whose paths still exist or cannot be inspected remain. A configured specified folder that disappears can still be reported as a preflight problem. 成功扫描项目后，会清理目标已不存在的未解决失败记录；路径仍存在或无法检查的记录会保留。已配置的指定目录若消失，仍可作为预检问题显示。
- Expanded the English and Chinese guides, architecture and security notes, and added a no-install README tutorial using Apple's public Foundation sync-exclusion API on a disposable empty test folder. 完善中英文指南、架构与安全说明，并在 README 增加免安装教程，使用 Apple 公开的 Foundation 同步排除 API 操作一次性空测试目录。


## [0.1.2](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2) — 2026-12-18

- Clicking a stalled-transfer notification now activates CloudOmit and opens **Transfers**; stall detection also runs while the main window is closed. 点击传输停滞通知会激活 CloudOmit 并打开“实时传输”；主窗口关闭时仍会检测停滞。
- Added one-click **Recommended**, **Enhanced**, and **Strongest** rule presets without bypassing confirmation rules. 新增规则“推荐 / 加强 / 最强”一键预设，不绕过需要确认的规则。
- README now explains no-install alternatives and safe `.DS_Store` troubleshooting, and all preview screenshots use one solid white backdrop with a new Transfers screenshot. README 补充不安装替代方案与 `.DS_Store` 安全排查，所有预览截图统一为纯白背景并新增实时传输截图。
- Added a preset-nesting unit test; all 70 XCTest cases passed for v0.1.2. 新增预设层级单元测试；v0.1.2 共 70 项 XCTest 全部通过。

## [0.1.1](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.1) — 2026-12-18

- Added a blocking first-run safety notice with explicit acknowledgement. Before acceptance, no project watcher, discovery scan, or exclusion starts. 新增首次启动阻塞式安全提示与明确勾选；确认前不启动监控、发现扫描或排除。
- Added public-API detection of active iCloud Drive, Documents, and Desktop locations, plus a bounded read-only scan for already-excluded known cache folders on Overview. Results stay in memory and never auto-add or modify folders. 新增公开 API 的 iCloud 位置识别和已有排除缓存只读检测；结果仅存内存，不自动登记或修改目录。
- Added Translucent Glass window material (default), a Classic Opaque option, and automatic fallback when Reduce Transparency is enabled. 新增默认透明玻璃窗口材质、经典纯色选项，以及“降低透明度”下的自动回退。
- Added compact combined menu bar metrics (speed + percentage + batch item count), distinct upload-in-progress (`icloud.and.arrow.up`) and upload-finished (`checkmark.icloud.fill`) icons, and automatic one-time migration of the previous icon-only default. 新增紧凑组合菜单栏指标（速度 + 百分比 + 批次项数）、上传中/上传完成两个不同图标，并一次性迁移旧版默认仅图标设置。
- Reworked scanning to use local `lstat` metadata instead of per-entry iCloud URL resource prefetch; kept the Rules list enabled and scrollable during background scans, allowed rule edits while a scan is active, and coalesced follow-up scans. 重写扫描为本地元数据遍历，避免逐文件 iCloud 属性查询；规则列表在后台扫描时保持可滚动、可修改，并合并后续重扫。
- Added tests for discovery and menu bar aggregation; all 69 XCTest cases pass. Single warm synthetic 100,000-file benchmark improved from 10.66 s to 1.61 s (incremental 52.46 ms to 7.02 ms). 新增发现与菜单栏聚合测试，69 项 XCTest 全过；同一合成 10 万文件基准从 10.66 秒降到 1.61 秒。

Read [validation limits](docs/Validation.md) and the [guide](docs/Guide.md) before using exclusions. 使用前请阅读[实测边界](docs/Validation.md)与[中文指南](docs/Guide.zh-CN.md)。

## [0.1.0](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.0) — 2026-12-18

First public release for macOS 14+ / 首个公开版本，面向 macOS 14 及以上。

- Native menu bar and management window with English and Simplified Chinese, light and dark appearances, optional login launch and notifications. 原生菜单栏和管理窗口，支持中英文、深浅色、可选登录启动与通知。
- Live, best-effort system progress, per-project file observations and warnings about lack of movement. 观察系统传输进度和项目文件状态；长时间没有进展时提示，不把批次总数当成剩余量。
- 97 rules, read-only discovery and per-project opt-in automation with FSEvents. 内置 97 条规则，首次扫描只读，自动排除需按项目开启。
- Public sync-exclusion property, guarded preflight, verified optional backups, persistent restore exceptions and local activity history. 使用公开属性，写入前复核，可选校验备份，保留恢复例外和本机活动记录。
- Finder Sync and Services open confirmation in the main app. 访达扩展和“服务”菜单只打开主应用复核。
- Universal DMG and ZIP with SHA-256. Ad hoc signed; **not notarized**. 通用 DMG、ZIP 和 SHA-256 校验清单，公开包为 ad hoc 签名，**未经公证**。

Read [validation limits](docs/Validation.md) and the [guide](docs/Guide.md) before using exclusions. 使用前请阅读[实测边界](docs/Validation.md)与[中文指南](docs/Guide.zh-CN.md)。
