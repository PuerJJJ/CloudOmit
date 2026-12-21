# Validation · 验证记录

CloudOmit 0.2.0 release report · 2026-12-21 (including historical v0.1.2 results dated 2026-12-18) · macOS 27.3 on Apple silicon · Xcode 27.3 · XcodeGen 2.49.0 · Swift 5 language mode. Deployment target: macOS 14.0. This is a local engineering report, not an Apple certification.

以下为一台 Apple 芯片 Mac 的本地实测，部署目标为 macOS 14.0，不表示所有支持的环境均已验证，也不代表 Apple 认证。

## Historical results / 历史结果

Except for the v0.2.0 XCTest result, the rows below retain the historical validation record for v0.1.2/v0.1.1. They are not presented as new v0.2.0 real-iCloud or multi-device tests; v0.2.0-specific release evidence follows.

除下方 XCTest 行的 v0.2.0 结果外，其余行保留 v0.1.2/v0.1.1 的历史验证记录，不作为 v0.2.0 新完成的真实 iCloud 或多设备验证；v0.2.0 发布证据见后文。

| Area | What was checked / 验证内容 |
| --- | --- |
| XCTest | v0.2.0: **77 tests passed**, including all prior suites plus specified-folder, scoped rescan, persisted failure/preflight, cleanup, queue relay and safety cases. Historical tagged v0.1.2 validation: 70 tests passed: 5 backups, 3 decisions, 3 discovery, 2 persistence, 13 progress (including menu-bar aggregation), 12 rules (including nested preset coverage), 18 safety, and 14 watcher tests. The released v0.1.1 run passed 69 tests before preset coverage was added. v0.1.2 发布验证时 70 项测试通过，包括预设嵌套覆盖、自动发现、菜单栏汇总、临时目录真实 FSEvents 和模拟云端状态；v0.2.0 最终源码通过 77 项，见下方。 |
| iCloud property | A new private disposable folder with one marker and one small file was excluded and rejoined. Local identity, contents and parent state were checked and the fixture removed. 在私有 iCloud 临时目录验证本地标记、身份、内容及父目录，已清理。 |
| Automation | The standalone harness waited for the initial read-only scan, opted the synthetic project in, created a new cache and observed the real FSEvents-driven exclusion. It invoked the restore operation, reloaded an isolated library and checked the exception. 实测从事件到自动排除、恢复及重载后保留例外；没有自动点击 UI。 |
| Discovery | Real read-only probe on this Mac detected `iCloudDrive`, `documents`, and `desktop` in `0.135 s`; it inspected `115,732` directory entries in `11.868 s`, found `8` already-excluded known cache folders, with `0` truncated locations and `0` read failures. Synthetic tests cover active-location filtering, already-excluded detection, protected paths and entry-budget truncation. 本机只读探测检测 3 个活跃位置，约 12 秒检查 115,732 个目录项并发现 8 个已有排除缓存；另有合成测试覆盖过滤与上限。 |
| Rules UI | During v0.1.2 validation, the synthetic preview measured the Rules scroll document at `6168.0 pt` inside a `306.0 pt` viewport, showed **Recommended 11 / Enhanced 83 / Strongest 97**, programmatically scrolled to the bottom and captured the final `Build Artifacts` / `Testing` cards. Offscreen layout/scroll check, not a physical mouse-wheel test; UI also no longer disables the page during background scans. v0.1.2 验证时的合成预览测得规则页可滚内容 6168 pt、视口 306 pt，显示推荐 11 / 加强 83 / 最强 97，并成功滚到底部；这是离屏滚动验证，不等同于实体鼠标滚轮或按钮点击测试。 |
| Scale | [Synthetic scan of 100,000 files](Performance.md): full scan `1,606.989 ms`, one-project incremental `7.024 ms`, `cleanup_verified=true`. Same-machine v0.1.0 samples were `10,658.779 ms` / `52.462 ms`. 同一合成 10 万文件基准有明显提速，属于单次本机采样。 |
| Transfer observation | Live start/stop smoke test with system progress, plus synthetic duplicate, rate, stalled-state and menu-bar aggregation tests. 启停测试接收到系统进度；去重、速率、停滞与菜单栏汇总由测试覆盖。 |
| Finder | Extension and Services built. Local signature and extension discovery checked. A separate harness checked URL rejection and single/multiple pasteboard selections. 已验证本机扩展注册可见及请求解析边界，不等同于实际菜单点击。 |
| Local install | The 0.1.2 universal Release app was re-signed with the existing Apple Development identity, installed, and launched; version and deeply verified signatures matched on both arm64 and x86_64. The 0.1.1 release validation separately checked the first-run safety boundary and the combined menu-bar migration. 0.1.2 已用现有 Apple Development 身份重签、安装并启动，双架构版本与深度签名校验通过；0.1.1 发布验证另行检查了首次启动安全边界和菜单栏迁移。 |
| Public artifacts (historical v0.1.2) | Both executables in both DMG and ZIP carry arm64 and x86_64 slices. Strict signatures, ad hoc policy, entitlements, IDs, versions, embedded MIT license and SHA-256 are checked by the release scripts. GitHub reported all three uploaded assets with exact sizes and server-computed digests matching the local files; the public DMG download was re-hashed identically. A direct public ZIP re-download timed out on the CDN connection in this session. 两种格式均实际解包核验；GitHub 报告三个发布文件的大小和服务端 SHA-256 与本地一致，公开 DMG 重新下载后校验一致；本次网络会话直连重下 ZIP 时连接超时。 |

