<img src="docs/images/icon.png" width="80" height="80" alt="CloudOmit">

# CloudOmit

[English](README.md) · 简体中文

**项目留在 iCloud 云盘，可重建的缓存只留在 Mac。** CloudOmit 是一个原生 macOS 菜单栏工具：查看系统报告的上传、下载活动，自动识别 iCloud 同步位置，先只读预览缓存，再由你逐项确认是否排除，不用搬走项目或修改开发路径。

[**下载 v0.1.2**](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2) · [DMG](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.dmg) · [ZIP](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/CloudOmit-0.1.2-universal.zip) · [SHA-256](https://github.com/PuerJJJ/CloudOmit/releases/download/v0.1.2/SHA256SUMS.txt) · [使用指南](docs/Guide.zh-CN.md) · [MIT 许可](LICENSE)

macOS 14 及以上 · Apple 芯片与 Intel 通用版 · SwiftUI + AppKit · 简体中文 / English

> **不建议不了解的人随意使用。** CloudOmit 会改变 iCloud 的同步排除状态。**排除后，iCloud 可能移除云端副本和其他设备上的副本；“恢复同步”只重新处理当前本机文件，不是撤销，也找不回历史版本。** 如果你不能判断一个目录是否可以重新生成，请不要使用本工具，或先请熟悉的人帮你确认。重要项目请保留独立备份。自动排除和本地备份默认均关闭；首次启动必须在安全提示中勾选确认后才会开始运行。

**只想检查或修改某个目录的同步排除标记？** 不必下载 CloudOmit：在 macOS 11.3 及以上用 `xcrun swift` 直接调用 [Apple 公开的 Foundation API](#foundation-tutorial)。下面的脚本只允许用于一次性空测试目录，不能替代应用里的规则、备份和复核保护。

<a id="foundation-tutorial"></a>
## 不安装 CloudOmit，检查、排除或恢复 iCloud 同步

这件事上 CloudOmit 不是必装的。本教程完全自包含，只使用 Apple 公开的 Foundation 资源值 API 和 Xcode Command Line Tools 自带的 Swift 解释器；无需下载 CloudOmit、第三方包、私有框架或 iCloud 密码。它适用于 macOS 11.3 及以上（该键文档标注的读写可用版本）。

**API 说明。** `URLResourceKey.ubiquitousItemIsExcludedFromSyncKey` 是 `NSURLUbiquitousItemIsExcludedFromSyncKey` 在 Swift 中导入后的名称；Apple 文档标注该键在 macOS 11.3+ 和 iOS 14.5+ 可读写。读取时使用 `URLResourceValues.ubiquitousItemIsExcludedFromSync`，类型为 `Bool?`；写入时在 `URLResourceValues` 值上设置该属性，再调用 `URL.setResourceValues(_:)`。`nil` 表示未知：本教程绝不把 `nil` 当成 `false`。不要把它和备份键混淆：`URLResourceKey.isExcludedFromBackupKey` / `URLResourceValues.isExcludedFromBackup` 只控制备份是否包含该项目，不控制 iCloud Drive 是否同步；改备份键不会阻止 iCloud 同步，同步排除键也不管理备份。

> **只使用一次性测试目录。** 请在活跃同步的 iCloud 云盘（或 iCloud 同步的“文稿”“桌面”）的某个父目录里新建一个全新文件夹，名称以 `CloudOmit-Sync-Test` 开头，并保持完全为空。不要把脚本指向真实项目、含文件的目录或任何丢失后无法承受的内容。排除可能移除云端副本和其他设备上的副本；恢复只重新处理当前本机内容，不是撤销，也找不回旧版本。重要工作请保留独立备份。

**创建空测试目录。** 在访达中，在 iCloud 云盘下（或其某个文件夹下）新建 `CloudOmit-Sync-Test-1`。或者，在默认 iCloud 云盘目录已存在时运行：

```sh
mkdir "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1"
```

不要复用曾经存放过重要内容的目录，也不要用可能在目录里生成隐藏文件的应用打开它。脚本要求目录中没有任何条目；一旦出现 `.DS_Store` 或其他文件，脚本会拒绝处理。请删除该测试目录并重新建一个。

**把下面的脚本保存为 `/tmp/icloud-sync.swift`：**

```swift
import Foundation

// Test only with a new, empty, disposable folder whose name starts with
// "CloudOmit-Sync-Test" inside an actively synced, non-excluded iCloud parent.
// Usage: xcrun swift icloud-sync.swift <absolute-path> [status|exclude|restore]
// "status" is the default and is read-only.

enum Action: String {
    case status
    case exclude
    case restore
}

struct State {
    let ubiquitous: Bool
    let excluded: Bool?
}

enum ScriptError: Error, CustomStringConvertible {
    case message(String)

    var description: String {
        switch self {
        case .message(let text):
            return text
        }
    }
}

func readState(_ url: URL) throws -> State {
    let keys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isAliasFileKey,
        .isPackageKey,
        .isUbiquitousItemKey,
        .ubiquitousItemIsExcludedFromSyncKey
    ]
    let fresh = URL(fileURLWithPath: url.path, isDirectory: true)
    let values = try fresh.resourceValues(forKeys: keys)
    guard let isDirectory = values.isDirectory,
          let isSymbolicLink = values.isSymbolicLink,
          let isAliasFile = values.isAliasFile,
          let isPackage = values.isPackage,
          let isUbiquitous = values.isUbiquitousItem else {
        throw ScriptError.message("required resource values were nil (unknown) for \(url.path)")
    }
    guard isDirectory, !isSymbolicLink, !isAliasFile, !isPackage else {
        throw ScriptError.message("not a plain directory (directory=\(isDirectory), symlink=\(isSymbolicLink), alias=\(isAliasFile), package=\(isPackage)): \(url.path)")
    }
    let excluded = values.ubiquitousItemIsExcludedFromSync
    return State(ubiquitous: isUbiquitous, excluded: excluded)
}

func describe(_ state: State) -> String {
    let excluded = state.excluded.map { $0 ? "true" : "false" } ?? "unknown (nil; not treated as false)"
    return "isUbiquitousItem=\(state.ubiquitous), ubiquitousItemIsExcludedFromSync=\(excluded)"
}

func validateTarget(_ rawPath: String) throws -> (url: URL, state: State) {
    guard rawPath.hasPrefix("/"), !rawPath.utf8.contains(0) else {
        throw ScriptError.message("path must be absolute and contain no NUL bytes")
    }
    let target = URL(fileURLWithPath: rawPath, isDirectory: true).standardizedFileURL
    let resolved = target.resolvingSymlinksInPath()
    guard resolved.path == target.path else {
        throw ScriptError.message("path contains a symbolic link or does not resolve to itself: \(rawPath)")
    }
    let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).resolvingSymlinksInPath().standardizedFileURL.path
    guard target.path != "/", resolved.path != home else {
        throw ScriptError.message("refusing to use root or home directory: \(target.path)")
    }
    guard target.lastPathComponent.hasPrefix("CloudOmit-Sync-Test") else {
        throw ScriptError.message("refusing target: folder name must start with CloudOmit-Sync-Test")
    }
    let parent = target.deletingLastPathComponent()
    let parentState = try readState(parent)
    guard parentState.ubiquitous, parentState.excluded == false else {
        throw ScriptError.message("parent is not an active, non-excluded iCloud item: \(parent.path) [\(describe(parentState))]")
    }
    let initialState = try readState(target)
    let children = try FileManager.default.contentsOfDirectory(
        at: target,
        includingPropertiesForKeys: nil,
        options: []
    )
    guard children.isEmpty else {
        throw ScriptError.message("refusing non-empty target (\(children.count) item(s), including hidden items): \(target.path)")
    }
    return (target, initialState)
}

func setExcluded(_ excluded: Bool, at url: URL) throws {
    var mutable = URL(fileURLWithPath: url.path, isDirectory: true)
    var values = URLResourceValues()
    values.ubiquitousItemIsExcludedFromSync = excluded
    try mutable.setResourceValues(values)
}

func verify(_ url: URL, action: Action, attempts: Int = 20, interval: TimeInterval = 0.25) throws -> State {
    let expected: String
    switch action {
    case .exclude:
        expected = "isUbiquitousItem=false and ubiquitousItemIsExcludedFromSync=true"
    case .restore:
        expected = "isUbiquitousItem=true and ubiquitousItemIsExcludedFromSync=false"
    case .status:
        expected = "read-only status"
    }
    var lastObservation = "no observation"
    for attempt in 1...attempts {
        do {
            let state = try readState(url)
            lastObservation = "[\(describe(state))]"
            switch action {
            case .exclude:
                if state.ubiquitous == false, state.excluded == true { return state }
            case .restore:
                if state.ubiquitous == true, state.excluded == false { return state }
            case .status:
                return state
            }
        } catch {
            lastObservation = "read error: \(error.localizedDescription)"
        }
        if attempt == attempts {
            throw ScriptError.message("verification failed after \(attempts) fresh reads: last observation \(lastObservation); expected \(expected). The local state may still be settling; this is not confirmation of iCloud or other-device state.")
        }
        Thread.sleep(forTimeInterval: interval)
    }
    throw ScriptError.message("verification failed: no final state observed")
}

func run() throws {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard arguments.count == 1 || arguments.count == 2 else {
        throw ScriptError.message("usage: xcrun swift icloud-sync.swift <absolute-path> [status|exclude|restore] (status is the default and is read-only)")
    }
    let actionName = arguments.count == 2 ? arguments[1] : "status"
    guard let action = Action(rawValue: actionName) else {
        throw ScriptError.message("unknown action '\(actionName)'; use status (default), exclude, or restore")
    }
    let (target, initial) = try validateTarget(arguments[0])
    print("Target: \(target.path)")
    print("Before: [\(describe(initial))]")
    switch action {
    case .status:
        guard let excluded = initial.excluded else {
            throw ScriptError.message("excluded state is unknown (nil); nil is not treated as false. Read-only: no changes made.")
        }
        print("Read-only status: excludedFromSync=\(excluded), isUbiquitousItem=\(initial.ubiquitous). No changes made.")
    case .exclude:
        guard let excluded = initial.excluded else {
            throw ScriptError.message("current excluded state is unknown (nil); refusing to write. No changes made.")
        }
        if excluded {
            print("Already marked excluded; no write made.")
            return
        }
        guard initial.ubiquitous else {
            throw ScriptError.message("target is not an active ubiquitous item (isUbiquitousItem=false, excluded=false); refusing to write.")
        }
        try setExcluded(true, at: target)
        let verified = try verify(target, action: .exclude)
        print("After (fresh read, verified): [\(describe(verified))]")
        print("Excluded locally. iCloud and other devices update asynchronously; cloud or other-device copies may be removed.")
    case .restore:
        guard let excluded = initial.excluded else {
            throw ScriptError.message("current excluded state is unknown (nil); refusing to write. No changes made.")
        }
        if !excluded {
            guard initial.ubiquitous else {
                throw ScriptError.message("target is neither excluded nor reported as ubiquitous (state unclear); refusing to write.")
            }
            print("Already not excluded; no write made.")
            return
        }
        try setExcluded(false, at: target)
        let verified = try verify(target, action: .restore)
        print("After (fresh read, verified): [\(describe(verified))]")
        print("Restore requested for current local contents only; older versions are not restored. iCloud and other devices update asynchronously.")
    }
}

do {
    try run()
} catch let error as ScriptError {
    FileHandle.standardError.write(Data(("Error: " + error.description + "\n").utf8))
    exit(1)
} catch {
    FileHandle.standardError.write(Data(("Error: " + error.localizedDescription + "\n").utf8))
    exit(1)
}
```

**运行。** 前两条命令只读；省略动作时默认为 `status`。只有 `status` 报告 `excludedFromSync=false, isUbiquitousItem=true` 时，才继续执行 `exclude`。

```sh
# Read-only status (the default)
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1"
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1" status

# Explicit changes; check the printed path first
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1" exclude
xcrun swift /tmp/icloud-sync.swift "$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudOmit-Sync-Test-1" restore
```

**脚本会拒绝什么、验证什么。**

- **默认只读：** 不传动作或传 `status` 只读取；只有显式 `exclude` 或 `restore` 才写入。未知动作和多余参数会被拒绝。
- **错误目标防护：** 路径必须是绝对路径；解析符号链接后必须仍等于自身（路径中不能有符号链接）；不能是 `/` 或用户主目录；最后一级目录名必须以 `CloudOmit-Sync-Test` 开头；目标必须是普通目录，不能是符号链接、访达替身（别名）或应用包。
- **活跃父目录与空目录防护：** 直接父目录必须报告 `isUbiquitousItem=true` 且 `ubiquitousItemIsExcludedFromSync=false`。目标目录必须没有任何条目，隐藏文件也算。
- **严格校验布尔值：** 所有必需的资源值都必须存在。`ubiquitousItemIsExcludedFromSync == nil` 会报告为未知，写入时直接拒绝，绝不转换成 `false`。
- **前置条件与重新读取：** `exclude` 要求当前 `isUbiquitousItem=true` 且 `excluded=false`，然后写入 `true`；`restore` 要求当前 `excluded=true`，然后写入 `false`。写入后脚本用全新的 `URL` 实例重新读取验证：只有新读取报告 `isUbiquitousItem=false` 且 `excluded=true` 时，排除才算本机已验证；只有新读取报告 `isUbiquitousItem=true` 且 `excluded=false` 时，恢复才算本机已验证。最多读取 20 次，间隔 0.25 秒（约 5 秒）。若组合不同、读取出错或值为 `nil`，脚本以非零状态退出并打印最后一次观察值，不会声称成功。

**局限：本机标记与 iCloud、其他设备。** `URL.setResourceValues(_:)` 不抛错，甚至重新读取验证成功，也只确认本机资源值或本机状态。iCloud 的上传、下载、移除云端副本以及向其他设备传播都是异步的，不在这个 API 的覆盖范围内；它们可能稍后才发生，也可能受账号、网络或服务状态影响而延迟。本机标记验证成功，不代表 iCloud 或其他设备已经同步一致、云端副本已经删除或同步已经完成。这个脚本不能强制上传、修复 iCloud、读取私有数据库，也不能判断其他设备是否有独有修改。CloudOmit 额外提供的已登记项目规则、身份/祖先/云端状态/目录树校验、可选备份、预检和写后复核，这个简短脚本都没有尝试实现。

**Apple 官方文档：** [`URLResourceValues.ubiquitousItemIsExcludedFromSync`](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [`URLResourceKey.ubiquitousItemIsExcludedFromSyncKey`](https://developer.apple.com/documentation/foundation/urlresourcekey/ubiquitousitemisexcludedfromsynckey) · [`NSURLUbiquitousItemIsExcludedFromSyncKey`](https://developer.apple.com/documentation/foundation/nsurlubiquitousitemisexcludedfromsynckey) · [`URL.setResourceValues(_:)`](https://developer.apple.com/documentation/foundation/url/setresourcevalues(_:)) · [`isExcludedFromBackup`](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup)。

![CloudOmit 概览：合成演示数据与透明玻璃界面](docs/images/overview-zh-CN.png)

*截图来自实际构建的应用界面；项目名、文件路径和传输数据均为演示数据，背景统一使用纯白色，用于展示半透明材质，不代表你的桌面。*

## 它解决什么问题

CloudOmit 来自一次真实的 iCloud 排查。很多代码项目放在 iCloud 云盘或 iCloud 同步的“文稿”里，依赖、虚拟环境和构建产物（如 `node_modules`、`DerivedData`、`.venv`）会生成大量小文件。系统曾长期显示“正在上传 **62,032 个项目**”，停在 **8.49 GB / 8.81 GB**；数量在五万多和六万多之间变化，每天最后一批都像“正在上传”却迟迟不结束。排查时切换 Wi‑Fi、手机热点、重启应用或做普通网络探测，都不能稳定解决——网络可以连通时，iCloud 自己的后台队列、元数据提交和云端状态仍可能没有进展。因此，不能简单断言“都是网络问题”，也不能保证清理某个目录就能修好 iCloud。

CloudOmit 处理的是其中**可避免的那部分负担**：

- **项目继续留在原路径。** 不把项目搬出 iCloud，不修改项目路径，不创建软链接替代目录，不删除 `node_modules` 迫使你每次重新安装，也不读写 iCloud 私有数据库或重启同步进程。
- **只排除经过复核的可重建缓存。** 通过 Foundation 公开的 `ubiquitousItemIsExcludedFromSync` 属性，仅对你明确登记的项目内符合条件的缓存子目录设置排除标记；源代码、笔记、应用包、`.git`、凭据和其他受保护内容不会被自动当作缓存目标。当前源码分支还支持手动「指定目录」，同样要单独确认整目录并经过保护检查，详见[版本区别](#release-status)。
- **减少 iCloud 需要搬运的文件量。** 大量可重新下载的依赖和构建产物不再参与同步，项目源代码和文档仍可在原位置同步，节省的是本机逻辑大小估算，不保证 iCloud 配额立即变化。
- **先看清楚，再决定。** 自动识别只读；已有缓存需要人工确认；自动排除需要按项目主动开启并满足严格条件。工具会校验身份、祖先、云端状态和目录树，写入前后都会再次复核。

**它不能做什么：** CloudOmit 不是 iCloud 修复服务，不能强制上传、修复 iCloud 后台或 icloud.com 状态，也不能保证所有卡住的队列都会恢复。如果 iCloud 服务、账号状态或系统后台本身异常，请按 Apple 官方途径单独处理；CloudOmit 不取代系统诊断，也不会声称某个网络或缓存是唯一根因。

<a id="release-status"></a>
## 版本区别：当前源码分支与已打标签的 v0.1.2

页面顶部的下载链接指向已打标签的 **v0.1.2**。当前源码分支包含尚未发布的更新，**不在**该下载包中。

### 当前源码分支（未发布；v0.1.2 下载包不包含）

- **指定目录：** 在规则中心粘贴已登记项目内某个目录的完整路径，或点「选择文件夹…」，即可添加「指定目录」；排除管理中显示为 `/相对路径`，并带有「指定目录」标记。它们只能人工复核，绝不自动排除。指定目录按整个文件夹处理（包括源码和文档）；若内部含有受保护内容、应用包、占位文件或不安全项目，操作会被阻止。排除指定目录必须与缓存选择分开、单独确认。若已排除的指定目录包含嵌套缓存候选，其下的缓存由该父目录覆盖。
- **批量操作：** 在排除管理可通过可见的复选框或点击行多选目录，再使用「排除所选…」或「恢复所选…」并只确认一次；确认框最多列出 6 条完整路径，其余以数量显示。重叠路径只处理最外层，所选目录必须处于相同状态；指定目录不能与缓存混选，需分别复核确认。页面显示各状态数量、实时结果摘要，并提供清除搜索和「重置筛选」；同时有缓存和指定目录时，不再合并全选，而是分别提供「选择缓存」和「选择指定目录」按钮；禁用、空状态和底部说明也更明确地提示缺少的条件。后台只读扫描进行时，一次请求操作会排队并在扫描结束后继续，而不是所有控件反复闪烁禁用。
- **筛选：** 可按**状态**（待确认、已排除、例外、处理失败）、**项目**、**目录分类**（全部分类、指定目录、自定义规则或某个具体规则）以及**路径、规则或失败原因**文本搜索；「处理失败」视图还提供**失败原因**筛选，并按原因分组计数。
- **失败与预检分开记录：** 目录失败记录与 300 条活动日志分开保存，日志轮转或点「清空全部记录」后仍保留（备份和未解决的目录失败会保留）。界面区分「预检未通过」与「排除失败」「恢复失败」：预检未通过提供「重新检查」，写入失败提供「重试排除…」或「重试恢复…」；只有同一目录记录成功或通过预检时才清除对应失败。之后扫描产生的预检失败不会覆盖该目录已有的排除/恢复写入失败。
- **扫描与渲染更轻量：** 大目录遍历直接使用本地 `readdir`/`fstatat` 元数据，减少重复的名称规范化。后台重新扫描会忽略严格位于已排除目录内部的事件，并对重复的事件触发的活跃行增量扫描自适应拉大间隔；完整扫描、规则变更、新目录和显式检查不受该间隔延迟。目录与传输列表使用惰性、较少分配的聚合和合并刷新，传输行的访达定位按钮也在渲染路径之外检查目标是否存在。规则、发现与设置避免重复计算，安全的设置项会在页面出现或应用激活时刷新。
- **安全边界仍然有效：** 写入仍要求已登记项目，并校验身份、祖先、云端状态和目录树，写入前后都会复核。指定目录永不自动处理；恢复例外仍阻止自动再次排除；受保护内容、应用包、占位文件、共享项和不安全链接仍会阻止更改。

![排除管理：状态统计、可见结果、复选框以及缓存和指定目录分开选择与确认的合成界面](docs/images/exclusions-zh-CN.png)

### 已打标签的 v0.1.2（即上方下载包）

- **点击通知进入实时传输**：长时间没有进展时，即使主窗口已关闭也会发出通知；点击通知会激活 CloudOmit 并直接打开“实时传输”。
- **规则一键预设**：规则中心新增 **推荐**（默认选择）、**加强**（常见依赖与构建缓存）和 **最强**（全部内置规则）。预设只改变识别范围，标记“先确认”的规则仍需确认，绝不会因此变成自动排除。
- **文档与截图更清楚**：README 补充不安装替代方案、`.DS_Store` 排查和新界面说明；所有预览截图统一为纯白背景，并新增实时传输页面截图。
- **验证**：v0.1.2 发布验证记录了 70 项 XCTest 全部通过，包含预设嵌套和范围覆盖。v0.1.2 同时包含 v0.1.1 的功能：首次启动阻塞式安全提示；通过公开 API 识别活跃的 iCloud 云盘、文稿、桌面，并只读发现已有排除的已知缓存；默认透明玻璃窗口材质及「经典纯色」回退；组合菜单栏指标；基于本地元数据的扫描，以及可独立滚动、可编辑的规则中心。同一合成 10 万文件基准的单次热缓存采样中，完整扫描从 `10.66 s` 降到 `1.61 s`，单项目增量从 `52.46 ms` 降到 `7.02 ms`；这是单机采样，不代表通用速度承诺。详见[更新记录](CHANGELOG.md)与[性能记录](docs/Performance.md)。

## 下载与安装

发布页提供 Apple 芯片和 Intel 通用包，DMG 与 ZIP **任选其一**，并同时发布 `SHA256SUMS.txt`：

```sh
cd ~/Downloads
shasum -a 256 CloudOmit-0.1.2-universal.dmg
```

1. 从[同一发布页](https://github.com/PuerJJJ/CloudOmit/releases/tag/v0.1.2)下载安装包和校验文件，将计算出的 SHA-256 与对应行逐字比较；如果使用 ZIP，请替换为 ZIP 文件名。
2. 打开 DMG 把 CloudOmit 拖入“应用程序”，或解压 ZIP 后把应用移入“应用程序”，再从访达打开。
3. **公开版使用 ad hoc 签名，没有 Developer ID 签名，未经 Apple 公证。** macOS 可能阻止首次启动。只有在来源可信、校验一致并决定信任该构建时，才继续；遇到阻止时按[用户指南](docs/Guide.zh-CN.md)从“系统设置 → 隐私与安全性 → 仍要打开”单独允许该应用。**不要关闭 Gatekeeper、SIP 或移除安全元数据。** 不接受 ad hoc 签名或无法校验时，请从源码自行构建；上面列出的当前未发布分支功能需要从源码构建后才能使用。

## 首次启动与最初五分钟

启动后会先出现阻塞式安全提示，说明：排除可能移除云端及其他设备上的副本；不能把源代码、文档、照片、数据库、`.git`、凭据或无法重建的内容当作缓存；恢复只处理当前本机文件，找不回旧版本；本工具不能强制上传或修复 iCloud 后台；本地备份默认关闭，重要数据请另行备份。只有勾选确认框后“我已理解，继续”才可点击。确认前不会开始监控、发现扫描或排除；待确认时菜单栏显示 `exclamationmark.shield.fill`，菜单里也会提示先阅读风险，此时退出不会改动任何内容。

![首次启动安全提示](docs/images/consent-zh-CN.png)

1. **先只读查看。** 确认安全提示后，概览会自动列出检测到的活跃 iCloud 位置，并只读查找已标记为排除的已知缓存。它不会自动添加项目或更改同步。要复核或恢复某个已识别目录，请在“项目管理”中添加它所属的上级项目。也可以直接点击概览中的 iCloud 位置按钮从那里选择项目。
2. **只添加一个项目。** 在“项目管理”选择 iCloud 云盘，或已启用 iCloud 的“文稿”“桌面”内的一个项目。初始不登记真实项目，首次扫描只读。包含 `.git` 的仓库可以登记，仓库元数据受保护。
3. **先看后改。** 在“排除管理”核对路径、文件数和预计减少的同步量，先用可重建的小缓存试一次。需要时先在“设置 → 备份”开启本地校验副本。备份默认关闭，估算基于本机逻辑大小，不代表实际释放的 iCloud 配额。
4. **按项目开启自动排除。** 只有明确新建、匹配默认内置规则且检查通过的缓存才可能自动处理，例如有项目清单的 `node_modules`。启动时会检查已有记录，只有同一目录身份且仍符合条件才可自动补回标记。重建目录、自定义规则、事件不明确、已有云端副本或上传/共享状态不明确时，需要人工复核或会被拒绝。
5. **恢复与暂停。** 恢复前会先记录持久例外，避免之后自动再次排除；恢复只让 iCloud 重新处理当前内容，不找回历史版本。暂停、移除项目或退出应用都不会撤销已设置的排除标记；要让目录重新同步，请先执行恢复。

<img src="docs/images/menubar-zh-CN.png" alt="菜单栏组合显示示例：上传速度、百分比、批次项数" width="366">

![菜单栏弹出面板示例](docs/images/menu-zh-CN.png)

![统一纯白背景下的实时传输页面截图](docs/images/transfers-zh-CN.png)

## 功能与安全边界

- **内置规则与手动复核**：97 条内置规则，默认启用 11 条识别规则；`build`、`dist`、`.venv` 等更宽泛的目录默认只识别、不自动处理。规则页可用 **推荐 / 加强 / 最强** 一键选择，自定义规则会保留。[查看完整规则表](docs/Rules.md)。规则中心目录可独立滚动，修改开关会立即保存并请求后续扫描。当前源码分支的指定目录、批量操作、筛选和持久化失败视图见[版本区别](#release-status)。
- **不改项目路径**：只通过公开属性设置标记，不迁移项目、不用软链接替换目录、不读写 iCloud 私有数据库、不重启同步进程。工具不能强制上传、修复云盘后台或仅凭停滞断言网络故障。
- **写入前复核**：校验目录身份、祖先、云端状态和目录树。共享项、占位文件、应用包、受保护数据和不安全链接都可能阻止操作。回读只确认本机标记，不表示云端处理完成。
- **访达集成可选**：在系统扩展设置中开启 CloudOmit Finder，或使用访达“服务”菜单。“排除 iCloud 同步”“恢复同步”都只发起复核，仍需在主应用确认。菜单位置、登录项和可用性取决于系统和签名，不可用时请用主窗口。
- **玻璃与外观选项**：在“设置 → 通用 → 窗口材质”选择“透明玻璃（默认）”或“经典纯色”；“外观”可单独选择跟随系统、浅色或深色。透明玻璃会显示桌面透过磨砂窗口的效果；真实应用使用系统材质，本文截图统一使用纯白预览背景。
- **数据留在本机**：全局进度来自系统公开通知；文件明细限于已登记项目；自动发现结果仅保存在运行内存。路径、规则、恢复例外、未解决的目录失败记录及最多 300 条活动记录仅保存在本机，备份可能包含完整文件。无遥测，不需输入 iCloud 凭据。

![设置页：窗口材质与菜单栏显示选项](docs/images/settings-zh-CN.png)

## 不想安装软件时怎么办

CloudOmit 不是必装工具。如果只想测试同步排除属性本身，请按[上面的公开 API 教程](#foundation-tutorial)只对一次性空目录操作；该脚本会有意拒绝非空目录。对真实项目而言，最干净、只用系统自带功能的替代方案，是把代码项目放在 iCloud 之外，用 Git 同步源码：

1. **先把项目复制出 iCloud。** 在访达中把项目从 iCloud 云盘复制到本机这样的目录：`~/Developer`。打开副本并运行需要的构建或测试，确认文件完整。在副本验证并另行备份之前，不要删除 iCloud 里的原项目。
2. **依赖在本机重建。** 在本地项目中重新安装依赖，源码用 Git 远程仓库或其他你控制的备份同步。`node_modules`、`DerivedData`、`.venv`、`build`、`dist` 等生成目录就不再经过 iCloud。
3. **如果项目必须留在 iCloud**，访达没有受支持的“只忽略某个子文件夹”开关。公开的 Foundation 属性确实存在（见[上面的教程](#foundation-tutorial)），但那个简短脚本不是面向真实缓存的批量工具。不借助 CloudOmit 等工具时，可靠做法是在本机克隆项目来开发，只把源码或少量文档留在 iCloud。部分工具链支持把缓存位置改到本机磁盘；除非确认工具链支持，否则不要依赖符号链接。
4. **临时卡住时**，先备份、关闭正在写入项目的应用，再按下面的 `.DS_Store` 步骤排查。这些步骤不能修复异常的 iCloud 后台服务；如果重启后仍不前进，请联系 Apple 支持。

## iCloud 卡在 `.DS_Store` 怎么办

`.DS_Store` 是访达生成的隐藏元数据文件，不是项目源码，也不是缓存目录，更不是大文件。CloudOmit 只对目录应用规则，不会删除单个文件，因此它不能排除或清理 `.DS_Store`；它出现在传输队列里，往往只是访达或 iCloud 同步状态的表现，并不是项目里需要保留的大文件。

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

已打标签的 v0.1.2 发布验证记录了 70 项 XCTest 全部通过，包含规则预设的嵌套与覆盖。同一报告还记录了导出的规则页可滚内容高度为 6168 pt、视口 306 pt，显示 **推荐 11 / 加强 83 / 最强 97**，并成功滚动到底部 Build Artifacts/Testing 区域；也记录了真实临时 iCloud 目录的排除/重新加入检查、FSEvents 自动化实测，以及 3 个活跃位置共 115,732 个目录项的只读发现。这些检查未在另一台 iCloud 设备或 Intel 硬件上验证。当前源码的 `Tests/` 下包含 76 个 XCTest 测试方法，在原有套件基础上增加了指定目录、已排除父目录覆盖嵌套缓存、失败记录持久化与旧记录迁移、预检相关用例；请运行上面的命令在本地验证这个未发布分支。详见[实测范围](docs/Validation.md)与[打包验证](docs/Validation.md#reproduce-offline-checks--复现离线检查)。

[中文指南](docs/Guide.zh-CN.md) · [实测范围](docs/Validation.md) · [性能](docs/Performance.md) · [架构说明](docs/Architecture.md) · [贡献指南](CONTRIBUTING.md) · [安全报告](SECURITY.md) · [更新记录](CHANGELOG.md)

## 调研参考

独立实现，以下为设计时查阅的公开资料与同类项目，不是运行依赖：[Apple Foundation](https://developer.apple.com/documentation/foundation/urlresourcevalues/ubiquitousitemisexcludedfromsync) · [Cargo #16728](https://github.com/rust-lang/cargo/pull/16728) · [exclude-icloud-artifacts](https://github.com/amosavian/exclude-icloud-artifacts) · [SyncGlass](https://github.com/alberti42/SyncGlass)。

本项目与 Apple 无隶属关系。iCloud、macOS 均为 Apple Inc. 的商标。
