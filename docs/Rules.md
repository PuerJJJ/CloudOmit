# Cache rules · 缓存规则

Current source (still versioned 0.1.2 locally) · latest tagged release: v0.1.2 · requires macOS 14 or later · 97 built-in rules · 11 enabled for discovery by default · Enhanced 83 · Strongest 97. These are **not** 97 automatic exclusions. Automation itself is off by default.

当前源码（本地版本号仍为 0.1.2）· 最新已打标签的发布版：v0.1.2 · 需要 macOS 14 或更高版本 · 内置 97 条规则，默认只启用 11 条进行识别 · 加强 83 条 · 最强 97 条。这些规则**不是** 97 个自动排除项，所有项目的自动排除开关初始均为关闭。

> **Current source vs tagged release / 当前源码与已打标签的发布版:** This page describes the current source checkout, which includes specified folders (whole-folder targets), persistent failure records, refined Local folders review/batch controls, and adaptive background scans added after the v0.1.2 tag. The tagged v0.1.2 download has built-in rules, custom patterns, and presets, but may show fewer controls. 本页描述当前源码，其中包括 v0.1.2 标签之后新增的指定目录（整目录目标）、持久失败记录、细化后的排除管理复核/批量控件和自适应后台扫描；已打标签的 v0.1.2 下载版包含内置规则、自定义规则和预设，但界面可能更少。

## Target types · 目标类型

| Target / 目标 | How it is selected / 选择方式 | Automatic? / 能否自动 |
| --- | --- | --- |
| Built-in rule / 内置规则 | Toggle a rule for the selected project in Rules / 在规则中心为所选项目开启规则 | Only default, confirmation-free built-ins on an opted-in project after baseline, newness, and safety checks / 仅限主动开启项目中默认启用且不要求确认的内置规则，并须通过基线、新建和安全检查 |
| Custom pattern / 自定义规则 | Add a folder name or glob in **Add rule** / 在“添加规则”中输入目录名或通配模式 | Never; always manual. / 永不自动，始终手动。 |
| Specified folder / 指定目录 (current source / 当前源码) | Enter an absolute path or use **Choose folder…** / 输入完整路径或“选择文件夹…” | Never; confirmed as a whole folder separately from cache selections. Not a glob. / 永不自动；与缓存选择分开进行整目录确认；不是通配符。 |

## Presets and modes · 预设与模式

The Rules page provides three one-click selections for **built-in rules only**: **Recommended** restores the 11 defaults, **Enhanced** adds common dependency/build caches for 83 total, and **Strongest** enables all 97 built-ins, including broad or ambiguous names. Presets keep custom patterns and specified folders, and never bypass review: every rule marked **Confirm first** still asks for confirmation before an exclusion.

规则中心提供三个仅针对**内置规则**的一键选择：**推荐**恢复默认的 11 条规则，**加强**加入较明确的常见依赖和构建缓存共 83 条，**最强**启用全部 97 条内置规则（包括通用或含义较宽的目录名）。预设会保留自定义规则和指定目录，也不会跳过复核：所有标记为“先确认”的规则在排除前仍会请求确认。

- **Default / 默认**: discovery is on. Only after opt-in can a qualifying new directory or safe repair be automatic. Existing matches are reviewed. 启用自动排除后，只有通过检查的新建缓存或同一身份的标记修复才可自动处理，已有目录须确认。
- **Review / 手动**: off by default. Enabling a rule adds candidates, not automatic changes. 启用只增加候选，不授予自动修改权限；这类规则始终需要确认。

## Background scans · 后台扫描

CloudOmit scans project folders read-only in the background and rechecks after file-system changes. The Rules page stays scrollable and its toggles and presets remain usable while a read-only scan is running: changes are saved immediately and request a follow-up scan; only locked local settings disable rule controls. A single review, recheck, retry, or batch action requested from Local folders during such a scan is queued with a visible note and opens its confirmation after the scan; only one review is queued at a time. Structural project operations may still be disabled while background work is busy.

后台扫描只读检查项目文件夹，并在文件系统变化后重新检查。只读扫描进行时，规则页仍可滚动，开关和预设仍可操作：更改会立即保存并请求后续扫描；只有本地设置被锁定时规则控件才禁用。在此期间从排除管理发起的单次复核、重新检查、重试或批量操作会先排队并显示提示，扫描结束后再打开确认；同一时间只排队一个复核。后台工作繁忙时，结构性项目操作仍可能禁用。