**Not verified / 未实测：** Intel hardware, older supported macOS versions, another iCloud device, recovery of historical cloud versions, unattended login after reboot, notification authorization, actual notification-click routing, actual Finder menu placement/clicks, physical mouse-wheel scrolling, automatically instrumented multi-cycle backoff under a controlled FSEvents workload, or first launch of a quarantined download on another Mac. Native glass material compiles and was reviewed through synthetic previews; its exact appearance over every real desktop wallpaper is system-dependent. The 77-test v0.2.0 run and scan samples above were local measurements; release packaging and assets are checked separately below. No new real-iCloud write campaign was performed. 未在 Intel、较旧系统和另一台设备验证；未验证重启登录、通知授权、通知点击实际跳转、访达菜单实际位置与点击、实体鼠标滚动、在受控 FSEvents 负载下自动插桩验证多个退避周期，或其他电脑下载后的首次启动。原生玻璃材质已编译并通过合成预览审查，实际桌面透明度由系统和壁纸决定。v0.2.0 的 77 项 XCTest 与上述扫描采样均为本地测量；发布包与资产另行校验，没有开展新的真实 iCloud 写入验证。

**Distribution / 分发：** the public build is ad hoc signed and not notarized. Local Gatekeeper assessment rejected it as expected; verifying signature integrity is not a Gatekeeper approval. See the [English](Guide.md) or [Chinese](Guide.zh-CN.md) guide for checking the digest and deciding whether to open it. 公开版没有 Developer ID 签名或公证，本机 Gatekeeper 评估拒绝；签名完整不等于系统信任。

## v0.2.0 release artifacts / 发布产物

Published on 2026-12-21 at `02:01:53Z` as **Latest**, non-draft and non-prerelease. Tag `v0.2.0` resolves directly to release commit `fc072f311deb154a9c24e194726e3de811cdbf29`. Documentation-only commits after the tag may make `main` newer; they do not change the release binaries.

2026-12-21 `02:01:53Z` 正式发布为 **Latest**，不是草稿或预发行版。标签 `v0.2.0` 直接指向发布提交 `fc072f311deb154a9c24e194726e3de811cdbf29`。标签之后可能还有仅文档提交，使 `main` 更新，但不会改变发布二进制。

