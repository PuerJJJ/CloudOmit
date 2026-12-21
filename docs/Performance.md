# Performance / 性能

## Scope / 测试范围

This benchmark validates a real 100,000-file scan using only a fully synthetic, non-iCloud temporary project created on the local Mac. It does not read any real user project or iCloud content.

本基准仅在 Mac 本地一个完全合成、非 iCloud 的临时项目中验证真实的 100,000 文件扫描。它不会读取任何真实用户项目或 iCloud 内容。

- Fixture / 测试数据：`200` synthetic projects, each with an adjacent `package.json` and `node_modules/synthetic-package/cache/`; each cache directory contains `10` shards × `50` files, totaling `100,000` cache files at `1` logical byte each (`100,000` bytes).
- 测试数据：`200` 个合成项目，每个项目旁边都有 `package.json` 与 `node_modules/synthetic-package/cache/`；每个缓存目录包含 `10` 个分片 × `50` 个文件，共 `100,000` 个缓存文件，每个文件 `1` 个逻辑字节，合计 `100,000` 字节。
- Ordinary data / 普通数据：`650` unrelated regular files totaling `24,150` bytes (`package.json`, source text, project notes, and documentation).
- 普通数据：`650` 个无关普通文件，共 `24,150` 字节（`package.json`、源码文本、项目笔记和文档）。
- Scan configuration / 扫描配置：`CacheScanner.scan(root:enabled:custom:under:)`, `enabled: CacheRules.defaults`, `custom: []`.
- 扫描配置：`CacheScanner.scan(root:enabled:custom:under:)`、`enabled: CacheRules.defaults`、`custom: []`。
- Incremental definition / 增量定义：a second scan restricted with `under:` to one project (`project-100`), not a persistent index or changed-file journal.
- 增量定义：第二次扫描通过 `under:` 限定到一个项目（`project-100`），并非持久化索引或变更文件日志。
- Integrity checks / 完整性断言：expected hit count, total file count, total logical byte count, unique hit paths, root containment, incremental scope, and post-run cleanup.
- 完整性断言：预期命中数、总文件数、总逻辑字节数、命中路径唯一性、根目录约束、增量扫描范围以及运行结束后的清理。

## Method / 测试方法

Run / 运行命令：

```bash
./Scripts/benchmark.sh
```

`Scripts/benchmark.sh` compiles `Sources/Core/Rules.swift`, `Sources/Core/Scanner.swift`, and `Benchmarks/Scan.swift` with `swiftc -O -swift-version 5` to `build/CloudOmitBenchmark`, then runs it once. The fixture is created under `FileManager.default.temporaryDirectory` with a UUID suffix after explicitly rejecting `Library/Mobile Documents` and `Library/CloudStorage`. A `defer` cleanup block removes only that uniquely named test directory, and the run verifies that the directory is gone.

`Scripts/benchmark.sh` 使用 `swiftc -O -swift-version 5` 将 `Sources/Core/Rules.swift`、`Sources/Core/Scanner.swift` 和 `Benchmarks/Scan.swift` 编译为 `build/CloudOmitBenchmark`，随后只运行一次。测试数据在明确拒绝 `Library/Mobile Documents` 与 `Library/CloudStorage` 后，创建于带 UUID 后缀的 `FileManager.default.temporaryDirectory` 下。`defer` 清理块只删除这个唯一命名的测试目录，运行结束时还会验证目录已不存在。

The full scan ran first, followed sequentially by the one-project incremental scan. Both use a monotonic clock. The fixture generator, compiler time, and cleanup time are excluded from the reported scan elapsed times.

In 0.1.1, directory traversal uses local `lstat` metadata instead of asking Foundation to prefetch URL resource keys for every entry. This avoids one FileProvider attribute round trip per file. iCloud sync state is read separately only for actual candidates and safety checks. On iCloud-backed folders, that difference is much larger than the synthetic local timing below.

完整扫描先执行，随后顺序执行单项目增量扫描，两者都使用单调时钟计时。测试数据生成、编译时间和清理时间均不计入报告的扫描耗时。

## Environment / 测试环境

- Date / 日期：`2026-12-18 14:52 CST`
- Machine / 机器：Apple M1 Pro, `16 GiB` memory / 内存
- OS / 操作系统：macOS `27.3` (`26C62`), local APFS temporary volume / 本地 APFS 临时卷
- Compiler / 编译器：Apple Swift `6.4.4` (`swiftlang-6.4.4.3.6`), invoked in Swift 5 language mode / 以 Swift 5 语言模式调用

## Measured result / 实测结果

| Metric / 指标 | Full scan / 完整扫描 | Incremental scan / 增量扫描 |
| --- | ---: | ---: |
| Scope / 范围 | Entire synthetic root / 整个合成根目录 | One project (`project-100`) / 单个项目 |
| Cache hits / 缓存命中 | 200 | 1 |
| Scanned files / 扫描文件数 | 100,000 | 500 |
| Scanned logical bytes / 扫描逻辑字节数 | 100,000 | 500 |
| Elapsed / 耗时 | 1,606.989 ms | 7.024 ms |

Measured elapsed-time speedup for the scoped incremental scan: **228.79×**. The run reported `cleanup_verified=true`.

实测限定范围的增量扫描耗时加速比为 **228.79×**。运行报告 `cleanup_verified=true`。

For comparison, the 0.1.0 run on this machine measured `10,658.779 ms` for the full scan and `52.462 ms` for the incremental scan. The 0.1.1 metadata-only traversal reduced those samples to `1,606.989 ms` and `7.024 ms` respectively. A separate read-only discovery sample on this Mac inspected `115,732` directory entries across three active iCloud locations in `11.868 s` and found `8` already-excluded cache folders. These are single warm samples, not guarantees for every folder or network condition.

