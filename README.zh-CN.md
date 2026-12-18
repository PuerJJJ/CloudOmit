<img src="docs/images/icon.png" width="80" height="80" alt="CloudOmit">

# CloudOmit

[English](README.md) · 简体中文

**项目留在 iCloud 云盘，可重建的缓存只留在 Mac。** CloudOmit 是一个原生 macOS 菜单栏工具：查看系统报告的上传、下载活动，自动识别 iCloud 同步位置，先只读预览缓存，再由你逐项确认是否排除，不用搬走项目或修改开发路径。

[**下载 v0.1.2**](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2) · [DMG](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.dmg) · [ZIP](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.zip) · [SHA-256](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/SHA256SUMS.txt) · [使用指南](docs/Guide.zh-CN.md) · [MIT 许可](LICENSE)

macOS 14 及以上 · Apple 芯片与 Intel 通用版 · SwiftUI + AppKit · 简体中文 / English

> **不建议不了解的人随意使用。** CloudOmit 会改变 iCloud 的同步排除状态。**排除后，iCloud 可能移除云端副本和其他设备上的副本；“恢复同步”只重新处理当前本机文件，不是撤销，也找不回历史版本。** 如果你不能判断一个目录是否可以重新生成，请不要使用本工具，或先请熟悉的人帮你确认。重要项目请保留独立备份。自动排除和本地备份默认均关闭；首次启动必须在安全提示中勾选确认后才会开始运行。

![CloudOmit 概览：合成演示数据与透明玻璃界面](docs/images/overview-zh-CN.png)

*截图来自实际构建的应用界面；项目名、文件路径和传输数据均为演示数据，背景统一使用纯白色，用于展示半透明材质，不代表你的桌面。*

## 它解决什么问题

CloudOmit 来自一次真实的 iCloud 排查。很多代码项目放在 iCloud 云盘或 iCloud 同步的“文稿”里，依赖、虚拟环境和构建产物（如 `node_modules`、`DerivedData`、`.venv`）会生成大量小文件。系统曾长期显示“正在上传 **62,032 个项目**”，停在 **8.49 GB / 8.81 GB**；数量在五万多和六万多之间变化，每天最后一批都像“正在上传”却迟迟不结束。排查时切换 Wi‑Fi、手机热点、重启应用或做普通网络探测，都不能稳定解决——网络可以连通时，iCloud 自己的后台队列、元数据提交和云端状态仍可能没有进展。因此，不能简单断言“都是网络问题”，也不能保证清理某个目录就能修好 iCloud。

CloudOmit 处理的是其中**可避免的那部分负担**：

- **项目继续留在原路径。** 不把项目搬出 iCloud，不修改项目路径，不创建软链接替代目录，不删除 `node_modules` 迫使你每次重新安装，也不读写 iCloud 私有数据库或重启同步进程。
- **只排除明确登记的可重建缓存。** 通过 Foundation 公开的 `ubiquitousItemIsExcludedFromSync` 属性，仅对选定项目内通过检查的缓存子目录设置排除标记；源代码、笔记、应用包、`.git`、凭据和其他受保护内容不会被当作缓存目标。
- **减少 iCloud 需要搬运的文件量。** 大量可重新下载的依赖和构建产物不再参与同步，项目源代码和文档仍可在原位置同步，节省的是本机逻辑大小估算，不保证 iCloud 配额立即变化。
- **先看清楚，再决定。** 自动识别只读；已有缓存需要人工确认；自动排除需要按项目主动开启并满足严格条件。工具会校验身份、祖先、云端状态和目录树，写入前再次复核。

**它不能做什么：** CloudOmit 不是 iCloud 修复服务，不能强制上传、修复 iCloud 后台或 icloud.com 状态，也不能保证所有卡住的队列都会恢复。如果 iCloud 服务、账号状态或系统后台本身异常，请按 Apple 官方途径单独处理；CloudOmit 不取代系统诊断，也不会声称某个网络或缓存是唯一根因。

## v0.1.2 更新

