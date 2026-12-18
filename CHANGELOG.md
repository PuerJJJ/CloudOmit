# Changelog · 更新记录

## [0.1.2](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2) — 2026-12-18

- Clicking a stalled-transfer notification now activates CloudOmit and opens **Transfers**; stall detection also runs while the main window is closed. 点击传输停滞通知会激活 CloudOmit 并打开“实时传输”；主窗口关闭时仍会检测停滞。
- Added one-click **Recommended**, **Enhanced**, and **Strongest** rule presets without bypassing confirmation rules. 新增规则“推荐 / 加强 / 最强”一键预设，不绕过需要确认的规则。
- README now explains no-install alternatives and safe `.DS_Store` troubleshooting, and all preview screenshots use one solid white backdrop with a new Transfers screenshot. README 补充不安装替代方案与 `.DS_Store` 安全排查，所有预览截图统一为纯白背景并新增实时传输截图。
- Added a preset-nesting unit test; all 70 XCTest cases pass in the current source checkout. 新增预设层级单元测试；当前源码 70 项 XCTest 全部通过。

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