| Check / 检查 | Verified result / 已验证结果 |
| --- | --- |
| CI / 持续集成 | [CI run 50710909307](https://github.com/PuerJJJ/CloudOmit/actions/runs/50710909307) completed successfully for `fc072f3`. / 该提交 CI 成功。 |
| Release workflow / 发布工作流 | [Release run 50710938967](https://github.com/PuerJJJ/CloudOmit/actions/runs/50710938967) completed successfully and uploaded three assets. / 发布工作流成功并上传三个资产。 |
| DMG | `CloudOmit-0.2.0-universal.dmg`, `4,535,867` bytes, SHA-256 `1ab6a1917a274fe99cc0fe607b1c4e51d59e8c0f2a70ccc0081954b7a8495521`. Downloaded from the release, `shasum -a 256 -c SHA256SUMS.txt` and `Scripts/verify-release.sh` passed. / 已重新下载并通过校验和与打包验证脚本。 |
| ZIP | `CloudOmit-0.2.0-universal.zip`, `3,369,003` bytes, SHA-256 `d39f49550dc13a59c60290577532d04dec3ab3ab6133f0f66d981693fd42e221`. Same download and verification passed. / 同样重新下载并验证通过。 |
| Checksums | `SHA256SUMS.txt`, `192` bytes, SHA-256 `ee538a1b8b3b1e14db68131230ca88196357a855f19ef83ab2046d45a3c283ae`. GitHub server-computed digests match the downloaded files. / GitHub 服务端摘要与实际下载文件一致。 |
| Local install / 本机安装 | v0.2.0 build `4` universal `arm64` + `x86_64` Release was signed with the existing local Apple Development identity, strictly verified, installed at `~/Applications/CloudOmit.app`, and launched; both main app and Finder extension report `0.2.0`. Its local signed hash differs from the public ad hoc-signed artifacts as expected. / 本机使用现有 Apple Development 身份签名并通过严格验证，主应用及访达扩展均为 0.2.0；其签名哈希与公开 ad hoc 资产不同是预期结果。 |
| State preservation / 状态保留 | Install preserved projects, rules, specified folders, exclusions and exceptions. In the live check, all 236 failure targets still existed and contained placeholder items, so the new missing-target pruning retained all 236; 235 were undownloaded-placeholder exclusions and 1 was a protected-content preflight failure. This is a snapshot of the local library, not a release fixture. / 安装保留项目、规则、指定目录、排除和例外。现场核对时 236 个失败目标均仍存在且含占位项，所以新清理逻辑全部保留；235 条为未下载占位项，1 条为受保护内容预检。这是本机当次状态，不是发布测试数据。 |

The release binaries were not modified after verification. No real iCloud exclusion/restore operation was performed during v0.2.0 release verification; the iCloud property and automation rows above remain historical evidence.

发布二进制在验证后未再修改。v0.2.0 发布验证期间没有执行真实 iCloud 排除/恢复写入；上表的 iCloud 属性和自动化检查仍属于历史证据。

## Reproduce offline checks / 复现离线检查

Run from the repository on a Mac with Xcode 26+ selected and XcodeGen installed. No signing credentials, personal projects or iCloud account are required to build or run the ordinary unit tests. The generated Xcode project is not tracked.

```sh
mkdir -p build
xcodegen generate
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES test
xcodebuild -project CloudOmit.xcodeproj -scheme CloudOmit -configuration Release \
  -derivedDataPath build/DerivedData -destination 'generic/platform=macOS' \
  ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
bash Scripts/package.sh
bash Scripts/verify-release.sh
(cd build/release && shasum -a 256 -c SHA256SUMS.txt)
```

The release scripts use macOS tools and create artifacts under `build/release/`. They do not publish. The GitHub release workflow is manual and creates only a draft for an existing version tag. To repeat the optional local scan benchmark run `bash Scripts/benchmark.sh`. Regenerating the already included icon via `python3 Scripts/make-icon.py` additionally requires NumPy, Pillow and macOS iconutil.

打包脚本仅在本机生成文件，不会发布。GitHub 发布工作流需手动触发，只对已有标签创建草稿。普通构建无需重绘图标，重绘另需 NumPy、Pillow 和 macOS iconutil。

The synthetic README screenshots are generated from a Debug-only `--render-preview` path using fixed `/Examples/...` projects and simulated transfer readings. The preview does not read the real library, real iCloud locations, or real project files. Every screenshot uses the same solid white backdrop behind the translucent window so the material is consistent across pages.

README 中的合成截图由仅 Debug 编译的 `--render-preview` 生成，使用 `/Examples/...` 合成项目与模拟传输数据，不读取真实库、真实 iCloud 位置或真实项目文件；每张截图都使用同一个纯白预览背景，以保持半透明材质的一致性。

## v0.2.0 release checks / v0.2.0 发布检查

The historical measured results above remain the 0.1.2 report. Version 0.2.0 adds manual preview specified folders, bulk review, persisted per-folder failures, scoped rescans, low-allocation scanner metadata traversal with per-entry name classification flags, `Workspace` excluded-path event filtering, adaptive event-only rescans, separation of background scanning from foreground busy with one queued pending review that re-resolves desired state, `FolderList` single-pass snapshot/homogeneous selection, and Discovery/Rules/Preferences rendering refinements, plus the optimizations described in [Performance](Performance.md). On 2026-12-21 the final v0.2.0 source passed 77 XCTest methods (`failedTests=0`, `skippedTests=0`) in a debug macOS test run, including a new test that prunes definitely missing failure targets while retaining an existing target. The non-missing `lstat` error branch is implemented defensively but lacks a dedicated fault-injection test. The earlier single synthetic samples and the later paired repeated warm comparison are recorded in [Performance](Performance.md). The installed release-candidate build from `5fb9d2a` was exercised through UI automation on existing read-only rows; the tagged `fc072f3` adds the version bump and missing-target prune without changing those view paths. The final tagged v0.2.0 universal Release build was then signed, strictly verified, installed locally, and checked for version and preserved configuration. Selecting all visible caches selected 236 cache rows; selecting the specified group replaced that selection with the one specified row. Background read-only scanning left folder selection and the primary action enabled; clicking the primary action while scanning displayed the queued note and opened the normal confirmation after the scan. Both confirmation dialogs were canceled, and the decoded `Library.json` remained equal to its pre-install backup. A separate 44-second sample of the final installed app with the Local folders window open used about `0.36 s` CPU time across the interval (`0.82%` of one core on average), with short scan bursts and idle periods; this is one observation, not a universal usage guarantee. No new real iCloud write campaign or multi-device validation is claimed. Use the following synthetic checks to reproduce or verify user-facing changes without real project or account data; the backoff-cycle check below remains manual, and anything not exercised must be labeled as such.

以上实测结果属于历史 0.1.2 报告。v0.2.0 新增仅手动处理的指定目录预览、批量复核、持久逐目录失败记录、范围重扫、扫描器低开销目录元数据遍历与逐条目名称分类标志、`Workspace` 已排除路径事件过滤、事件型增量扫描自适应退避、后台扫描与前台忙碌分离、最多排队一个并按当前状态重新解析的复核请求、`FolderList` 单次快照与同类型选择限制，以及发现/规则/设置页渲染改进，并包含[性能记录](Performance.md)中的优化。2026-12-21 的最终 v0.2.0 源码通过 77 项 XCTest（`failedTests=0`、`skippedTests=0`），其中包括新增测试：清理确定已不存在的失败目标并保留仍存在的目标；非缺失的 `lstat` 错误分支有防护代码，但尚无专门故障注入测试；优化采样见[性能记录](Performance.md)。已安装的 `5fb9d2a` 候选构建在已有只读列表上通过 UI 自动化验证；标签 `fc072f3` 只再加入版本号调整与缺失失败清理，没有改变这些视图路径。随后最终打标签的 v0.2.0 通用 Release 构建完成签名、严格校验、安装以及版本与配置保留检查：选择全部缓存得到 236 条缓存；改点指定目录组后，选择替换为 1 条指定目录。后台只读扫描期间选择与主操作仍可用；点击主操作时显示已排队提示，扫描结束后打开正常确认。两次确认均已取消，解码后的 `Library.json` 与安装前备份相等。另一次对最终已安装应用打开排除管理窗口的 44 秒采样中，进程使用约 `0.36 s` CPU 时间，平均约占单核 `0.82%`，其间有短时扫描与空闲；这只是单次观察，不代表通用占用保证。这不代表新的真实 iCloud 写入验证或多设备验证。以下合成检查用于复现或冒烟验证用户可见改动，不得使用真实项目或账号数据；后台自适应退避周期仍属手动验证，未实际执行的项目必须如实注明。

1. **Specified folders (preview is read-only).** In a synthetic registered project, add a subfolder from Rules or choose **Local folders > Exclude folder…**. Verify Rules lists it under **Specified folders** and Local folders shows it as **Specific folder** with review status; no iCloud state changes until confirmation. Confirm the whole-folder warning, then verify removing the rule leaves an existing exclusion in place. For a disposable fixture containing `.env`/`.git` or a missing specified path, verify **Failed > Preflight failed** appears and **Check again** clears it only after the tree passes; an unreadable/missing specified folder also prevents baseline readiness. 指定目录：添加后只在规则页与排除管理中预览，确认前不更改同步状态；整目录确认需单独进行；受保护内容或缺失路径显示为预检失败，移除规则不恢复已有排除。
2. **Bulk review.** In Debug with synthetic rows or the Debug-only preview, verify the list uses one consistent snapshot for status counts, visible rows, failure reasons, and patterns, and that selection prunes to visible rows. Select several review rows and confirm once; the dialog lists the selected outermost paths (first six plus a remaining count) and each folder runs separately. In a mixed cache/specified result list, **Select caches** and **Select specified** must select only that group; adding a row of the other kind must not produce a mixed selection, and a manual mixed selection or mixed excluded state must disable confirmation. After one selected folder fails, it appears under **Failed** while other selected folders still finish; retries clear only the matching folder. 批量复核：列表以单次一致快照显示计数、可见行、失败原因和规则筛选，选择限制为可见目录；一次确认只覆盖同方向同类型的最外层已选目录，缓存与指定目录不能混合确认，个别失败单独记录且不回滚其他成功目录。
3. **Failure state and bounded Activity.** Force an exclusion/restore failure and a preflight failure with disposable synthetic fixtures. Verify the Failed tab shows labels, reasons, dates, and the matching **Retry…** or **Check again** action; relaunch and verify the records remain. **Clear all history** removes Activity entries but keeps unresolved failures and backups. Unit coverage for failure persistence, log-rotation survival, non-reviving legacy migration, and pruning definitely missing targets while retaining existing paths is in `Tests/LibraryTests.swift`. The new prune test calls `Library.pruneMissingFailures(for:)` directly with synthetic missing and existing paths. It does not cover unreadable-path errors or drive `Workspace.scan`; the one-line scan hook is compiled, but no dedicated automated test or destructive local fixture verified removal through the UI workflow. 失败状态与活动：失败记录跨重启保存；清空活动保留失败记录和备份；旧日志迁移不复活已解决错误；新增单元测试用合成的缺失路径与存在路径直接调用 `Library.pruneMissingFailures(for:)`。该测试未覆盖不可读路径错误，也未驱动 `Workspace.scan`；扫描中的单行接入点已编译，但尚未用专门自动化测试或破坏性本机夹具经界面流程验证删除。
4. **Automated eligibility and scoped scans.** With a disposable synthetic project in Debug, wait for a read-only baseline, opt in, and create a default-safe cache; only that strictly new eligible directory may be handled automatically after FSEvents. A specified folder, custom-pattern match, protected tree, uploaded/unknown-upload state, paused app, or rule edit clearing the baseline must stay in review. An excluded specified parent must cover nested cache rows in both full and scoped scans. 自动资格与范围扫描：只有基线完成后严格新建、符合默认安全规则的缓存可自动处理；指定目录、自定义模式、受保护内容、已上传/未知上传、暂停或规则改动都不自动处理；已排除指定父目录覆盖嵌套缓存。
5. **Queued action and desired-state re-resolution.** On a disposable synthetic project in Debug, start a long read-only background scan and while it runs request a folder exclusion or a bulk selection confirmation. Verify folder controls stay usable during background scanning, the footer shows the queued state, at most one pending review is accepted, and a second request reports that another review is already waiting. When the scan finishes, verify the confirmation opens using only rows that still need the requested direction; if the rows already changed or no longer match, verify a visible message appears and no mutation is made. Queue a second request after the first finishes to confirm the slot is reusable. 排队操作与目标状态重解析：后台只读扫描期间目录操作仍可用，但最多排队一个复核请求；扫描结束后按当前行状态重新筛选，已改变或已满足状态的目录不会继续确认或写入，第二次请求不会被静默覆盖。
6. **Adaptive event-only rescans and excluded event filtering.** On a disposable synthetic project in Debug with watching enabled, repeatedly change existing active rows without creating directories and verify event-driven incremental scans back off with bounded spacing instead of running continuously. Then create a strictly new directory and verify backoff is bypassed for creation handling; edit a rule or specified folder and verify the baseline clears and a project rescan is scheduled; trigger an uncertain batch and verify a full rescan is scheduled under the existing timing rules (pending full scans wait roughly 45 s after the previous full sweep). Touch files strictly inside an already excluded row (without an uncertain batch) and verify those nested events are filtered and do not schedule a scan, while an event on the row itself still schedules work. 自适应事件型重扫与已排除子树过滤：仅活跃行变化时事件型增量扫描按有界间隔退避；新建目录会绕过退避并进入新建处理，规则/指定目录改动会清除基线并触发项目重扫，不确定批次触发全量重扫；已排除行内部纯子项事件（非不确定批次）被过滤，行本身事件仍会调度。This is a wall-clock/FSEvents observation using synthetic fixtures only; do not claim deterministic timing coverage or real iCloud behavior unless actually observed. 这是仅使用合成数据的手动墙钟/FSEvents 观察；除非实际运行，否则不要声称已验证确定性时序或真实 iCloud 行为。
7. **Synthetic preview.** Run the Debug-only `--render-preview` path to inspect the new UI strings and layouts; it uses fixed `/Examples/...` data and must not read real projects, library state, or iCloud locations. Verify Discovery's compact exclusion summary, Rules' single search snapshot/lazy list, and the split Preferences sections render consistently in both appearances and languages. This is an offscreen preview, not a physical click, real-menu, or real-iCloud check. 合成预览：仅检查静态布局与文案（包括发现页紧凑摘要、规则页单次快照/懒加载列表和拆分后的设置分区），不等同于实体点击、真实菜单或真实 iCloud 验证。

## Optional real iCloud checks / 可选真实云盘验证

**Not part of CI or normal tests.** Only run these in a dedicated test account with a private, iCloud-enabled Documents folder after reviewing the source. They deliberately create and remove a unique, disposable iCloud project. Creation and deletion can propagate to other devices. Do not substitute an existing folder. Backups and notifications are not exercised here. A slow or already-uploaded fixture may be refused rather than automatically excluded.

**不属于日常测试。** 仅建议在专门的测试账号中、确认“文稿”为非共享 iCloud 文件夹后运行。脚本会真实创建和清理一次性项目，操作可能传播到其他设备；不得替换为已有目录。若测试文件已传到云端，自动排除可能按设计拒绝。

After the native Debug build above / 在上述原生 Debug 构建后：

```sh
swiftc -swift-version 5 Sources/Core/{Rules,Scanner,Safety,BackupStore}.swift \
  Benchmarks/CloudRoundTrip.swift -o build/CloudRoundTrip
./build/CloudRoundTrip --use-disposable-icloud-folder
products=build/DerivedData/Build/Products/Debug
swiftc -swift-version 5 -I "$products" -L "$products" -lCloudOmitCore \
  Sources/App/Workspace.swift Benchmarks/Automation.swift -o build/Automation
./build/Automation --use-disposable-icloud-folder -notifications NO
```

A successful run checks the local filesystem only. Cross-device delivery must be checked independently. 这些结果只确认本机行为，跨设备到达需另行验证。