- **点击通知进入实时传输**：长时间没有进展时，即使主窗口已关闭也会发出通知；点击通知会激活 CloudOmit 并直接打开“实时传输”。
- **规则一键预设**：规则中心新增 **推荐**（默认选择）、**加强**（常见依赖与构建缓存）和 **最强**（全部内置规则）。预设只改变识别范围，标记“先确认”的规则仍需确认，绝不会因此变成自动排除。
- **文档与截图更清楚**：README 补充不安装替代方案、`.DS_Store` 排查和新界面说明；所有预览截图统一为纯白背景，并新增实时传输页面截图。
- **验证**：70 项 XCTest 全部通过，包含预设嵌套和范围覆盖。

## v0.1.1 更新

- **首次启动安全提示**：全新安装（以及从 v0.1.0 升级后首次启动）会弹出不可跳过的风险提示；勾选“我已阅读并理解”并继续前，不启动项目监控、不扫描、不改动任何目录。菜单栏此时显示盾牌图标。
- **自动识别 iCloud 同步位置**：通过公开 URL 资源值检测当前正在同步的 **iCloud 云盘、文稿、桌面**；有的位置才会显示，不依赖私有数据库。
- **自动识别已排除缓存（只读）**：启动后在后台只读检查这些位置中已被 macOS 标为排除的已知缓存目录，概览显示数量、文件数和逻辑大小。不会自动登记项目、恢复或修改任何目录；达到扫描上限或读取失败会明确提示结果可能不完整。
- **透明玻璃窗口**：默认启用原生透明玻璃材质，设置 → 通用 → **窗口材质** 可切换“透明玻璃（默认）”或“经典纯色”；系统“降低透明度”开启时自动回退为不透明，保证可读性。
- **菜单栏更小、更完整**：默认同时显示 **速度 + 百分比 + 批次项数**，例如 `↓ 1.2 MB/s · 72% · 162` 或 `↑ 2.2 MB/s · 72% · 162`；同时有上传与下载时同时显示两个方向的速度。上传中使用 `icloud.and.arrow.up`，上传完成后短暂显示 `checkmark.icloud.fill`；批次项数不是剩余数量。仍可在设置中选仅图标、百分比、速度或数量。
- **卡顿与规则中心修复**：扫描改为用本地文件元数据遍历，不再为每个文件向 iCloud FileProvider 查询属性；规则中心的整页不再被后台扫描禁用，滚动与开关操作保持可用，并允许连续修改规则后合并重扫。
- **实测提速**：同一合成 10 万文件基准，完整扫描从 `10.66 s` 降到 `1.61 s`，单项目增量从 `52.46 ms` 降到 `7.02 ms`。这是本机单次采样，不代表所有磁盘都是同一速度。详见[性能记录](docs/Performance.md)。

## 下载与安装

发布页提供 Apple 芯片和 Intel 通用包，DMG 与 ZIP **任选其一**，并同时发布 `SHA256SUMS.txt`：

```sh
cd ~/Downloads
shasum -a 256 CloudOmit-0.1.2-universal.dmg
```

1. 从[同一发布页](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2)下载安装包和校验文件，将计算出的 SHA-256 与对应行逐字比较；如果使用 ZIP，请替换为 ZIP 文件名。
2. 打开 DMG 把 CloudOmit 拖入“应用程序”，或解压 ZIP 后把应用移入“应用程序”，再从访达打开。
3. **公开版使用 ad hoc 签名，没有 Developer ID 签名，未经 Apple 公证。** macOS 可能阻止首次启动。只有在来源可信、校验一致并决定信任该构建时，才继续；遇到阻止时按[用户指南](docs/Guide.zh-CN.md)从“系统设置 → 隐私与安全性 → 仍要打开”单独允许该应用。**不要关闭 Gatekeeper、SIP 或移除安全元数据。** 不接受 ad hoc 签名或无法校验时，请从源码自行构建。

## 首次启动会发生什么

启动后会先出现安全提示窗口，列出以下后果：

- 排除可能移除云端及其他设备上的副本；
- 不能把源代码、文档、照片、数据库、`.git`、凭据或无法重建的内容当作缓存；
- 恢复只处理当前本机文件，找不回旧版本；
- 本工具不能强制上传或修复 iCloud 后台；
- 本地备份默认关闭，重要数据请另行备份。

