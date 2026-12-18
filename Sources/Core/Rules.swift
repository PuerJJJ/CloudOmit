import Foundation

public struct CacheRule: Identifiable, Sendable, Hashable {
    public let id: String
    public let family: String
    public let pattern: String
    public let enabledByDefault: Bool
    public let requiresConfirmation: Bool

    public init(
        id: String,
        family: String,
        pattern: String,
        enabledByDefault: Bool,
        requiresConfirmation: Bool
    ) {
        self.id = id
        self.family = family
        self.pattern = pattern
        self.enabledByDefault = enabledByDefault
        self.requiresConfirmation = requiresConfirmation
    }
}

enum CacheRuleTargetKind: Sendable {
    case directory
}

struct CacheRuleEvidence: Sendable {
    let selfMarkers: [String]
    let ancestorMarkers: [String]
    let siblingExtensions: [String]

    init(
        selfMarkers: [String] = [],
        ancestorMarkers: [String] = [],
        siblingExtensions: [String] = []
    ) {
        self.selfMarkers = selfMarkers
        self.ancestorMarkers = ancestorMarkers
        self.siblingExtensions = siblingExtensions
    }
}

struct CacheRuleDefinition: Sendable {
    let rule: CacheRule
    let targetKind: CacheRuleTargetKind
    let evidence: CacheRuleEvidence?
}

private enum MarkerSets {
    static let node: [String] = [
        "package.json",
        "package-lock.json",
        "npm-shrinkwrap.json",
        "yarn.lock",
        "pnpm-lock.yaml",
        "bun.lock",
        "bun.lockb"
    ]

    static let python: [String] = [
        "pyproject.toml",
        "setup.py",
        "setup.cfg",
        "requirements.txt",
        "requirements-dev.txt",
        "Pipfile",
        "Pipfile.lock",
        "poetry.lock",
        "pdm.lock",
        "uv.lock",
        "tox.ini",
        "pytest.ini",
        "mypy.ini",
        "ruff.toml",
        ".ruff.toml",
        "noxfile.py"
    ]

    static let swift: [String] = [
        "Package.swift",
        "Package.resolved"
    ]

    static let xcode: [String] = [
        "Package.swift",
        "*.xcodeproj",
        "*.xcworkspace"
    ]

    static let gradle: [String] = [
        "build.gradle",
        "build.gradle.kts",
        "settings.gradle",
        "settings.gradle.kts",
        "gradlew",
        "gradlew.bat"
    ]

    static var kotlin: [String] {
        gradle + ["*.kt", "*.kts"]
    }

    static let dotnet: [String] = [
        "*.csproj",
        "*.fsproj",
        "*.vbproj",
        "*.sln",
        "*.slnx",
        "global.json",
        "Directory.Build.props",
        "Directory.Build.targets",
        "packages.config"
    ]

    static let cmake: [String] = [
        "CMakeLists.txt",
        "CMakeCache.txt",
        "CMakePresets.json"
    ]

    static let rust: [String] = [
        "Cargo.toml",
        "Cargo.lock"
    ]

    static let go: [String] = [
        "go.mod",
        "go.work",
        "go.sum"
    ]

    static let ruby: [String] = [
        "Gemfile",
        "Gemfile.lock",
        "Rakefile",
        "*.gemspec",
        "config.ru",
        ".ruby-version"
    ]

    static let rails: [String] = [
        "config/application.rb",
        "config/environment.rb",
        "bin/rails",
        "config.ru",
        "Rakefile",
        "Gemfile"
    ]

    static let php: [String] = [
        "composer.json",
        "composer.lock"
    ]

    static let symfony: [String] = [
        "bin/console",
        "symfony.lock",
        "config/bundles.php"
    ]

    static let flutter: [String] = [
        "pubspec.yaml",
        "pubspec.lock"
    ]

