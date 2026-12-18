# Validation · 验证记录

CloudOmit 0.1.0 · 2026-12-18 · macOS 27.3 on Apple silicon · Xcode 27.3 · XcodeGen 2.49.0 · Swift 5 language mode. Deployment target: macOS 14.0. This is a local engineering report, not an Apple certification.

以下为一台 Apple 芯片 Mac 的本地实测，部署目标为 macOS 14.0，不表示所有支持的环境均已验证，也不代表 Apple 认证。

## Results / 结果

| Area | What was checked / 验证内容 |
| --- | --- |
| XCTest | 64 tests passed: 5 backups, 3 decisions, 2 persistence, 11 progress, 11 rules, 18 safety, 14 watcher tests. 64 项测试通过，包括临时目录的真实 FSEvents 和模拟云端状态。 |
| iCloud property | A new private disposable folder with one marker and one small file was excluded and rejoined. Local identity, contents and parent state were checked and the fixture removed. 在私有 iCloud 临时目录验证本地标记、身份、内容及父目录，已清理。 |
| Automation | The standalone harness waited for the initial read-only scan, opted the synthetic project in, created a new cache and observed the real FSEvents-driven exclusion. It invoked the restore operation, reloaded an isolated library and checked the exception. 实测从事件到自动排除、恢复及重载后保留例外；没有自动点击 UI。 |
| Transfer observation | Live start/stop smoke test with system progress, plus synthetic duplicate, rate and stalled-state tests. 启停测试接收到系统进度；去重、速率和停滞判定由合成测试覆盖。 |
| Finder | Extension and Services built. Local signature and extension discovery checked. A separate harness checked URL rejection and single/multiple pasteboard selections. 已验证本机扩展注册可见及请求解析边界，不等同于实际菜单点击。 |
| Scale | [Synthetic scan of 100,000 files](Performance.md), not an iCloud-throughput benchmark. 十万文件测试只代表本机扫描。 |
| Local install | Separate development-signed copy installed and launched in the user’s Applications directory. Started without registered projects. 本机开发签名副本已安装并启动，未登记真实项目。 |
| Public artifacts | Both executables in both containers carry arm64 and x86_64 slices. Checked strict signatures, ad hoc policy, entitlements, IDs, versions, embedded MIT license and SHA-256. Mounted DMG read-only and extracted ZIP. 两种格式实际解包核验，公开包不含个人开发签名。 |

**Not verified / 未实测：** Intel hardware, older supported macOS versions, another iCloud device, recovery of historical cloud versions, unattended login after reboot, notification authorization, actual Finder menu placement/clicks or first launch of a quarantined download on another Mac. 未在 Intel、较旧系统和另一台设备验证；未验证重启登录、通知授权、访达菜单实际位置与点击或其他电脑下载后的首次启动。无历史云版本恢复能力。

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