只有勾选确认框后“我已理解，继续”才可点击。确认前不会开始监控、发现扫描或排除；此时退出不会改动任何内容。待确认时菜单栏显示 `exclamationmark.shield.fill`，菜单里也会提示先阅读风险。

![首次启动安全提示](docs/images/consent-zh-CN.png)

## 建议先这样用

1. **先只读查看。** 确认安全提示后，概览会自动列出检测到的 iCloud 同步位置，并只读查找已标记为排除的已知缓存。它不会自动添加项目或更改同步。要复核或恢复某个已识别目录，请在“项目管理”中添加它所属的上级项目。
2. **只添加一个项目。** 在“项目管理”选择 iCloud 云盘，或已启用 iCloud 的“文稿”“桌面”内的一个项目。初始不登记真实项目，首次扫描只读。包含 `.git` 的仓库可以登记，仓库元数据受保护。也可以直接点击概览中的 iCloud 位置按钮从那里选择项目。
3. **先看后改。** 在“排除管理”核对路径、文件数和预计减少的同步量，先用可重建的小缓存试一次。需要时先在“设置 → 备份”开启本地校验副本。备份默认关闭，估算基于本机逻辑大小，不代表实际释放的 iCloud 配额。
4. **按项目开启自动排除。** 只有明确新建、匹配默认内置规则且检查通过的缓存才可能自动处理，例如有项目清单的 `node_modules`。启动时会检查已有记录，只有同一目录身份且仍符合条件才可自动补回标记。重建目录、自定义规则、事件不明确、已有云端副本或上传/共享状态不明确时，需要人工复核或会被拒绝。
5. **恢复与暂停。** 恢复前会先记录持久例外，避免之后自动再次排除；恢复只让 iCloud 重新处理当前内容，不找回历史版本。暂停、移除项目或退出应用都不会撤销已设置的排除标记；要让目录重新同步，请先执行恢复。

<img src="docs/images/menubar-zh-CN.png" alt="菜单栏组合显示示例：上传速度、百分比、批次项数" width="366">

![菜单栏弹出面板示例](docs/images/menu-zh-CN.png)

![统一纯白背景下的实时传输页面截图](docs/images/transfers-zh-CN.png)

## 功能与安全边界

- **内置规则与手动复核**：97 条内置规则，默认启用 11 条识别规则；`build`、`dist`、`.venv` 等更宽泛的目录默认只识别、不自动处理。规则页可用 **推荐 / 加强 / 最强** 一键选择，自定义规则会保留。[查看完整规则表](docs/Rules.md)。规则中心目录可独立滚动，修改开关会立即保存并请求后续扫描。
- **不改项目路径**：只通过公开属性设置标记，不迁移项目、不用软链接替换目录、不读写 iCloud 私有数据库、不重启同步进程。工具不能强制上传、修复云盘后台或仅凭停滞断言网络故障。
- **写入前复核**：校验目录身份、祖先、云端状态和目录树。共享项、占位文件、应用包、受保护数据和不安全链接都可能阻止操作。回读只确认本机标记，不表示云端处理完成。
- **访达集成可选**：在系统扩展设置中开启 CloudOmit Finder，或使用访达“服务”菜单。“排除 iCloud 同步”“恢复同步”都只发起复核，仍需在主应用确认。菜单位置、登录项和可用性取决于系统和签名，不可用时请用主窗口。
- **玻璃与外观选项**：在“设置 → 通用 → 窗口材质”选择“透明玻璃（默认）”或“经典纯色”；“外观”可单独选择跟随系统、浅色或深色。透明玻璃会显示桌面透过磨砂窗口的效果；真实应用使用系统材质，本文截图统一使用纯白预览背景。

![设置页：窗口材质与菜单栏显示选项](docs/images/settings-zh-CN.png)

- **数据留在本机**：全局进度来自系统公开通知；文件明细限于已登记项目；自动发现结果仅保存在运行内存。路径、规则、恢复例外及最多 300 条活动记录仅保存在本机，备份可能包含完整文件。无遥测，不需输入 iCloud 凭据。

