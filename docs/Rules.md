# Cache rules · 缓存规则

Version 0.1.2 · 97 built-in rules · 11 enabled for discovery by default. These are **not** 97 automatic exclusions. Automation itself is off by default.

首版内置 97 条规则，默认只启用 11 条进行识别。所有项目的自动排除开关初始均为关闭。

The Rules page provides three one-click selections: **Recommended** restores the 11 defaults, **Enhanced** adds common dependency/build caches that are strong signals, and **Strongest** enables all 97 built-ins, including broad or ambiguous names. Selecting a preset never bypasses review: every Review rule still asks for confirmation before an exclusion.

规则中心提供三个一键选择：**推荐**恢复默认的 11 条规则，**加强**加入较明确的常见依赖和构建缓存，**最强**启用全部 97 条内置规则（包括通用或含义较宽的目录名）。选择预设不会跳过复核：所有“手动”规则在排除前仍会请求确认。

- **Default / 默认**: discovery is on. Only after opt-in can a qualifying new directory or safe repair be automatic. Existing matches are reviewed. 启用自动排除后，只有通过检查的新建缓存或同一身份的标记修复才可自动处理，已有目录须确认。
- **Review / 手动**: off by default. Enabling a rule adds candidates, not automatic changes. Custom leaf names and `*` / `?` patterns are also manual. 启用只增加候选，不授予自动修改权限；自定义单层目录名和通配规则也始终需要确认。
- Matches are case-sensitive directory names or path suffixes. Many require project markers inside the registered root. A `CACHEDIR.TAG` rule suggests its containing directory by marker presence only; it does not validate the tag signature. A name is never proof that contents can be discarded. 目录名或路径后缀区分大小写，多数规则还需项目特征文件。`CACHEDIR.TAG` 只按标记文件存在识别父目录，不校验签名。请核实实际内容。
- Source of truth / 规则与证据条件：[Rules.swift](../Sources/Core/Rules.swift) · [Scanner.swift](../Sources/Core/Scanner.swift) · [Safety.swift](../Sources/Core/Safety.swift).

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
