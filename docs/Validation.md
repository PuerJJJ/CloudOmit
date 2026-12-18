# Validation · 验证记录

CloudOmit 0.1.2 · 2026-12-18 · macOS 27.3 on Apple silicon · Xcode 27.3 · XcodeGen 2.49.0 · Swift 5 language mode. Deployment target: macOS 14.0. This is a local engineering report, not an Apple certification.

以下为一台 Apple 芯片 Mac 的本地实测，部署目标为 macOS 14.0，不表示所有支持的环境均已验证，也不代表 Apple 认证。

## Results / 结果

| Area | What was checked / 验证内容 |
| --- | --- |
| XCTest | Current source checkout: 70 tests passed: 5 backups, 3 decisions, 3 discovery, 2 persistence, 13 progress (including menu-bar aggregation), 12 rules (including nested preset coverage), 18 safety, and 14 watcher tests. The released v0.1.1 run passed 69 tests before preset coverage was added. 当前源码 70 项测试通过，包括预设嵌套覆盖、自动发现、菜单栏汇总、临时目录真实 FSEvents 和模拟云端状态；v0.1.1 发布时通过的是加入预设覆盖前的 69 项。 |
| iCloud property | A new private disposable folder with one marker and one small file was excluded and rejoined. Local identity, contents and parent state were checked and the fixture removed. 在私有 iCloud 临时目录验证本地标记、身份、内容及父目录，已清理。 |
| Automation | The standalone harness waited for the initial read-only scan, opted the synthetic project in, created a new cache and observed the real FSEvents-driven exclusion. It invoked the restore operation, reloaded an isolated library and checked the exception. 实测从事件到自动排除、恢复及重载后保留例外；没有自动点击 UI。 |
| Discovery | Real read-only probe on this Mac detected `iCloudDrive`, `documents`, and `desktop` in `0.135 s`; it inspected `115,732` directory entries in `11.868 s`, found `8` already-excluded known cache folders, with `0` truncated locations and `0` read failures. Synthetic tests cover active-location filtering, already-excluded detection, protected paths and entry-budget truncation. 本机只读探测检测 3 个活跃位置，约 12 秒检查 115,732 个目录项并发现 8 个已有排除缓存；另有合成测试覆盖过滤与上限。 |
| Rules UI | Current synthetic preview measured the Rules scroll document at `6168.0 pt` inside a `306.0 pt` viewport, showed **Recommended 11 / Enhanced 83 / Strongest 97**, programmatically scrolled to the bottom and captured the final `Build Artifacts` / `Testing` cards. Offscreen layout/scroll check, not a physical mouse-wheel test; UI also no longer disables the page during background scans. 当前合成预览测得规则页可滚内容 6168 pt、视口 306 pt，显示推荐 11 / 加强 83 / 最强 97，并成功滚到底部；这是离屏滚动验证，不等同于实体鼠标滚轮或按钮点击测试。 |
| Scale | [Synthetic scan of 100,000 files](Performance.md): full scan `1,606.989 ms`, one-project incremental `7.024 ms`, `cleanup_verified=true`. Same-machine v0.1.0 samples were `10,658.779 ms` / `52.462 ms`. 同一合成 10 万文件基准有明显提速，属于单次本机采样。 |
| Transfer observation | Live start/stop smoke test with system progress, plus synthetic duplicate, rate, stalled-state and menu-bar aggregation tests. 启停测试接收到系统进度；去重、速率、停滞与菜单栏汇总由测试覆盖。 |
| Finder | Extension and Services built. Local signature and extension discovery checked. A separate harness checked URL rejection and single/multiple pasteboard selections. 已验证本机扩展注册可见及请求解析边界，不等同于实际菜单点击。 |
| Local install | The 0.1.2 universal Release app was re-signed with the existing Apple Development identity, installed, and launched; version and deeply verified signatures matched on both arm64 and x86_64. The 0.1.1 release validation separately checked the first-run safety boundary and the combined menu-bar migration. 0.1.2 已用现有 Apple Development 身份重签、安装并启动，双架构版本与深度签名校验通过；0.1.1 发布验证另行检查了首次启动安全边界和菜单栏迁移。 |
| Public artifacts | Both executables in both DMG and ZIP carry arm64 and x86_64 slices. Strict signatures, ad hoc policy, entitlements, IDs, versions, embedded MIT license and SHA-256 are checked by the release scripts. GitHub reported all three uploaded assets with exact sizes and server-computed digests matching the local files; the public DMG download was re-hashed identically. A direct public ZIP re-download timed out on the CDN connection in this session. 两种格式均实际解包核验；GitHub 报告三个发布文件的大小和服务端 SHA-256 与本地一致，公开 DMG 重新下载后校验一致；本次网络会话直连重下 ZIP 时连接超时。 |

**Not verified / 未实测：** Intel hardware, older supported macOS versions, another iCloud device, recovery of historical cloud versions, unattended login after reboot, notification authorization, actual notification-click routing, actual Finder menu placement/clicks, physical mouse-wheel scrolling, or first launch of a quarantined download on another Mac. Native glass material compiles and was reviewed through synthetic previews; its exact appearance over every real desktop wallpaper is system-dependent. 未在 Intel、较旧系统和另一台设备验证；未验证重启登录、通知授权、通知点击实际跳转、访达菜单实际位置与点击、实体鼠标滚动或其他电脑下载后的首次启动。原生玻璃材质已编译并通过合成预览审查，实际桌面透明度由系统和壁纸决定。

**Distribution / 分发：** the public build is ad hoc signed and not notarized. Local Gatekeeper assessment rejected it as expected; verifying signature integrity is not a Gatekeeper approval. See the [English](Guide.md) or [Chinese](Guide.zh-CN.md) guide for checking the digest and deciding whether to open it. 公开版没有 Developer ID 签名或公证，本机 Gatekeeper 评估拒绝；签名完整不等于系统信任。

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