To reduce repeated work, CloudOmit ignores file-system events inside folders that are already excluded and local-only (an excluded parent already covers its subtree; an event on the excluded row itself still counts). Rescans are scoped to changed locations when safe, continuous churn in active folders backs off to bounded spacing, and full rescans are coalesced. This is adaptive behavior, not an instant timer or zero CPU/disk activity, and a change may not appear immediately; use an explicit check when a fresh result is needed.

为减少重复工作，CloudOmit 会忽略已排除且仅保留本地的目录内部的文件系统事件（被排除的父目录已覆盖其子树；该已排除行本身的事件仍会处理）。安全时会只重扫发生变化的相关范围；活跃目录的持续变动会拉长间隔并设有上限，完整重扫也会合并。这是自适应行为，不是即时定时器，也不代表 CPU 或磁盘活动为零；变化未必立即显示，需要最新结果时请显式检查。

## Matching and safety · 匹配与安全

- **Directory only and outermost match / 仅匹配目录且取最外层：** Rules match directories, never files. Matching is case-sensitive against the directory name or relative path suffix (at any depth). `*` matches any characters within one path component, `?` matches one character, and `**` can span path components in the engine; custom patterns in the UI are a single folder name/glob without `/`, `\`, or `:`. Discovery prunes at the outermost matched directory, and batch selection collapses overlapping targets to the outermost folder. 规则只匹配目录，不匹配文件。匹配针对目录名或相对路径后缀（任意深度），区分大小写。`*` 匹配单个路径组件内的任意字符，`?` 匹配单个字符，引擎中的 `**` 可跨路径组件；界面中的自定义规则只接受不含 `/`、`\`、`:` 的单层目录名或通配模式。发现过程在最外层匹配目录处停止，批量选择也会把重叠目标合并到最外层目录。
- **Evidence / 证据：** Many built-ins require project markers inside the registered root (manifest, lockfile, config, sibling extension, or marker inside the directory). A project may contain `.git` and other protected metadata; scanning skips them and the project root is never a target. A `CACHEDIR.TAG` rule suggests its containing directory by marker presence only; it does not validate the tag signature. A name is never proof that contents can be discarded. 多数内置规则要求已登记项目根目录内存在项目特征文件（清单、锁文件、配置、同级扩展名或目录内标记）。项目可包含 `.git` 等受保护元数据，扫描会跳过它们，项目根目录绝不会成为目标。`CACHEDIR.TAG` 只按标记文件存在识别父目录，不校验签名。目录名永远不能证明内容可以丢弃。
- **Custom patterns / 自定义规则：** Manual-only, and they never change built-in switches or override protections. A custom pattern is at most 64 characters, requires at least two literal letters or digits, accepts only `*` and `?` as wildcards, rejects a short fragment wrapped in leading and trailing wildcards, and cannot duplicate a built-in or existing custom pattern. It matches directories at any depth, not files. 只能手动使用，不会改变内置开关，也不覆盖保护检查。自定义规则最长 64 个字符，至少包含两个明确的字母或数字，通配符只能是 `*` 和 `?`，不能用通配符包住过短片段，也不能重复内置或已有自定义规则。它匹配任意深度的目录，不匹配文件。
- **Specified folders / 指定目录 (current source / 当前源码)：** An exact project-relative path shown as `/relative/path`. It must be an existing real directory inside the registered project with no symbolic link in its path, and is never treated as a glob or matched against a sibling project. It covers the whole tree (including source and documents), is always manual, and is refused if the chain or tree contains protected content, a bundle, hard link, unsafe link, placeholder, shared item, conflict, or other unsupported item. Removing it changes detection only; existing exclusions stay until restored. 精确的项目相对路径，显示为 `/相对路径`。它必须是已登记项目内已存在的真实目录且路径中没有符号链接，永远不会被当作通配符，也不会匹配到其他同名项目。它覆盖整棵目录树（包括源码和文档），始终手动处理；如果路径链或目录树包含受保护内容、应用包、硬链接、不安全链接、占位项目、共享项、冲突或其他不支持项目，会被拒绝。移除它只改变识别范围，已有排除仍需手动恢复。
- **Protected items / 受保护项目：** VCS and secret directories or files (for example `.git`, `.svn`, `.hg`, `.bzr`, `.ssh`, `.aws`, `.env`, `.npmrc`, `id_rsa`, `secrets`, `credentials.json`, `auth.json`, `service-account*`), private keys/certificates, database files, package/resource bundles (for example `.app`, `.framework`, `.bundle`, `.xcodeproj`, `.xcresult`, `.pages`), hard-linked files, special files, placeholders (`*.icloud`, `.placeholder` / `*.placeholder`, dataless items), and unsafe symbolic links are not followed or counted during discovery, and block any target whose chain or tree contains them. Only relative symbolic links resolving inside the target are allowed. 版本控制与密钥目录或文件（如 `.git`、`.svn`、`.hg`、`.bzr`、`.ssh`、`.aws`、`.env`、`.npmrc`、`id_rsa`、`secrets`、`credentials.json`、`auth.json`、`service-account*`）、私钥/证书、数据库文件、应用或资源包（如 `.app`、`.framework`、`.bundle`、`.xcodeproj`、`.xcresult`、`.pages`）、硬链接文件、特殊文件、占位项目（`*.icloud`、`.placeholder` / `*.placeholder`、dataless 项目）和不安全符号链接在发现时不会被跟随或计入，并会在路径链或目录树包含它们时阻止整个目标。只有解析后仍位于目标内部的相对符号链接可以保留。
- **Source of truth / 规则与证据条件：** [Rules.swift](../Sources/Core/Rules.swift) · [Scanner.swift](../Sources/Core/Scanner.swift) · [Safety.swift](../Sources/Core/Safety.swift) · [Library.swift](../Sources/Core/Library.swift).

| Ecosystem / 生态 | Match / 匹配 | Mode / 模式 | Rule ID |
| --- | --- | --- | --- |
| Node.js | `node_modules` | Default / 默认 | `node.node-modules` |
| Node.js | `.npm/_cacache` | Default / 默认 | `node.npm-cache` |
| Node.js | `npm-cache` | Review / 手动 | `node.npm-cache-folder` |
| Node.js | `.npm` | Review / 手动 | `node.npm-directory` |
| Node.js | `.pnpm-store` | Review / 手动 | `node.pnpm-store` |
| Node.js | `.yarn/cache` | Review / 手动 | `node.yarn-cache` |
| Node.js | `bower_components` | Review / 手动 | `node.bower-components` |
| Python | `__pycache__` | Default / 默认 | `python.pycache` |
| Python | `.pytest_cache` | Default / 默认 | `python.pytest-cache` |
| Python | `.mypy_cache` | Default / 默认 | `python.mypy-cache` |
| Python | `.ruff_cache` | Default / 默认 | `python.ruff-cache` |
| Python | `.hypothesis` | Review / 手动 | `python.hypothesis-cache` |
| Python | `.tox` | Review / 手动 | `python.tox` |
| Python | `.nox` | Review / 手动 | `python.nox` |
| Python | `.venv` | Review / 手动 | `python.virtualenv` |
| Python | `venv` | Review / 手动 | `python.venv` |
| Python | `env` | Review / 手动 | `python.env-virtualenv` |
| Python | `.eggs` | Review / 手动 | `python.eggs` |
| Python | `*.egg-info` | Review / 手动 | `python.egg-info` |
| Python | `.ipynb_checkpoints` | Review / 手动 | `python.ipynb-checkpoints` |
| Python | `__pypackages__` | Review / 手动 | `python.pypackages` |
| Python | `.cache/pip` | Default / 默认 | `python.pip-cache` |
| Swift | `.build` | Review / 手动 | `swift.build` |
| Swift | `DerivedData` | Review / 手动 | `swift.derived-data` |
| Swift | `ModuleCache.noindex` | Default / 默认 | `swift.module-cache` |
| Swift | `.swiftpm` | Review / 手动 | `swift.swiftpm` |
| Swift | `SourcePackages` | Review / 手动 | `swift.source-packages` |
| JVM | `.gradle` | Review / 手动 | `jvm.gradle` |
| JVM | `.kotlin` | Review / 手动 | `jvm.kotlin` |
| JVM | `.m2/repository` | Review / 手动 | `jvm.m2-repository` |
| Build Systems | `target` | Review / 手动 | `build.target` |
| .NET | `obj` | Review / 手动 | `dotnet.obj` |
| .NET | `bin` | Review / 手动 | `dotnet.bin` |
| .NET | `packages` | Review / 手动 | `dotnet.packages` |
| .NET | `.vs` | Review / 手动 | `dotnet.vs` |
| .NET | `TestResults` | Review / 手动 | `dotnet.test-results` |
| .NET | `.nuget` | Review / 手动 | `dotnet.nuget` |
| C/C++ | `CMakeFiles` | Review / 手动 | `cpp.cmake-files` |
| C/C++ | `cmake-build-*` | Review / 手动 | `cpp.cmake-build` |
| C/C++ | `.cache/clangd` | Default / 默认 | `cpp.clangd-cache` |
| C/C++ | `.cache/ccache` | Default / 默认 | `cpp.ccache` |
| Rust | `vendor` | Review / 手动 | `rust.vendor` |
| Go | `.cache/go-build` | Default / 默认 | `go.build-cache` |
| Go | `vendor` | Review / 手动 | `go.vendor` |
| Go | `bin` | Review / 手动 | `go.bin` |
| Ruby | `vendor/bundle` | Review / 手动 | `ruby.vendor-bundle` |
| Ruby | `vendor/cache` | Review / 手动 | `ruby.vendor-cache` |
| Ruby | `.sass-cache` | Review / 手动 | `ruby.sass-cache` |
| Ruby | `tmp/cache` | Review / 手动 | `ruby.tmp-cache` |
| Ruby | `public/assets` | Review / 手动 | `ruby.public-assets` |
| PHP | `vendor` | Review / 手动 | `php.vendor` |
| PHP | `.phpunit.cache` | Review / 手动 | `php.phpunit-cache` |
| PHP | `bootstrap/cache` | Review / 手动 | `php.laravel-bootstrap-cache` |
| PHP | `storage/framework/cache` | Review / 手动 | `php.laravel-framework-cache` |
| PHP | `storage/framework/views` | Review / 手动 | `php.laravel-framework-views` |
| PHP | `var/cache` | Review / 手动 | `php.symfony-cache` |
| Flutter | `.dart_tool` | Review / 手动 | `flutter.dart-tool` |
| Flutter | `.pub-cache` | Review / 手动 | `flutter.pub-cache` |
| Flutter | `ios/Pods` | Review / 手动 | `flutter.ios-pods` |
| Unity | `Library` | Review / 手动 | `unity.library` |
| Unity | `Temp` | Review / 手动 | `unity.temp` |
| Unity | `Logs` | Review / 手动 | `unity.logs` |
| Unity | `UserSettings` | Review / 手动 | `unity.user-settings` |
| Unity | `MemoryCaptures` | Review / 手动 | `unity.memory-captures` |
| Unity | `Build` | Review / 手动 | `unity.build` |
| Unity | `Builds` | Review / 手动 | `unity.builds` |
| Frontend | `.next` | Review / 手动 | `frontend.next` |
| Frontend | `.nuxt` | Review / 手动 | `frontend.nuxt` |
| Frontend | `.svelte-kit` | Review / 手动 | `frontend.svelte-kit` |
| Frontend | `.astro` | Review / 手动 | `frontend.astro` |
| Frontend | `.angular/cache` | Review / 手动 | `frontend.angular-cache` |
| Frontend | `.turbo` | Review / 手动 | `frontend.turbo` |
| Frontend | `.parcel-cache` | Review / 手动 | `frontend.parcel-cache` |
| Frontend | `.vite` | Review / 手动 | `frontend.vite` |
| Frontend | `.output` | Review / 手动 | `frontend.output` |
| Frontend | `storybook-static` | Review / 手动 | `frontend.storybook-static` |
| Frontend | `playwright-report` | Review / 手动 | `frontend.playwright-report` |
| Frontend | `test-results` | Review / 手动 | `frontend.test-results` |
| Frontend | `.nyc_output` | Review / 手动 | `frontend.nyc-output` |
| AI/ML | `.cache/huggingface` | Review / 手动 | `ai.huggingface-cache` |
| AI/ML | `.cache/torch` | Review / 手动 | `ai.torch-cache` |
| AI/ML | `.cache/torch_extensions` | Review / 手动 | `ai.torch-extensions` |
| AI/ML | `huggingface` | Review / 手动 | `ai.huggingface` |
| AI/ML | `mlruns` | Review / 手动 | `ai.mlruns` |
| AI/ML | `wandb` | Review / 手动 | `ai.wandb` |
| AI/ML | `lightning_logs` | Review / 手动 | `ai.lightning-logs` |
| AI/ML | `checkpoints` | Review / 手动 | `ai.checkpoints` |
| AI/ML | `runs` | Review / 手动 | `ai.runs` |
| AI/ML | `saved_model` | Review / 手动 | `ai.saved-model` |
| AI/ML | `outputs` | Review / 手动 | `ai.outputs` |
| AI/ML | `models` | Review / 手动 | `ai.models` |
| General | `.cache` | Review / 手动 | `general.cache` |
| General | `CACHEDIR.TAG` | Review / 手动 | `general.cachedir-tag` |
| Build Artifacts | `build` | Review / 手动 | `general.build` |
| Build Artifacts | `dist` | Review / 手动 | `general.dist` |
| Build Artifacts | `out` | Review / 手动 | `general.out` |
| Testing | `coverage` | Review / 手动 | `general.coverage` |