作为对比，0.1.0 在同一台机器上的完整扫描为 `10,658.779 ms`，增量扫描为 `52.462 ms`；0.1.1 改为本地元数据遍历后分别降到 `1,606.989 ms` 和 `7.024 ms`。另一次只读发现采样在本机三个活跃 iCloud 位置上检查了 `115,732` 个目录项，用时 `11.868 s`，找到 `8` 个已排除缓存目录。这些均是单次热缓存采样，不保证所有目录或网络条件都一致。

## Current unreleased sample / 当前未发布分支采样

On 2026-12-21, the same synthetic workload and release compiler mode above were used on the same local machine. The earlier optimization checkpoint compared the pre-optimization checkout with the then-current optimized source once each. A separate later paired repeated warm comparison then ran the previous comparison source and the final source seven times each with the same synthetic harness. Fixture creation, compilation and cleanup times are excluded. The final source still passed 76/76 XCTest cases, and no tagged release is implied.

2026-12-21 在同一台本地机器、相同合成测试数据和优化编译模式下，本轮先对优化前源码与当时的优化后源码各采样一次；随后另做一次配对重复热缓存对比，用同一合成测试程序分别运行前一轮对比源码与最终源码各 7 次。生成数据、编译和清理时间不计入表内；最终源码仍通过 76 项 XCTest，且不代表已发布标签。

Earlier single-sample checkpoint / 较早的单次采样检查点：

| Revision / 版本 | Full scan / 完整扫描 | Incremental scan / 增量扫描 |
| --- | ---: | ---: |
| Before this optimization pass / 本轮优化前 | 1,129.266 ms | 5.741 ms |
| Earlier optimized checkpoint / 较早优化检查点 | 552.067 ms | 2.520 ms |

Both runs returned the same expected hit and file counts, and `cleanup_verified=true`. This earlier 552.067 ms / 2.520 ms checkpoint was a pair of single warm samples from separate processes, not repeated-run statistics or a memory-retention guarantee.

两次运行均返回预期的命中数与文件数，并报告 `cleanup_verified=true`。较早的 552.067 ms / 2.520 ms 检查点是两个独立进程各一次的热缓存样本，并非重复运行统计，也不构成内存占用保证。

### Paired repeated warm comparison / 配对重复热缓存对比

| Source / 源码 | Full scan samples (ms) / 完整扫描样本 | Full median / 完整扫描中位数 | Incremental median / 增量扫描中位数 |
| --- | --- | ---: | ---: |
| Previous comparison source / 前一轮对比源码 | 725.974, 434.479, 446.628, 444.723, 499.150, 486.668, 458.358 | 446.628 ms | 1.814 ms |
| Final source / 最终源码 | 447.487, 406.740, 405.259, 428.150, 400.987, 398.645, 409.488 | 406.740 ms | 1.733 ms |

Each condition used 7 repeated warm runs on the same synthetic harness, which performs the same count, uniqueness, containment, scope and cleanup assertions described above. Two final default single-run measurements varied: `590.323 ms` / `2.813 ms` and `454.877 ms` / `2.056 ms` (full / incremental). Repeats are warm, and the spread illustrates single-run variability. These are observed samples from a single machine, not a statistical guarantee, a tagged release, or a memory-retention claim.

两种条件均在同一合成测试程序上重复运行 7 次热缓存样本，该程序仍执行上述数量、唯一性、路径约束、范围与清理断言。最终源码两次默认单次运行的完整/增量结果为 `590.323 ms` / `2.813 ms` 和 `454.877 ms` / `2.056 ms`；重复运行均为热缓存，两次差异也说明单次值会有波动。这些都只是单台机器上的观测样本，不是统计意义上的保证，不代表已发布标签，也不构成内存占用保证。

## Limits / 测试局限

- These are observed samples on one machine, not a statistical performance guarantee or a tagged release result. The earlier checkpoint is one sequential sample per revision; the paired comparison is seven warm runs per condition. Filesystem metadata was already warm from fixture creation, and the full scan preceded the incremental scan.
- 这些只是单台机器上的观测样本，不是统计意义上的性能保证，也不代表已发布标签；较早检查点是每个版本一次顺序采样，配对对比是每种条件 7 次热缓存运行。测试数据刚创建，且完整扫描先于增量扫描，文件系统元数据处于热状态。
- The incremental comparison measures `under:` subtree pruning only. `CacheScanner.scan` is stateless, so this does not measure a persistent index, change journal, or incremental re-scan after edits.
- 增量对比只衡量 `under:` 的子树裁剪。`CacheScanner.scan` 是无状态扫描，因此没有衡量持久化索引、变更日志或编辑后的增量重扫。
- The 100,000 files are 1 logical byte each in a regular directory tree. Real caches contain larger files, deep package trees, symlinks, aliases, cloud placeholders, permission failures, and concurrent changes; those conditions and allocated disk usage are not represented here.
- 这 100,000 个文件位于规则目录树中且每个仅 1 个逻辑字节。真实缓存包含更大文件、更深的依赖树、符号链接、别名、云占位文件、权限错误和并发变化；本测试没有覆盖这些情况，也不衡量实际占用磁盘空间。
- Scanner correctness beyond the asserted count, byte total, uniqueness, containment, scope, and cleanup checks is covered by separate tests, not by this benchmark.
- 除断言的数量、字节总数、唯一性、路径约束、范围和清理外，扫描器正确性由其他测试覆盖，而不是由本基准覆盖。
