# CloudOmit 工程交接 · Engineering handoff

> 最后核对：2026-12-21 10:26 CST（UTC+8）。本文件帮助下一位维护者或编码代理在不接触真实用户数据的情况下接手。发布事实以标签、GitHub Release 和 [Validation](Validation.md) 为准；本机状态会变化，不是发布包的一部分。

## 1. 当前交付状态

| 项目 | 状态 |
| --- | --- |
| 发布版本 | **CloudOmit 0.2.0**，macOS 14+，Apple 芯片与 Intel 通用版 |
| GitHub Release | [v0.2.0](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.2.0)，已正式发布并标记 **Latest** |
| 发布标签 | `v0.2.0` 指向 `fc072f311deb154a9c24e194726e3de811cdbf29`，提交为 `Release CloudOmit 0.2.0` |
| 源码分支 | `main` 与 `origin/main` 同步；发布后的纯文档提交可以领先于标签，不改变已发布二进制 |
| 工作流 | [CI 50710909307](https://github.com/PuerJJJ/CloudOmit/actions/runs/50710909307) 与 [Release 50710938967](https://github.com/PuerJJJ/CloudOmit/actions/runs/50710938967) 均成功 |
| 自动测试 | 77 项 XCTest，全部通过，0 失败，0 跳过 |
| 公开资产 | `CloudOmit-0.2.0-universal.dmg`、`CloudOmit-0.2.0-universal.zip`、`SHA256SUMS.txt`，均已上传、重新下载并校验 |
| 本机安装 | `~/Applications/CloudOmit.app` 已升级到 0.2.0（Build 4），主程序和访达扩展均为 0.2.0，现有 Apple Development 签名、Finder 扩展注册和配置保留 |

公开产物摘要：

- DMG：`4,535,867` bytes，SHA-256 `1ab6a1917a274fe99cc0fe607b1c4e51d59e8c0f2a70ccc0081954b7a8495521`
- ZIP：`3,369,003` bytes，SHA-256 `d39f49550dc13a59c60290577532d04dec3ab3ab6133f0f66d981693fd42e221`
- 校验和文件：`192` bytes，SHA-256 `ee538a1b8b3b1e14db68131230ca88196357a855f19ef83ab2046d45a3c283ae`

公开包是 ad hoc 签名、未公证。本机安装包用已有 Apple Development 身份为双架构构建，内容相同但签名哈希不同，这是预期行为。

## 2. 先读什么

1. [README.zh-CN.md](../README.zh-CN.md) / [README.md](../README.md)：v0.2.0 功能、下载、安全提示，以及免安装 Apple Foundation 教程。
2. [Guide.zh-CN.md](Guide.zh-CN.md) / [Guide.md](Guide.md)：完整操作、恢复、失败状态、性能边界和 FAQ。
3. [Architecture.md](Architecture.md)：模块边界、扫描/事件/安全事务、持久化和渲染生命周期。
4. [Validation.md](Validation.md)：区分历史 v0.1.2/v0.1.1 记录、v0.2.0 实际发布证据和未测范围。
5. [Performance.md](Performance.md)：合成基准的复现方法、热缓存样本和局限。
6. [SECURITY.md](../SECURITY.md) 与 [CONTRIBUTING.md](../CONTRIBUTING.md)：报告渠道、安全不变量和贡献检查。

## 3. 本机状态与用户现场（2026-12-21 核对）

- 应用位于 `~/Applications/CloudOmit.app`，状态文件位于 `~/Library/Application Support/CloudOmit/Library.json`。这些是本机用户数据，不属于仓库；不要在日志、提交、截图或远程服务里复制真实路径和内容。
- 升级 0.2.0 后，两个已登记项目的路径、规则选择、两个指定目录、354 条受管理排除、例外集合与之前一致。备份模式为关闭，自动排除开关保持用户原设置。
- 当时「待确认 236 / 处理失败 236」指向**同一批仍存在的目录**，并非幽灵记录。236 个失败目标全部存在，并都实际包含 `.icloud`/占位内容：235 条是未下载占位项导致的排除失败，1 条是指定目录的受保护内容预检失败。新增的缺失记录清理因此保留了全部 236 条，这是正确结果。
- 需要用户自行让占位内容完整下载到本机，或对可重建缓存重新生成后再次检查；含受保护内容的整目录目标应停用并改选更窄的安全缓存。不要替用户删除 `.icloud`、修改 iCloud 元数据、强行排除整棵受保护目录或清空 `Library.json`。
- 本机 `Library.json`、备份和真实截图都可能有敏感信息。交接和调试只使用合成项目、合成文件或只读的数量统计。

## 4. 源码地图

| 路径 | 职责与重点 |
| --- | --- |
| `Sources/Core/Scanner.swift` | 规则匹配、目录发现、缓存遍历、`measureTree`、指定目录的只读候选检查；热路径使用目录描述符上的 `readdir`/`fstatat` |
| `Sources/Core/Library.swift` | `Project`、`Library.json` 原子持久化、`FolderRecord`、`FolderFailure`、旧日志有限迁移、缺失失败记录清理 |
| `Sources/Core/Safety.swift` | iCloud 分类、整树快照、模拟/云端状态、安全写入、回读与写后复核；所有修改必须走这里 |
| `Sources/Core/Decisions.swift` | `AutomationContext` 与纯决策优先级；不要在 UI 重写一套判断 |
| `Sources/Core/FolderWatcher.swift` | FSEvents 批处理、根映射、新目录与不确定批次分类 |
| `Sources/Core/TransferMonitor.swift` | 公开 `Progress` 通知、文件元数据观察、限长读数、UI 展示顺序 |
| `Sources/Core/BackupStore.swift` | 可选本地备份、权限保持、校验、不自动清理备份 |
| `Sources/Core/ICloudDiscovery.swift` | 公开位置与已有排除缓存的有限只读发现，结果不落盘 |
| `Sources/App/Workspace.swift` | `@MainActor` 协调器：扫描、事件合并、复核队列、逐目录执行、持久状态与发布属性 |
| `Sources/App/FolderViews.swift` | 排除管理：状态计数、筛选快照、同类型选择、混合时分组选择按钮、失败列表、排队提示 |
| `Sources/App/TransfersView.swift` | 单次聚合、惰性传输行、异步检查 Finder 定位按钮目标；`TransferMonitor` 不驱动整页重算 |
| `Sources/App/DiscoveryView.swift`、`RulesView.swift`、`PreferencesView.swift` | 单次摘要/搜索快照、惰性规则分组、分区的系统和设置状态 |
| `Sources/App/CloudOmitApp.swift` | 菜单栏图标更新合并、隐藏面板不刷新内容、Finder Bridge、窗口生命周期 |
| `Tests/` | 77 项 Core 单元与集成级测试；App 交互主要由 Debug 预览和手动/可访问性检查验证 |

## 5. 必须保持的不变量

### 扫描、通知与响应性

- `CacheScanner` 扫描只读。普通目录遍历不逐文件请求 iCloud URL 属性；实际候选和写入前后的云端状态由 `CloudSafety` 单独检查。
- `measureTree` 统计规则目录/指定目录的逻辑文件数和字节数；普通不跟随符号链接，占位、资源包、受保护名称和别名语义不能被“优化”掉。
- `Workspace.receive` 忽略严格位于**已排除且仅本地**行内部的纯子项事件，因为这些子树已由父行覆盖。命中行本身的事件仍需考虑，例如外部去掉了排除标记。
- 仅活跃行变化的事件型增量扫描使用有界自适应间隔（`eventBurst`，最多 10 秒，空闲 30 秒后重置）。新建目录、规则/项目改动、完整重扫和显式 `scan`/立即检查必须绕过普通退避。`pendingFull` 继续使用约 45 秒完整扫描间隔。
- `scanning` 区分后台只读扫描，`busy` 仍保证扫描与前台变更串行。`blocksFolderActions` 只阻止锁定、已排队请求或非扫描前台操作；不要在后台扫描时把所有控件重新禁用。
- 最多一个 `PendingReview`。排队的是请求，恢复时按当前行重新解析，只保留仍需目标状态的行；不全时重新走正常确认。若恢复没有启动新扫描，`finished()` 仍要调度在忙期间积累的 `pendingFull`、`changed` 和 `changedProjects`。

### 手动复核与安全

- 指定目录是项目内显式、非通配符的整目录手动目标，永远不参与自动处理。缓存和指定目录分开确认；选择另一类型替换当前选择，禁止混合提交。
- 批量仅处理同状态同类型的最外层目录；确认一次后仍逐个经过身份、祖先、树和云端状态校验。一个失败不回滚或取消其他目标。
- 预检失败和实际排除/恢复写失败分开保存。成功重试、预检通过、状态达到目标才清除对应失败；预检不能覆盖已记录的实际写失败。
- 新行为：成功扫描项目时，`Library.pruneMissingFailures` 只清理 `lstat` 明确返回 `ENOENT`/`ENOTDIR` 的普通失败目标；仍存在、权限不足或其他错误保留。缺失的已配置指定目录仍会由 `ScanResult.inspect` 重新报告为预检失败，这是有意的诊断。
- `待确认` 是同步状态，`处理失败` 是尝试结果。一个仍存在的活跃目录可以合法出现在两边；不要按路径把它们从失败列表隐藏。
- 不绕过 `CloudSafety` 写锁、管理身份、根校验、链接/硬链/资源包/共享/冲突/占位项保护。不要添加自动删除、下载或修复 iCloud 私有数据库的捷径。

### 持久化与备份

- `Library.json` 保存真实路径、规则、指定目录、管理身份、例外、最多 300 条活动记录和独立 `folderFailures`。权限为 `0600`，父目录 `0700`，拒绝符号链接路径和云同步父目录。
- 日志轮转或清空 Activity 不删除失败记录或备份。移除项目/指定目录规则只改配置，绝不自动恢复已有排除。
- 备份可能包含完整文件且不加密，只保存在本机；不要把它们上传或删作“清理”。

## 6. 验证与发布手册

### 本地验证

```sh
xcodegen generate
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS,arch=arm64' \
  ONLY_ACTIVE_ARCH=YES test
bash Scripts/benchmark.sh
```

- 测试只使用合成目录/状态，不应读写真实项目。当前基线为 **77 passed / 0 failed / 0 skipped**。
- `CloudOmit.xcodeproj` 被忽略且由 `project.yml` 生成；版本源为 `MARKETING_VERSION` 和 `CURRENT_PROJECT_VERSION`。
- `Scripts/benchmark.sh` 会创建并清理临时合成树；不要把临时基准产物当真实性能保证。配对重复热缓存中位数：完整扫描 `446.628 ms → 406.740 ms`，范围扫描 `1.814 ms → 1.733 ms`；两次默认单次结果有波动，受测环境与局限见 `docs/Performance.md`。
- Debug-only `--render-preview` 写入合成截图，不能读取真实库。发布截图为中英文各一套，位于 `docs/images/`；新排除管理截图为 `exclusions-zh-CN.png` / `exclusions-en.png`。

### 新版本公开发布

`v0.2.0` 已存在，发布工作流会拒绝重复发布。未来更改必须使用新版本号，不要移动已发布标签。

```sh
# 示例：先完成新版本的版本号、CHANGELOG、README 和 GUIDE，再提交推送
xcodegen generate
git tag -a vX.Y.Z -m "CloudOmit X.Y.Z"
git push origin main vX.Y.Z
gh workflow run release.yml --ref main -f tag=vX.Y.Z
gh run watch <release-run-id>
gh release download vX.Y.Z --dir /tmp/cloudomit-assets
(cd /tmp/cloudomit-assets && shasum -a 256 -c SHA256SUMS.txt)
bash Scripts/verify-release.sh /tmp/cloudomit-assets
gh release edit vX.Y.Z --draft=false --latest --title "CloudOmit X.Y.Z" --notes-file <reviewed-notes>
```

工作流先创建 **draft**。只有下载资产、服务端摘要、版本、双架构和 `verify-release.sh` 均通过后才正式 publish。公开包为 ad hoc 签名，不应声称 Developer ID 签名或 Apple 公证。本机开发者构建可与公开签名不同，但版本必须一致。

## 7. 已知边界、风险与后续建议

1. **现场未解决的数据条件。** 235 条缓存阻塞和 1 条受保护目录预检属于真实用户数据状态，不是靠改 UI 计数解决。未经用户明确授权，不删除占位项、不改变同步标记、不移动受保护文件。
2. **TransferMonitor 多来源完成行为。** `finishProgressEntry` 在一个 Progress 来源完成/取消时调用 `detachAllProgressSources(for:)`，会结束同一 TransferKey 的其他来源。这是较早版本的既有行为，v0.2.0 review 标记过该风险，未在本轮改动。若修改，先增加“同一路径多个 Progress 来源先后完成/取消”的确定性测试并确认去重语义，避免旧来源把完成状态翻回 active。
3. **发现页嵌套覆盖。** `DiscoveryPanel` 隐藏已精确出现在 `trackedPaths` 的目录；若用户只登记了某个已排除父目录，发现结果中的嵌套已排除子项可能仍显示。低风险展示问题，改动时保持只读且不要自动添加项目。
4. **实机验证范围。** v0.2.0 没有执行新的真实 iCloud 写入或跨设备传播实验。Intel、旧版受支持 macOS、重启登录、通知点击实际路由、Finder 菜单实际点击、实体滚轮、其他 Mac 上隔离下载后的首次启动仍未验证。
5. **性能观察不是承诺。** 一次打开排除管理的 44 秒采样使用约 0.36 秒 CPU（平均单核 0.82%），其间有短扫描和空闲；真实 iCloud 活跃度会改变周期性工作。继续优化前先用事件/进程采样定位，不要通过删除安全检查或把刷新定时器盲目拉长来“降占用”。
6. **自动化和文档。** 核心回归在 XCTest；App 选择/排队主要靠手动可访问性验证。新增的缺失失败清理单元测试覆盖“确定缺失 vs 仍存在”，尚未为权限拒绝等非 `ENOENT`/`ENOTDIR` 错误注入专门用例；加测试时不要为了制造错误而修改用户文件权限。新增 UI 行为时同时更新中英文 Guide/README，并在合成预览下检查窄窗口（约 860 px）布局与禁用文字，避免长英文标签截断。

## 8. 交接完成条件

接手后先运行 `git status --short --branch`、查看 `git log --oneline --decorate -4`，确认 `v0.2.0` 标签和 Release 状态。做代码变更前在工作副本或独立 worktree 中验证；提交前保持测试、双语行为、安全边界与文档一致。不要把本机 `Library.json`、备份、app 偏好、签名凭据或临时构建目录提交到仓库。