    static let pods: [String] = [
        "Podfile",
        "Podfile.lock",
        "*.xcodeproj",
        "*.xcworkspace"
    ]

    static let unity: [String] = [
        "ProjectSettings/ProjectVersion.txt",
        "ProjectSettings"
    ]

    static let ai: [String] = [
        "pyproject.toml",
        "requirements.txt",
        "environment.yml",
        "environment.yaml",
        "Pipfile",
        "poetry.lock",
        "setup.py",
        "setup.cfg",
        "*.ipynb",
        "*.py"
    ]

    static var broad: [String] {
        node
            + python
            + swift
            + xcode
            + gradle
            + dotnet
            + cmake
            + rust
            + go
            + ruby
            + php
            + flutter
            + unity
            + [
                "vite.config.js",
                "vite.config.ts",
                "webpack.config.js",
                "webpack.config.ts",
                "rollup.config.js",
                "rollup.config.ts",
                "angular.json",
                "tsconfig.json",
                "Makefile",
                "meson.build",
                "artisan",
                "bin/console",
                "Podfile"
            ]
    }
}

private func makeRule(
    id: String,
    family: String,
    pattern: String,
    enabledByDefault: Bool,
    requiresConfirmation: Bool,
    targetKind: CacheRuleTargetKind,
    selfMarkers: [String] = [],
    ancestorMarkers: [String] = [],
    siblingExtensions: [String] = []
) -> CacheRuleDefinition {
    let cacheRule = CacheRule(
        id: id,
        family: family,
        pattern: pattern,
        enabledByDefault: enabledByDefault,
        requiresConfirmation: requiresConfirmation
    )
    let evidence: CacheRuleEvidence?
    if selfMarkers.isEmpty && ancestorMarkers.isEmpty && siblingExtensions.isEmpty {
        evidence = nil
    } else {
        evidence = CacheRuleEvidence(
            selfMarkers: selfMarkers,
            ancestorMarkers: ancestorMarkers,
            siblingExtensions: siblingExtensions
        )
    }
    return CacheRuleDefinition(
        rule: cacheRule,
        targetKind: targetKind,
        evidence: evidence
    )
}