## 不想安装软件时怎么办

CloudOmit 不是必装工具。最干净、只用系统自带功能的替代方案，是把代码项目放在 iCloud 之外，用 Git 同步源码：

1. **先把项目复制出 iCloud。** 在访达中把项目从 iCloud 云盘复制到本机这样的目录：`~/Developer`。打开副本并运行需要的构建或测试，确认文件完整。在副本验证并另行备份之前，不要删除 iCloud 里的原项目。
2. **依赖在本机重建。** 在本地项目中重新安装依赖，源码用 Git 远程仓库或其他你控制的备份同步。`node_modules`、`DerivedData`、`.venv`、`build`、`dist` 等生成目录就不再经过 iCloud。
3. **如果项目必须留在 iCloud**，macOS 访达没有受支持的“只忽略某个子文件夹”开关。不借助 CloudOmit 等工具时，可靠做法是在本机克隆项目来开发，只把源码或少量文档留在 iCloud。部分工具链支持把缓存位置改到本机磁盘；除非确认工具链支持，否则不要依赖符号链接。
4. **临时卡住时**，先备份、关闭正在写入项目的应用，再按下面的 `.DS_Store` 步骤排查。这些步骤不能修复异常的 iCloud 后台服务；如果重启后仍不前进，请联系 Apple 支持。

## iCloud 卡在 `.DS_Store` 怎么办

`.DS_Store` 是访达生成的隐藏元数据文件，不是项目源码，也不是缓存目录。CloudOmit 只对目录应用规则，不会删除单个文件，因此它不能排除或清理 `.DS_Store`；它出现在传输队列里，往往是访达或 iCloud 同步状态异常的表现，并不代表这个大文件本身值得保留。

如果项目已经备份，并且文件都已下载到本机：

```sh
# 先只预览；请把路径替换为实际卡住的项目目录。
project="$HOME/Library/Mobile Documents/com~apple~CloudDocs/你的项目"
find "$project" -name .DS_Store -type f -print

# 核对清单并确认已有备份后，再只删除访达元数据。
find "$project" -name .DS_Store -type f -delete
killall Finder
```

等待一会儿，让 iCloud 重新处理队列；如果仍没有变化，可重新打开相关应用或重启 Mac。不要使用范围过大的 `rm -rf`，不要删除 `.git`，不要读写 iCloud 私有数据库，也不要关闭 Gatekeeper 或 SIP。如果 `.DS_Store` 不断被重新创建并再次卡住，请按上面的方法把项目移出 iCloud，而不是反复和这个元数据文件较劲。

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

当前源码：70 项 XCTest 全部通过，包含规则预设的嵌套与覆盖检查，以及自动发现、菜单栏聚合和规则滚动实现；导出的规则页可滚内容高度为 6168 pt、视口 306 pt，显示 **推荐 11 / 加强 83 / 最强 97**，并成功滚动到底部 Build Artifacts/Testing 区域。v0.1.1 发布验证另行通过了临时真实 iCloud 目录排除/恢复、FSEvents 端到端检查，以及 3 个活跃位置共 115,732 个目录项的只读发现。详见[实测范围](docs/Validation.md)与[打包验证](docs/Validation.md#reproduce-offline-checks--复现离线检查)。

[中文指南](docs/Guide.zh-CN.md) · [实测范围](docs/Validation.md) · [性能](docs/Performance.md) · [架构说明](docs/Architecture.md) · [贡献指南](CONTRIBUTING.md) · [安全报告](SECURITY.md) · [更新记录](CHANGELOG.md)

## 调研参考

独立实现，以下为设计时查阅的公开资料与同类项目，不是运行依赖：[Apple Foundation](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [Cargo #16728](https://github.com/rust-lang/cargo/pull/16728) · [exclude-icloud-artifacts](https://github.com/amosavian/exclude-icloud-artifacts) · [SyncGlass](https://github.com/alberti42/SyncGlass)。

本项目与 Apple 无隶属关系。iCloud、macOS 均为 Apple Inc. 的商标。
