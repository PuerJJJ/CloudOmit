<img src="docs/images/icon.png" width="80" height="80" alt="CloudOmit">

# CloudOmit

[English](README.md) · 简体中文

**项目留在 iCloud 云盘，可重建的缓存只留在 Mac。** CloudOmit 是一个原生菜单栏工具。你可以查看系统报告的上传、下载活动，先预览缓存大小，再决定排除哪些目录，不用移动项目或修改开发路径。

[**下载 v0.1.0**](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.0) · [DMG](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.0/CloudOmit-0.1.0-universal.dmg) · [ZIP](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.0/CloudOmit-0.1.0-universal.zip) · [SHA-256](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.0/SHA256SUMS.txt) · [使用指南](docs/Guide.zh-CN.md) · [MIT 许可](LICENSE)

macOS 14 及以上 · Apple 芯片与 Intel 通用版 · SwiftUI + AppKit · 简体中文 / English

> **排除前请确认：** iCloud 可能移除云端和其他设备上的副本。先检查其他设备有无独有修改，并做好独立备份。“恢复同步”是让**当前本机内容**重新加入同步，不是找回历史版本。自动排除和本地备份默认均关闭。

![CloudOmit 概览：示例上传进度、目录数量和预计减少的同步量](docs/images/overview-zh-CN.png)

*截图来自实际界面，项目名、文件名和进度均为演示数据。*

## 免编译安装

1. 从[同一发布页](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.0)下载 DMG 或 ZIP 和校验文件，计算所下载文件的 SHA-256，逐字对比对应的一行。例如：

```sh
cd ~/Downloads
shasum -a 256 CloudOmit-0.1.0-universal.dmg
```

2. 打开 DMG，将 CloudOmit 拖入“应用程序”；或解压 ZIP 后将应用移入“应用程序”，从访达打开。
3. **公开版使用 ad hoc 签名，没有 Developer ID 签名，未经 Apple 公证。** macOS 可能阻止首次启动。仅在来源可信、校验一致时，尝试打开一次，再到“系统设置 → 隐私与安全性 → 仍要打开”单独允许本应用（如果提供此选项）。不要关闭系统安全保护。也可以自行编译。

## 建议先这样用

1. **先观察。** 菜单栏可显示图标、进度、速度或项目数。系统会动态调整批次，总项数会变，**不是还剩多少文件没上传**。进度 100% 或暂时没有读数，都不能证明另一台设备已收到文件。
2. **只添加一个项目。** 在“项目管理”选择 iCloud 云盘，或已启用 iCloud 的“文稿”“桌面”内的一个项目。初始不登记任何目录，首次扫描只读。含有 `.git` 的仓库可以登记，仓库元数据受保护。
3. **先看后改。** 在“排除管理”核对路径、文件数和预计减少的同步量，先用可重建的小缓存试一次。需要时先在“设置 → 备份”开启本地校验副本。估算基于本机逻辑大小，不代表实际释放的 iCloud 配额。
4. **按项目开启自动排除。** 只有明确新建、规则匹配且检查通过的缓存才可自动处理，如有项目清单的 `node_modules`。启动时会检查已有记录，只有同一目录身份且仍符合条件才可补回标记。重建目录、自定义规则、事件不明确或已有云端副本时，需要人工复核或会被拒绝。
5. **恢复与暂停。** 恢复前先记录持久例外，避免再次自动排除。暂停、移除项目或退出不会撤销原有标记；要重新同步，请先执行恢复。

<img src="docs/images/menu-zh-CN.png" alt="菜单栏示例" width="310">

## 功能与边界

- **97 条内置规则，默认启用 11 条识别规则。** 按项目特征和目录名匹配。`build`、`dist`、`.venv` 等不参与自动排除。[查看完整规则表](docs/Rules.md)。
- **不改项目路径。** 只通过 Foundation 公开属性 `ubiquitousItemIsExcludedFromSync` 设置标记。不迁移项目，不用软链接替换目录，不读写 iCloud 私有数据库，不重启同步进程。工具不能强制上传、修复云盘后台或仅凭停滞断言网络故障。
- **写入前复核。** 校验目录身份、祖先、云端状态和目录树。共享项、占位文件、应用包、受保护数据和不安全链接都可能阻止操作。回读只确认本机标记，不表示云端处理完成。
- **访达集成可选。** 在系统扩展设置中开启 CloudOmit Finder，或使用访达“服务”菜单。“排除 iCloud 同步”“恢复同步”都只发起复核，仍需在主应用确认。菜单位置、登录项和可用性取决于系统和签名，不可用时请用主窗口。
- **数据留在本机。** 全局进度来自系统公开通知；文件明细限于已登记项目。路径、规则、恢复例外及最多 300 条活动记录仅保存在本机，备份可能包含完整文件。无遥测，不需输入 iCloud 凭据。

<details><summary>查看规则中心</summary>

![规则中心示例](docs/images/rules-zh-CN.png)

</details>

## 开发与验证

使用 Xcode 26 或更高版本、macOS 26 或更新的 SDK、XcodeGen 2.41 以上。无第三方 Swift 依赖。生成工程后可在 Xcode 中运行 CloudOmit 方案。

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES test
open CloudOmit.xcodeproj
```

[实测范围与打包命令](docs/Validation.md) · [十万文件基准](docs/Performance.md) · [架构说明](docs/Architecture.md) · [贡献指南](CONTRIBUTING.md) · [安全报告](SECURITY.md) · [更新记录](CHANGELOG.md)

## 调研参考

独立实现，以下为设计时查阅的公开资料与同类项目，不是运行依赖：[Apple Foundation](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [Cargo #16728](https://github.com/rust-lang/cargo/pull/16728) · [exclude-icloud-artifacts](https://github.com/amosavian/exclude-icloud-artifacts) · [SyncGlass](https://github.com/alberti42/SyncGlass)。

本项目与 Apple 无隶属关系。iCloud、macOS 均为 Apple Inc. 的商标。
