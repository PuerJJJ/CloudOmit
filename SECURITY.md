# Security Policy

English | [简体中文](#简体中文)

## Supported version

Security and data-safety reports are most useful for **CloudOmit 0.1.2 on macOS 14
or later** (including the current unreleased source changes described below).
Older or locally modified builds may receive no coordinated fix.

## Reporting a security or data-safety problem

Please report suspected vulnerabilities privately. Use the private vulnerability
reporting or security-contact channel shown on the [CloudOmit GitHub
repository](https://github.com/PuerJJJ/CloudOmit) when one is available. If no private channel is
published, open a minimal public issue that asks for a private contact method
without including exploit details or sensitive data.

Good reports include:

- the CloudOmit version and, if shown, build number;
- macOS version and Mac architecture;
- a concise description of the affected workflow;
- reproduction steps using synthetic folders and non-sensitive placeholder data;
- expected and actual behavior, including why it creates a security or
  data-safety risk; and
- only the sanitized evidence needed to explain the finding.

Do not include any of the following in an issue, attachment, screenshot, log
paste, or message:

- personal information, real names, email addresses, or Apple/iCloud account
  information;
- real folder names, file paths, device names, or identifiers;
- passwords, passkeys, recovery keys, API tokens, cookies, or other credentials;
- CloudOmit's `Library.json` (including persisted folder failure records),
  backups, preferences, databases, complete logs, or archive files;
- images or screen recordings that show any of the above.

Use placeholders such as `<HOME>/<redacted-folder>` and synthetic project names.
If a file cannot be made safely anonymous, describe its structure instead of
sending it. Review logs and screenshots at full resolution before sharing.

## Safe testing and scope

CloudOmit keeps a blocking first-run safety notice, public-API iCloud location
detection, and a bounded read-only search for already-excluded known caches.
Before the notice is acknowledged, the app must not start project watchers,
discovery scans, or exclusions. Discovery must never add projects or change
sync state. Current source also previews explicitly specified project-relative
folders on Rules as manual-only whole-folder targets, supports bulk selection
with one confirmation per batch, records per-folder failures persistently and
separately from the bounded 300-entry Activity history, and scopes rescans to
changed paths. Adding or previewing a specified folder must not change sync
state by itself, and removing a rule must not restore an exclusion. Current
source also uses low-allocation scanner metadata traversal with per-entry name
classification flags, filters events strictly inside already excluded rows,
adapts event-only incremental rescan spacing, keeps folder controls usable
during background read-only scans while foreground mutation busy blocks new
actions, and allows at most one queued review request whose selection is
re-resolved against current rows and revalidated before any change. These
filtering, scheduling, and queueing changes affect read-only work or ordering;
they never bypass containment, confirmation, or safety checks. The synthetic
preview renderer is compiled only in Debug builds and must not use real project
or account data.

Test only with data you own or are explicitly authorized to use, ideally in a
disposable local test account and synthetic iCloud content. Do not:

- access another person's account, device, files, or data;
- test against an important production iCloud library, a shared folder, or a
  repository whose history you cannot lose (a disposable synthetic project
  containing `.git` is useful for checking that metadata is never excluded);
- use social engineering, denial of service, credential attacks, or destructive
  payloads;
- disable Gatekeeper, System Integrity Protection, or another macOS protection,
  or strip quarantine metadata to launch an ad hoc build;
- retain, exfiltrate, or publish data encountered beyond what is strictly
  needed to demonstrate the issue.

Before first launching a downloaded build, verify the artifact's SHA-256 digest
against `SHA256SUMS.txt` from the same release. If macOS blocks the app, use
only the system Gatekeeper flow (**System Settings > Privacy & Security > Open
Anyway** after attempting to open it). Never disable Gatekeeper or System
Integrity Protection, remove quarantine metadata, or run an unverified build.

Stop testing if sensitive data, account access, or an unexpected destructive
effect appears. Preserve only minimal sanitized evidence and report privately.

CloudOmit is expected to use public macOS/Foundation interfaces (URL resource
values, public `Progress` subscription/observation APIs, and documented local
filesystem APIs), not edit private iCloud databases. Its public `cloudomit`
review entry point, Finder Sync, and Services actions must remain review-only
and must not change a folder without project containment, confirmation in the
main app, and safety checks. Rule candidates must match an enabled built-in or
custom rule as documented; an explicitly chosen subfolder inside a registered
project may be handled only as a manual whole-folder specified folder, with the
whole-folder warning and confirmation. Specified folders are never eligible for
automatic handling, and removing a specified rule or project must not restore
an existing exclusion.

An exclusion removing a cloud copy or another device's copy is a documented
consequence of the feature, as are the manual/automatic distinctions, local
backup limits, and restore limits described in [docs/Guide.md](docs/Guide.md).
Manual confirmation may exclude an active, fully downloaded iCloud folder when
a cloud copy already exists; both manual and automatic exclusion must refuse an
unsynced or unknown-sharing target, and automatic handling must also refuse an
uploaded or unknown-upload state or other unclear required state. Manual
verification also covers the whole tree of a specified folder: protected names
inside an active specified folder are reported as a preflight failure, and the
write transaction still refuses packages, unsupported links, hard links,
dataless/shared/conflicted content, or other unsafe entries. Bulk selection
must confirm only selected, same-direction, outermost targets; specified folders
must not be mixed with cache rows in one confirmation, and each folder still
runs the full checks separately. Persisted failure state is separate from
bounded Activity history; clearing Activity keeps failures and backups. A
report is still in scope if CloudOmit:

- performs an unrequested change or changes an arbitrary non-matching folder
  except as a manually confirmed specified folder;
- bypasses manual confirmation, a persistent restore exception, project
  containment, separate specified-folder confirmation, or the single
  same-direction confirmation boundary for a bulk action;
- applies a stale queued review selection without re-resolving current state,
  uses cached excluded/tracked path filtering or adaptive rescan backoff to
  suppress a required scan, or otherwise skips safety revalidation after a
  background scan;
- treats a project root, `.git`, protected secrets, bundle packages,
  unsupported links, shared/unknown-sharing content, conflicts, incomplete
  downloads, or unsynced/unknown state as an eligible target contrary to these
  boundaries, including inside a specified folder;
- runs automatic handling for a custom pattern or specified folder, without a
  completed baseline, or outside an opted-in scope;
- revives, clears, or migrates failure state in a way that hides an unresolved
  failure or changes recorded exclusions/exceptions without confirmation; or
- exposes data (including persisted folder failure paths/messages) or creates a
  backup outside the documented local verified boundary.

The ad hoc signature and lack of notarization are disclosed distribution
properties, not by themselves a vulnerability; a signature, integrity, or
update defect is in scope.

## Disclosure and data handling

Do not publish details that could help someone damage another user's data
before a fix is available and coordinated. Do not upload real user data,
credentials, or CloudOmit support directories to demonstrate a finding.
Maintainers should reproduce reports with synthetic data and share only
sanitized technical details.

---

## 简体中文

## 支持的版本

与安全和数据安全有关的报告，最适用于 **macOS 14 或更高版本上的 CloudOmit
0.1.2**（包括下文所述的当前未发布源码改动）。较旧版本或本地修改版本可能获得
协同修复，但优先报告当前版本。

## 报告安全或数据安全问题

请私下报告疑似漏洞。如果 [CloudOmit GitHub 仓库](https://github.com/PuerJJJ/CloudOmit) 提供私密
漏洞报告或安全联系渠道，请优先使用该渠道。如果项目没有公布私密渠道，请只提交一条
最小化的公开问题，请求提供私下联系方式；不要在该问题中公开利用细节或敏感数据。

一份有用的报告应包括：

- CloudOmit 版本，以及界面显示的构建号（如有）；
- macOS 版本和 Mac 处理器架构；
- 受影响工作流程的简明说明；
- 使用合成文件夹和非敏感占位数据编写的复现步骤；
- 预期行为与实际行为，以及它为何构成安全或数据安全风险；
- 仅为解释问题所必需的、已脱敏的证据。

不要在问题、附件、截图、日志粘贴或消息中包含以下内容：

- 个人信息、真实姓名、电子邮箱地址或 Apple/iCloud 账号信息；
- 真实文件夹名称、文件路径、设备名称或标识符；
- 密码、通行密钥、恢复密钥、API 令牌、Cookie 或其他凭据；
- CloudOmit 的 `Library.json`（包括持久化的逐目录失败记录）、备份、偏好设置、
  数据库、完整日志或归档文件；
- 显示上述任何内容的图片或屏幕录像。

请使用 `<HOME>/<redacted-folder>` 一类占位符和合成项目名称。如果某个文件无法安全
匿名化，请描述其结构，而不要发送文件。分享前请以原始分辨率检查日志和截图。

## 安全测试与范围

CloudOmit 保留阻塞式首次启动安全提示、公开 API 的 iCloud 位置检测和有上限的
只读已有排除缓存检查。确认前不得启动项目监控、发现扫描或排除；发现结果不得
自动登记项目或更改同步状态。当前源码还会在规则页把显式指定的项目内相对路径
预览为仅手动处理的整目录目标，支持每批一次确认的批量选择，将逐目录失败记录
单独于最多 300 条活动记录持久化，并把重扫限定到变更范围。添加或预览指定目录
本身不得更改同步状态，移除规则也不得恢复已有排除。当前源码还使用低开销的目录
描述符元数据遍历与逐条目名称分类标志，过滤已排除行内部事件，按事件自适应调整
增量扫描间隔，在后台只读扫描时保持目录操作可用而前台变更忙碌时阻止新操作，并
最多排队一个复核请求且恢复时按当前行重新解析、重新校验后再更改。这些过滤、
调度与排队改动只影响只读工作或执行顺序，绝不绕过路径包含、确认或安全检查。
合成预览渲染器仅在 Debug 构建中编译，且不得使用真实项目或账号数据。

只测试你拥有或明确获准使用的数据，最好使用可丢弃的本地测试账号和合成的 iCloud
内容。不要：

- 访问他人的账号、设备、文件或数据；
- 在重要的生产 iCloud 资料库、共享文件夹或无法承受历史丢失的代码仓库上测试（可丢弃
  的、包含 `.git` 的合成项目适合用来验证元数据绝不会被排除）；
- 使用社会工程、拒绝服务、凭据攻击或破坏性载荷；
- 关闭 Gatekeeper、系统完整性保护或其他 macOS 保护，或移除隔离属性来启动
  ad hoc 构建；
- 保留、外传或公开除证明问题所必需范围之外的任何数据。

首次启动下载的构建前，请将文件的 SHA-256 摘要与同一版本发布的
`SHA256SUMS.txt` 比较。如果 macOS 阻止应用，只能使用系统 Gatekeeper 流程：先尝试
打开，再到 **系统设置 > 隐私与安全性 > 仍要打开** 中允许。绝不要关闭 Gatekeeper 或
系统完整性保护、移除隔离属性，或运行未经校验的构建。

如果发现敏感数据、账号访问权限或意料之外的破坏性影响，请立即停止测试。只保留最少
的脱敏证据，并通过私密渠道报告。

CloudOmit 应使用公开的 macOS/Foundation 接口（URL 资源值、公开 `Progress` 订阅与
观察 API 以及有文档的本机文件系统 API），而不是编辑 iCloud 私有数据库。其公开的
`cloudomit` 复查入口、Finder Sync 和 Services 操作必须保持“只打开复查”：只有同时
满足项目归属、主应用内人工确认和安全检查后才能更改文件夹。规则候选项必须按文档
匹配已启用的内置或自定义规则；已登记项目内显式选择的子目录只能作为手动整目录
“指定目录”处理，并须给出整目录警告和确认。指定目录绝不符合自动处理条件，移除
指定规则或项目也不得恢复已有排除。

排除操作可能移除云端副本或其他设备上的副本，这是功能已记录在案的后果；手动与自动处理
的区别、本地备份限制和恢复限制见 [docs/Guide.zh-CN.md](docs/Guide.zh-CN.md)。手动
确认可以在云端副本已经存在时排除处于活跃、已完整下载状态的 iCloud 目录；手动和自动
排除都必须拒绝未同步或共享状态未知的目标，自动处理还必须拒绝已上传或上传状态未知、
或其他必要状态不明确的目标。手动校验还覆盖指定目录的整棵树：活跃指定目录内的受保护
名称会记为预检失败，写入事务仍会拒绝应用包、不支持的链接、硬链接、未下载/共享/
冲突内容或其他不安全条目。批量选择只能确认已选中、同方向的最外层目标；指定目录
不能与缓存目录混合确认，每个目录仍分别执行完整检查。持久失败状态独立于有上限的
活动记录；清空活动会保留失败记录和备份。如果 CloudOmit 出现以下行为，仍属于应报告
的安全问题：

- 执行未经请求的更改，或把不符合规则的目录当作普通缓存更改（手动确认的指定目录除外）；
- 绕过人工确认、持久恢复例外、项目归属边界、指定目录单独确认，或批量操作的同方向
  单次确认边界；
- 直接套用过时的排队复核选择而不按当前状态重新解析，利用缓存的已排除/已跟踪路径
  过滤或自适应重扫退避压制所需扫描，或以其他方式在后台扫描后跳过安全复检；
- 把项目根目录、`.git`、受保护密钥、应用包、不支持的链接、共享或共享状态未知内容、
  未解决冲突、未完整下载的内容，或未同步/未知状态当作符合条件的目标（包括在指定
  目录内部）；
- 对自定义模式或指定目录、未完成基线的项目或未主动开启的范围执行自动处理；
- 以隐藏未解决失败的方式恢复、清除或迁移失败状态，或未经确认改变已记录的排除/例外；或
- 在已记录的本地校验边界之外创建备份，或意外暴露数据（包括持久化的失败路径和消息）。

ad hoc 签名和未经公证是已披露的发行性质，本身不构成漏洞；签名、完整性或更新机制方面
的缺陷属于报告范围。

## 披露与数据处理

在修复可用并完成协调之前，不要公开可能帮助他人破坏其他用户数据的细节。不要为了
证明问题而上传真实用户数据、凭据或 CloudOmit 支持目录。维护者应使用合成数据复现
报告，并只共享经过脱敏的技术细节。
