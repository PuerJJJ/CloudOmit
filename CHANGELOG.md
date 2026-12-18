# Changelog · 更新记录

## [0.1.0](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.0) — 2026-12-18

First public release for macOS 14+ / 首个公开版本，面向 macOS 14 及以上。

- Native menu bar and management window with English and Simplified Chinese, light and dark appearances, optional login launch and notifications. 原生菜单栏和管理窗口，支持中英文、深浅色、可选登录启动与通知。
- Live, best-effort system progress, per-project file observations and warnings about lack of movement. 观察系统传输进度和项目文件状态；长时间没有进展时提示，不把批次总数当成剩余量。
- 97 rules, read-only discovery and per-project opt-in automation with FSEvents. 内置 97 条规则，首次扫描只读，自动排除需按项目开启。
- Public sync-exclusion property, guarded preflight, verified optional backups, persistent restore exceptions and local activity history. 使用公开属性，写入前复核，可选校验备份，保留恢复例外和本机活动记录。
- Finder Sync and Services open confirmation in the main app. 访达扩展和“服务”菜单只打开主应用复核。
- Universal DMG and ZIP with SHA-256. Ad hoc signed; **not notarized**. 通用 DMG、ZIP 和 SHA-256 校验清单，公开包为 ad hoc 签名，**未经公证**。

Read [validation limits](docs/Validation.md) and the [guide](docs/Guide.md) before using exclusions. 使用前请阅读[实测边界](docs/Validation.md)与[中文指南](docs/Guide.zh-CN.md)。