enum CacheRuleCatalog {
    static let definitions: [CacheRuleDefinition] = [
        makeRule(
            id: "node.node-modules",
            family: "Node.js",
            pattern: "node_modules",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "node.npm-cache",
            family: "Node.js",
            pattern: ".npm/_cacache",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "node.npm-cache-folder",
            family: "Node.js",
            pattern: "npm-cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "node.npm-directory",
            family: "Node.js",
            pattern: ".npm",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["_cacache"],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "node.pnpm-store",
            family: "Node.js",
            pattern: ".pnpm-store",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "node.yarn-cache",
            family: "Node.js",
            pattern: ".yarn/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "node.bower-components",
            family: "Node.js",
            pattern: "bower_components",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["bower.json", "package.json"]
        ),
        makeRule(
            id: "python.pycache",
            family: "Python",
            pattern: "__pycache__",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.python,
            siblingExtensions: ["py"]
        ),
        makeRule(
            id: "python.pytest-cache",
            family: "Python",
            pattern: ".pytest_cache",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            selfMarkers: ["CACHEDIR.TAG", "v/cache"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.mypy-cache",
            family: "Python",
            pattern: ".mypy_cache",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            selfMarkers: ["CACHEDIR.TAG"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.ruff-cache",
            family: "Python",
            pattern: ".ruff_cache",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            selfMarkers: ["CACHEDIR.TAG"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.hypothesis-cache",
            family: "Python",
            pattern: ".hypothesis",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["CACHEDIR.TAG", "unicode_data"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.tox",
            family: "Python",
            pattern: ".tox",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.nox",
            family: "Python",
            pattern: ".nox",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["noxfile.py", "pyproject.toml", "setup.cfg"]
        ),
        makeRule(
            id: "python.virtualenv",
            family: "Python",
            pattern: ".venv",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["pyvenv.cfg", "bin/activate"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.venv",
            family: "Python",
            pattern: "venv",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["pyvenv.cfg", "bin/activate"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.env-virtualenv",
            family: "Python",
            pattern: "env",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["pyvenv.cfg", "bin/activate"]
        ),
        makeRule(
            id: "python.eggs",
            family: "Python",
            pattern: ".eggs",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["CACHEDIR.TAG"],
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.egg-info",
            family: "Python",
            pattern: "*.egg-info",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "python.ipynb-checkpoints",
            family: "Python",
            pattern: ".ipynb_checkpoints",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.python,
            siblingExtensions: ["ipynb"]
        ),
        makeRule(
            id: "python.pypackages",
            family: "Python",
            pattern: "__pypackages__",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["pyproject.toml", "pdm.lock", "Pipfile"]
        ),
        makeRule(
            id: "python.pip-cache",
            family: "Python",
            pattern: ".cache/pip",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.python
        ),
        makeRule(
            id: "swift.build",
            family: "Swift",
            pattern: ".build",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["workspace-state.json", "build.db", "repositories", "checkouts"],
            ancestorMarkers: MarkerSets.swift
        ),
        makeRule(
            id: "swift.derived-data",
            family: "Swift",
            pattern: "DerivedData",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["ModuleCache.noindex", "Index.noindex", "Logs/Build"],
            ancestorMarkers: MarkerSets.xcode
        ),
        makeRule(
            id: "swift.module-cache",
            family: "Swift",
            pattern: "ModuleCache.noindex",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.xcode
        ),
        makeRule(
            id: "swift.swiftpm",
            family: "Swift",
            pattern: ".swiftpm",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.swift
        ),
        makeRule(
            id: "swift.source-packages",
            family: "Swift",
            pattern: "SourcePackages",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["workspace-state.json"],
            ancestorMarkers: MarkerSets.xcode
        ),
        makeRule(
            id: "jvm.gradle",
            family: "JVM",
            pattern: ".gradle",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["fileHashes", "checksums", "executionHistory", "configuration-cache", "vcsMetadata"],
            ancestorMarkers: MarkerSets.gradle
        ),
        makeRule(
            id: "jvm.kotlin",
            family: "JVM",
            pattern: ".kotlin",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["sessions", "errors"],
            ancestorMarkers: MarkerSets.kotlin
        ),
        makeRule(
            id: "jvm.m2-repository",
            family: "JVM",
            pattern: ".m2/repository",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: [
                "pom.xml",
                "build.gradle",
                "build.gradle.kts",
                "settings.gradle",
                "settings.gradle.kts"
            ]
        ),
        makeRule(
            id: "build.target",
            family: "Build Systems",
            pattern: "target",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: [".rustc_info.json", "CACHEDIR.TAG", "maven-archiver"],
            ancestorMarkers: [
                "Cargo.toml",
                "Cargo.lock",
                "pom.xml",
                "build.gradle",
                "build.gradle.kts",
                "build.sbt"
            ]
        ),
        makeRule(
            id: "dotnet.obj",
            family: ".NET",
            pattern: "obj",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["project.assets.json", "*.nuget.g.props"],
            ancestorMarkers: MarkerSets.dotnet
        ),
        makeRule(
            id: "dotnet.bin",
            family: ".NET",
            pattern: "bin",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["Debug", "Release"],
            ancestorMarkers: MarkerSets.dotnet
        ),
        makeRule(
            id: "dotnet.packages",
            family: ".NET",
            pattern: "packages",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["repositories.config"],
            ancestorMarkers: MarkerSets.dotnet
        ),
        makeRule(
            id: "dotnet.vs",
            family: ".NET",
            pattern: ".vs",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.dotnet
        ),
        makeRule(
            id: "dotnet.test-results",
            family: ".NET",
            pattern: "TestResults",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["*.trx"],
            ancestorMarkers: MarkerSets.dotnet
        ),
        makeRule(
            id: "dotnet.nuget",
            family: ".NET",
            pattern: ".nuget",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.dotnet
        ),
        makeRule(
            id: "cpp.cmake-files",
            family: "C/C++",
            pattern: "CMakeFiles",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: [
                "CMakeDirectoryInformation.cmake",
                "cmake.check_cache",
                "Makefile.cmake"
            ],
            ancestorMarkers: MarkerSets.cmake
        ),
        makeRule(
            id: "cpp.cmake-build",
            family: "C/C++",
            pattern: "cmake-build-*",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["CMakeCache.txt", "CMakeFiles"],
            ancestorMarkers: MarkerSets.cmake
        ),
        makeRule(
            id: "cpp.clangd-cache",
            family: "C/C++",
            pattern: ".cache/clangd",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: [
                "compile_commands.json",
                "CMakeLists.txt",
                "Makefile",
                "meson.build",
                ".clangd",
                ".clang-tidy"
            ]
        ),
        makeRule(
            id: "cpp.ccache",
            family: "C/C++",
            pattern: ".cache/ccache",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: [
                "CMakeLists.txt",
                "Makefile",
                "meson.build",
                "compile_commands.json"
            ]
        ),
        makeRule(
            id: "rust.vendor",
            family: "Rust",
            pattern: "vendor",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.rust
        ),
        makeRule(
            id: "go.build-cache",
            family: "Go",
            pattern: ".cache/go-build",
            enabledByDefault: true,
            requiresConfirmation: false,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.go
        ),
        makeRule(
            id: "go.vendor",
            family: "Go",
            pattern: "vendor",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["modules.txt"],
            ancestorMarkers: MarkerSets.go
        ),
        makeRule(
            id: "go.bin",
            family: "Go",
            pattern: "bin",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.go
        ),
        makeRule(
            id: "ruby.vendor-bundle",
            family: "Ruby",
            pattern: "vendor/bundle",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["specifications", "gems"],
            ancestorMarkers: MarkerSets.ruby
        ),
        makeRule(
            id: "ruby.vendor-cache",
            family: "Ruby",
            pattern: "vendor/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.ruby
        ),
        makeRule(
            id: "ruby.sass-cache",
            family: "Ruby",
            pattern: ".sass-cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.ruby
        ),
        makeRule(
            id: "ruby.tmp-cache",
            family: "Ruby",
            pattern: "tmp/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.rails
        ),
        makeRule(
            id: "ruby.public-assets",
            family: "Ruby",
            pattern: "public/assets",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.rails
        ),
        makeRule(
            id: "php.vendor",
            family: "PHP",
            pattern: "vendor",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["autoload.php", "composer/installed.json"],
            ancestorMarkers: MarkerSets.php
        ),
        makeRule(
            id: "php.phpunit-cache",
            family: "PHP",
            pattern: ".phpunit.cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["phpunit.xml", "phpunit.xml.dist", "composer.json"]
        ),
        makeRule(
            id: "php.laravel-bootstrap-cache",
            family: "PHP",
            pattern: "bootstrap/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["artisan"]
        ),
        makeRule(
            id: "php.laravel-framework-cache",
            family: "PHP",
            pattern: "storage/framework/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["artisan"]
        ),
        makeRule(
            id: "php.laravel-framework-views",
            family: "PHP",
            pattern: "storage/framework/views",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: ["artisan"]
        ),
        makeRule(
            id: "php.symfony-cache",
            family: "PHP",
            pattern: "var/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.symfony
        ),
        makeRule(
            id: "flutter.dart-tool",
            family: "Flutter",
            pattern: ".dart_tool",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["package_config.json", "version", "package_graph.json"],
            ancestorMarkers: MarkerSets.flutter
        ),
        makeRule(
            id: "flutter.pub-cache",
            family: "Flutter",
            pattern: ".pub-cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.flutter
        ),
        makeRule(
            id: "flutter.ios-pods",
            family: "Flutter",
            pattern: "ios/Pods",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["Manifest.lock"],
            ancestorMarkers: MarkerSets.pods
        ),
        makeRule(
            id: "unity.library",
            family: "Unity",
            pattern: "Library",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["ArtifactDB", "SourceAssetDB", "ScriptAssemblies"],
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "unity.temp",
            family: "Unity",
            pattern: "Temp",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "unity.logs",
            family: "Unity",
            pattern: "Logs",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "unity.user-settings",
            family: "Unity",
            pattern: "UserSettings",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "unity.memory-captures",
            family: "Unity",
            pattern: "MemoryCaptures",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "unity.build",
            family: "Unity",
            pattern: "Build",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "unity.builds",
            family: "Unity",
            pattern: "Builds",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.unity
        ),
        makeRule(
            id: "frontend.next",
            family: "Frontend",
            pattern: ".next",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: [
                "BUILD_ID",
                "build-manifest.json",
                "routes-manifest.json",
                "cache",
                "server"
            ],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.nuxt",
            family: "Frontend",
            pattern: ".nuxt",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["tsconfig.json", "components.d.ts", "imports.d.ts"],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.svelte-kit",
            family: "Frontend",
            pattern: ".svelte-kit",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["generated", "tsconfig.json"],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.astro",
            family: "Frontend",
            pattern: ".astro",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["content-assets.mjs", "types.d.ts"],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.angular-cache",
            family: "Frontend",
            pattern: ".angular/cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node + ["angular.json"]
        ),
        makeRule(
            id: "frontend.turbo",
            family: "Frontend",
            pattern: ".turbo",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["cache"],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.parcel-cache",
            family: "Frontend",
            pattern: ".parcel-cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.vite",
            family: "Frontend",
            pattern: ".vite",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["deps"],
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.output",
            family: "Frontend",
            pattern: ".output",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.storybook-static",
            family: "Frontend",
            pattern: "storybook-static",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node + [".storybook"]
        ),
        makeRule(
            id: "frontend.playwright-report",
            family: "Frontend",
            pattern: "playwright-report",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.test-results",
            family: "Frontend",
            pattern: "test-results",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "frontend.nyc-output",
            family: "Frontend",
            pattern: ".nyc_output",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.node
        ),
        makeRule(
            id: "ai.huggingface-cache",
            family: "AI/ML",
            pattern: ".cache/huggingface",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["hub", "transformers", "datasets"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.torch-cache",
            family: "AI/ML",
            pattern: ".cache/torch",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.torch-extensions",
            family: "AI/ML",
            pattern: ".cache/torch_extensions",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.huggingface",
            family: "AI/ML",
            pattern: "huggingface",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["hub", "transformers", "datasets"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.mlruns",
            family: "AI/ML",
            pattern: "mlruns",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["meta.yaml", "0"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.wandb",
            family: "AI/ML",
            pattern: "wandb",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["latest-run", "offline-run-*"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.lightning-logs",
            family: "AI/ML",
            pattern: "lightning_logs",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["version_0", "version_*"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.checkpoints",
            family: "AI/ML",
            pattern: "checkpoints",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["*.ckpt", "*.pt", "*.pth", "*.safetensors"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.runs",
            family: "AI/ML",
            pattern: "runs",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["events.out.tfevents.*"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.saved-model",
            family: "AI/ML",
            pattern: "saved_model",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["saved_model.pb"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.outputs",
            family: "AI/ML",
            pattern: "outputs",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "ai.models",
            family: "AI/ML",
            pattern: "models",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["*.onnx", "*.gguf", "*.safetensors", "*.pt", "*.pth"],
            ancestorMarkers: MarkerSets.ai
        ),
        makeRule(
            id: "general.cache",
            family: "General",
            pattern: ".cache",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["CACHEDIR.TAG"],
            ancestorMarkers: MarkerSets.broad
        ),
        makeRule(
            id: "general.cachedir-tag",
            family: "General",
            pattern: "CACHEDIR.TAG",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory
        ),
        makeRule(
            id: "general.build",
            family: "Build Artifacts",
            pattern: "build",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            selfMarkers: ["CMakeCache.txt", "build.ninja", "project.assets.json"],
            ancestorMarkers: MarkerSets.broad
        ),
        makeRule(
            id: "general.dist",
            family: "Build Artifacts",
            pattern: "dist",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.broad
        ),
        makeRule(
            id: "general.out",
            family: "Build Artifacts",
            pattern: "out",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.broad
        ),
        makeRule(
            id: "general.coverage",
            family: "Testing",
            pattern: "coverage",
            enabledByDefault: false,
            requiresConfirmation: true,
            targetKind: .directory,
            ancestorMarkers: MarkerSets.broad
        )
    ]
}

public enum CacheRules {
    public static let all: [CacheRule] = CacheRuleCatalog.definitions.map(\.rule)

    public static var defaults: Set<String> {
        Set(all.lazy.filter(\.enabledByDefault).map(\.id))
    }

    public static var recommended: Set<String> {
        defaults
    }

    public static var enhanced: Set<String> {
        recommended.union([
            "node.npm-cache-folder",
            "node.npm-directory",
            "node.pnpm-store",
            "node.yarn-cache",
            "node.bower-components",
            "python.hypothesis-cache",
            "python.tox",
            "python.nox",
            "python.virtualenv",
            "python.venv",
            "python.eggs",
            "python.egg-info",
            "python.ipynb-checkpoints",
            "python.pypackages",
            "swift.build",
            "swift.derived-data",
            "swift.swiftpm",
            "swift.source-packages",
            "jvm.gradle",
            "jvm.kotlin",
            "jvm.m2-repository",
            "build.target",
            "dotnet.obj",
            "dotnet.vs",
            "dotnet.test-results",
            "dotnet.nuget",
            "cpp.cmake-files",
            "cpp.cmake-build",
            "rust.vendor",
            "go.vendor",
            "ruby.vendor-bundle",
            "ruby.vendor-cache",
            "ruby.sass-cache",
            "ruby.tmp-cache",
            "ruby.public-assets",
            "php.vendor",
            "php.phpunit-cache",
            "php.laravel-bootstrap-cache",
            "php.laravel-framework-cache",
            "php.laravel-framework-views",
            "php.symfony-cache",
            "flutter.dart-tool",
            "flutter.pub-cache",
            "flutter.ios-pods",
            "unity.library",
            "unity.temp",
            "unity.logs",
            "unity.memory-captures",
            "unity.build",
            "unity.builds",
            "frontend.next",
            "frontend.nuxt",
            "frontend.svelte-kit",
            "frontend.astro",
            "frontend.angular-cache",
            "frontend.turbo",
            "frontend.parcel-cache",
            "frontend.vite",
            "frontend.output",
            "frontend.storybook-static",
            "frontend.playwright-report",
            "frontend.test-results",
            "frontend.nyc-output",
            "ai.huggingface-cache",
            "ai.torch-cache",
            "ai.torch-extensions",
            "ai.huggingface",
            "ai.mlruns",
            "ai.wandb",
            "ai.lightning-logs",
            "ai.checkpoints",
            "ai.saved-model"
        ])
    }

    public static var strongest: Set<String> {
        Set(all.map(\.id))
    }

    public static func preset(_ preset: CacheRulePreset) -> Set<String> {
        switch preset {
        case .recommended: return recommended
        case .enhanced: return enhanced
        case .strongest: return strongest
        }
    }
}

public enum CacheRulePreset: String, CaseIterable, Identifiable, Sendable {
    case recommended
    case enhanced
    case strongest

    public var id: String { rawValue }
}
