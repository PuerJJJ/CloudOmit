import SwiftUI
import CloudOmitCore

struct AddProjectPrompt: View {
    @ObservedObject var workspace: Workspace
    var body: some View {
        ContentUnavailableView {
            Label(tr("Choose a project", "添加你的第一个项目"), systemImage: "folder.badge.plus")
        } description: {
            Text(tr("Select a project folder inside iCloud Drive. It will be scanned without changing any files.", "选择 iCloud 云盘中的项目文件夹，仅扫描，不会改动文件。"))
        } actions: {
            VStack(spacing: 12) {
                Button(tr("Add project…", "添加项目…")) { workspace.addProject() }
                    .buttonStyle(.borderedProminent).disabled(workspace.locked || workspace.busy)
                if !workspace.iCloudLocations.isEmpty {
                    Text(tr("Detected on this Mac:", "已自动识别的位置："))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    DetectedLocationButtons(workspace: workspace)
                }
            }
        }
    }
}

struct ProjectList: View {
    @ObservedObject var workspace: Workspace

    var body: some View {
        if workspace.library.projects.isEmpty { AddProjectPrompt(workspace: workspace) }
        else {
            List {
                Section {
                    ForEach(workspace.library.projects) { project in
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                Image(systemName: "folder.fill").font(.title).foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(project.url.lastPathComponent).font(.headline)
                                    Text(project.url.path).lineLimit(1).truncationMode(.middle).help(project.url.path).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button { NSWorkspace.shared.activateFileViewerSelecting([project.url]) } label: {
                                    Image(systemName: "magnifyingglass")
                                }.help(tr("Show in Finder", "在访达中显示"))
                                Button(role: .destructive) { workspace.remove(project) } label: { Image(systemName: "minus.circle") }
                                    .disabled(workspace.busy || workspace.locked).help(tr("Stop watching", "停止监控"))
                            }
                            HStack {
                                Toggle(tr("Auto-exclude new caches", "自动排除新建缓存"), isOn: Binding(get: { project.automatic }, set: { _ in workspace.toggleAutomatic(project) }))
                                    .toggleStyle(.switch).controlSize(.small).disabled(workspace.busy || workspace.locked)
                                Spacer()
                                Button(tr("Review folders", "查看目录")) {
                                    workspace.projectID = project.id
                                    workspace.folderScope = project.id
                                    workspace.page = .exclusions
                                }
                                let ruleCount = project.rules.count + project.custom.count + (project.specifiedFolders?.count ?? 0)
                                Button(tr("Rules", "管理规则") + " (\(ruleCount))") {
                                    workspace.projectID = project.id
                                    workspace.page = .rules
                                }
                            }
                        }.padding(.vertical, 12)
                    }
                } footer: {
                    Text(tr("Removing a project stops monitoring. It does not reverse previous exclusions.", "移除项目只停止监控，不会自动恢复已排除目录。"))
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .panelSurface(cornerRadius: 18)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
    }
}

struct FolderList: View {
    @ObservedObject var workspace: Workspace
    private enum Status: Hashable { case review, excluded, exceptions, failed }
    private enum Category: Hashable {
        case all, exact, custom, rule(String)
    }
    private struct StatusCounts {
        var review = 0
        var excluded = 0
        var exceptions = 0
        var failures = 0
    }
    private struct FailureRow: Identifiable {
        let path: String
        let failure: FolderFailure
        var id: String { path }
    }
    private struct ReasonGroup: Identifiable {
        let reason: String
        let count: Int
        var id: String { reason }
    }
    private struct FilterModel {
        let counts: StatusCounts
        let patterns: [String]
        let failures: [FailureRow]
        let visibleFailures: [FailureRow]
        let visibleRows: [FolderRecord]
        let total: Int
        let reasons: [ReasonGroup]
    }

    private static let builtIns = Set(CacheRules.all.map(\.pattern))
    @State private var filter = Status.review
    @State private var failureReason: String?
    @State private var category = Category.all
    @State private var query = ""
    @State private var selection = Set<String>()

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var hasActiveFilters: Bool {
        !searchText.isEmpty || category != .all || (filter == .failed && failureReason != nil)
    }

    private func matchesCategory(_ rule: String) -> Bool {
        switch category {
        case .all: return true
        case .exact: return rule.hasPrefix("/")
        case .custom: return !rule.hasPrefix("/") && !Self.builtIns.contains(rule)
        case .rule(let pattern): return rule == pattern
        }
    }

    private func matches(path: String, rule: String, search: String, failure: @autoclosure () -> String? = nil) -> Bool {
        guard matchesCategory(rule) else { return false }
        guard !search.isEmpty else { return true }
        if path.localizedCaseInsensitiveContains(search) || rule.localizedCaseInsensitiveContains(search) { return true }
        return failure()?.localizedCaseInsensitiveContains(search) == true
    }

    private func makeModel() -> FilterModel {
        let scope = workspace.folderScope
        let search = searchText
        var counts = StatusCounts()
        var visibleRows: [FolderRecord] = []
        for row in workspace.rows {
            guard scope == nil || scope == row.projectID else { continue }
            let exempt = workspace.project(row.projectID)?.exempts(row.key) == true
            let inCurrentStatus: Bool
            if row.excluded {
                counts.excluded += 1
                inCurrentStatus = filter == .excluded
            } else if exempt {
                counts.exceptions += 1
                inCurrentStatus = filter == .exceptions
            } else {
                counts.review += 1
                inCurrentStatus = filter == .review
            }
            guard inCurrentStatus, filter != .failed, matchesCategory(row.rule) else { continue }
            if search.isEmpty || matches(path: row.id, rule: row.rule, search: search, failure: workspace.library.failure(for: row)?.message) {
                visibleRows.append(row)
            }
        }

        var failures: [FailureRow] = []
        for (path, failure) in workspace.library.folderFailures {
            guard scope == nil || scope == failure.projectID else { continue }
            failures.append(FailureRow(path: path, failure: failure))
        }
        failures.sort { $0.failure.date > $1.failure.date }
        counts.failures = failures.count
        let visibleFailures: [FailureRow] = filter == .failed ? failures.filter { item in
            guard failureReason == nil || failureReason == item.failure.reason else { return false }
            let rule = workspace.row(item.path)?.rule ?? item.failure.rule ?? (item.path as NSString).lastPathComponent
            return matches(path: item.path, rule: rule, search: search, failure: item.failure.message)
        } : []

        let grouped = Dictionary(grouping: failures, by: \.failure.reason)
        let reasons = grouped.keys.sorted().map { reason in
            ReasonGroup(reason: reason, count: grouped[reason]?.count ?? 0)
        }
        let failureRules = workspace.library.folderFailures.values.map {
            $0.rule ?? ($0.key as NSString).lastPathComponent
        }
        let patterns = workspace.rowRules.union(failureRules).intersection(Self.builtIns).sorted()
        let total: Int
        switch filter {
        case .review: total = counts.review
        case .excluded: total = counts.excluded
        case .exceptions: total = counts.exceptions
        case .failed: total = counts.failures
        }
        return FilterModel(
            counts: counts,
            patterns: patterns,
            failures: failures,
            visibleFailures: visibleFailures,
            visibleRows: visibleRows,
            total: total,
            reasons: reasons
        )
    }

    var body: some View {
        if workspace.library.projects.isEmpty { AddProjectPrompt(workspace: workspace) }
        else {
            let model = makeModel()
            VStack(spacing: 0) {
                controls(model)
                if filter == .failed { reasonFilter(model) }
                Divider()
                if filter == .failed {
                    failureList(model)
                } else {
                    folderList(model)
                }
            }
            .panelSurface(cornerRadius: 18)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .onChange(of: filter) {
                selection.removeAll()
                if filter != .failed { failureReason = nil }
            }
            .onChange(of: workspace.folderScope) { selection.removeAll() }
            .onChange(of: category) { selection.removeAll() }
            .onChange(of: query) { selection.removeAll() }
        }
    }

    private func resetFilters() {
        query = ""
        category = .all
        failureReason = nil
        selection.removeAll()
    }

    private func controls(_ model: FilterModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Picker(tr("Status", "状态"), selection: $filter) {
                    statusLabel(tr("Review", "待确认"), count: model.counts.review).tag(Status.review)
                    statusLabel(tr("Excluded", "已排除"), count: model.counts.excluded).tag(Status.excluded)
                    statusLabel(tr("Exceptions", "例外"), count: model.counts.exceptions).tag(Status.exceptions)
                    statusLabel(tr("Failed", "处理失败"), count: model.counts.failures).tag(Status.failed)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 4)
                Button(tr("Exclude folder…", "排除文件夹…")) { workspace.chooseFolderForExclusion() }
                    .disabled(workspace.locked || workspace.pendingAction)
                    .help(tr("Choose one folder to exclude from iCloud Sync", "选择一个要从 iCloud 同步中排除的文件夹"))
            }
            HStack(spacing: 10) {
                Picker(tr("Project", "项目"), selection: $workspace.folderScope) {
                    Text(tr("All projects", "全部项目")).tag(nil as String?)
                    ForEach(workspace.library.projects) { project in
                        Text(project.url.lastPathComponent).tag(Optional(project.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)
                .help(tr("Limit the list to one project", "只显示某一个项目的目录"))
                Picker(tr("Folder type", "目录分类"), selection: $category) {
                    Text(tr("All types", "全部分类")).tag(Category.all)
                    Text(tr("Specific folders", "指定目录")).tag(Category.exact)
                    Text(tr("Custom rules", "自定义规则")).tag(Category.custom)
                    ForEach(model.patterns, id: \.self) { pattern in
                        Text(verbatim: pattern).tag(Category.rule(pattern))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 160)
                .help(tr("Show caches, specified folders, or one rule", "显示缓存、指定目录或某一条规则"))
                .onChange(of: model.patterns) {
                    if case .rule(let pattern) = category, !model.patterns.contains(pattern) { category = .all }
                }
                searchField
            }
            HStack(spacing: 10) {
                Text(resultSummary(model))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.middle)
                if hasActiveFilters {
                    Button(tr("Reset filters", "重置筛选")) { resetFilters() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }
            Text(statusHint)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
    }

    private func statusLabel(_ title: String, count: Int) -> some View {
        Text(verbatim: "\(title) (\(count))")
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.callout)
            TextField(tr("Search path, rule or error", "搜索路径、规则或失败原因"), text: $query)
                .textFieldStyle(.plain)
                .accessibilityLabel(Text(tr("Search folders", "搜索目录")))
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tr("Clear search", "清除搜索"))
                .accessibilityLabel(tr("Clear search", "清除搜索"))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        }
        .frame(maxWidth: .infinity)
    }

    private var statusTitle: String {
        switch filter {
        case .review: return tr("Review", "待确认")
        case .excluded: return tr("Excluded", "已排除")
        case .exceptions: return tr("Exceptions", "例外")
        case .failed: return tr("Failed", "处理失败")
        }
    }

    private func resultSummary(_ model: FilterModel) -> String {
        let shown = filter == .failed ? model.visibleFailures.count : model.visibleRows.count
        var text = tr("Showing \(shown) of \(model.total) · \(statusTitle)", "显示 \(shown) / \(model.total) 条 · \(statusTitle)")
        var parts: [String] = []
        if let scope = workspace.folderScope, let project = workspace.project(scope) {
            parts.append(project.url.lastPathComponent)
        }
        switch category {
        case .all: break
        case .exact: parts.append(tr("Specific folders", "指定目录"))
        case .custom: parts.append(tr("Custom rules", "自定义规则"))
        case .rule(let pattern): parts.append(pattern)
        }
        if !searchText.isEmpty { parts.append("“\(searchText)”") }
        if filter == .failed, let failureReason { parts.append(failureReason) }
        if !parts.isEmpty { text += " · " + parts.joined(separator: " · ") }
        return text
    }

    private var statusHint: String {
        switch filter {
        case .review:
            return tr("These folders still sync with iCloud. Select folders of one type, then confirm once. Specified folders include source files and documents and are confirmed separately.", "待确认的目录仍参与 iCloud 同步。请勾选同一类型的目录后一次确认；指定目录包含源码和文档，需单独确认。")
        case .excluded:
            return tr("Restoring rejoins current local contents with iCloud. It does not bring back older versions, and restored folders become exceptions.", "恢复同步会让当前本地内容重新加入 iCloud，不会找回历史版本；恢复后的目录会成为例外。")
        case .exceptions:
            return tr("Exception folders are exempt from automatic exclusions. You can still exclude them manually if needed.", "例外目录不会被自动排除；如有需要，仍可手动排除。")
        case .failed:
            return tr("Failed exclusions and restores stay here with their reason. Retry a row, or check again after fixing the cause.", "失败的排除或恢复会连同原因保留在此。可重试单条，或在解决原因后重新检查。")
        }
    }

    private func folderList(_ model: FilterModel) -> some View {
        let visible = model.visibleRows
        let chosen = visible.filter { selection.contains($0.id) }
        let cacheRows = visible.filter { !$0.rule.hasPrefix("/") }
        let specifiedRows = visible.filter { $0.rule.hasPrefix("/") }
        let mixedVisible = !cacheRows.isEmpty && !specifiedRows.isEmpty
        let cacheLabel = !cacheRows.isEmpty && cacheRows.allSatisfy { selection.contains($0.id) }
            ? tr("Deselect caches", "取消选择缓存")
            : tr("Select caches (\(cacheRows.count))", "选择缓存（\(cacheRows.count)）")
        let specifiedLabel = !specifiedRows.isEmpty && specifiedRows.allSatisfy { selection.contains($0.id) }
            ? tr("Deselect specified", "取消选择指定目录")
            : tr("Select specified (\(specifiedRows.count))", "选择指定目录（\(specifiedRows.count)）")
        let chosenCacheCount = chosen.filter { !$0.rule.hasPrefix("/") }.count
        let mixedSelection = chosenCacheCount > 0 && chosenCacheCount < chosen.count
        let statusHomogeneous = Set(chosen.map(\.excluded)).count <= 1
        let excluding = chosen.first.map { !$0.excluded } ?? (filter != .excluded)
        let canSubmit = !chosen.isEmpty && statusHomogeneous && !mixedSelection && !workspace.blocksFolderActions
        let selectedKinds = Set(chosen.map { $0.rule.hasPrefix("/") })
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(tr("Folder", "目录")).frame(maxWidth: .infinity, alignment: .leading)
                Text(tr("Files", "文件")).frame(width: 72, alignment: .trailing)
                Text(tr("Size", "大小")).frame(width: 98, alignment: .trailing)
                Text(tr("Action", "操作")).frame(width: 108, alignment: .trailing)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.leading, 52)
            .padding(.trailing, 20)
            .padding(.vertical, 7)
            List(selection: selectionBinding(visible)) {
                ForEach(visible) { row in
                    let specified = row.rule.hasPrefix("/")
                    let switchesKind = selectedKinds.count == 1 && !selectedKinds.contains(specified)
                    folderRow(
                        row,
                        isSelected: selection.contains(row.id),
                        switchesKind: switchesKind,
                        onToggle: { toggle(row, in: visible) }
                    )
                    .tag(row.id)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 10))
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if visible.isEmpty { emptyState(model) }
            }
            .onChange(of: visible.map(\.id)) { _, ids in
                let valid = Set(ids)
                if selection.contains(where: { !valid.contains($0) }) { selection.formIntersection(valid) }
            }
            Divider()
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selectionSummary(chosen: chosen, visible: visible, mixedSelection: mixedSelection))
                            .font(.callout.weight(.medium))
                            .foregroundStyle(mixedSelection ? Color.orange : Color.primary)
                            .monospacedDigit()
                        Text(footerNote(chosen: chosen, visible: visible, specifiedRows: specifiedRows, mixedSelection: mixedSelection))
                            .font(.caption)
                            .foregroundStyle(mixedSelection || workspace.pendingAction ? Color.orange : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if !chosen.isEmpty {
                        Button(tr("Clear selection", "清除选择")) { selection.removeAll() }
                            .buttonStyle(.link)
                            .font(.caption)
                            .disabled(workspace.blocksFolderActions)
                            .help(tr("Clear the current selection so you can choose another type", "清除当前选择，以便改选另一类目录"))
                    }
                }
                HStack(spacing: 8) {
                    if mixedVisible {
                        Button(cacheLabel) { toggleGroup(cacheRows) }
                            .disabled(workspace.blocksFolderActions)
                            .help(tr("Select only the cache rows currently visible", "只选择当前可见的缓存目录"))
                        Button(specifiedLabel) { toggleGroup(specifiedRows) }
                            .disabled(workspace.blocksFolderActions)
                            .help(tr("Select only the specified folders currently visible. They are confirmed separately and include source files and documents.", "只选择当前可见的指定目录。指定目录包含源码和文档，需单独确认。"))
                    } else {
                        let allSelected = !visible.isEmpty && visible.allSatisfy { selection.contains($0.id) }
                        let specifiedOnly = cacheRows.isEmpty && !specifiedRows.isEmpty
                        let selectLabel = allSelected
                            ? tr("Deselect all", "取消全选")
                            : (specifiedOnly
                               ? tr("Select specified (\(visible.count))", "选择指定目录（\(visible.count)）")
                               : tr("Select results (\(visible.count))", "选择当前结果（\(visible.count)）"))
                        Button(selectLabel) { toggleGroup(visible) }
                            .disabled(workspace.blocksFolderActions || visible.isEmpty)
                            .help(tr("Select only the rows currently visible", "只选择当前可见的目录"))
                    }
                    Spacer(minLength: 8)
                    Button(role: excluding ? ButtonRole.destructive : nil) {
                        submit(chosen)
                    } label: {
                        Text(primaryTitle(chosen: chosen, mixedSelection: mixedSelection, excluding: excluding))
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit)
                    .help(actionHelp(chosen: chosen, mixedSelection: mixedSelection, canSubmit: canSubmit))
                }
            }
            .padding(14)
        }
    }

    private func emptyState(_ model: FilterModel) -> some View {
        let filtered = hasActiveFilters && model.total > 0
        return ContentUnavailableView {
            Label(filtered ? tr("No matching folders", "没有匹配的目录") : emptyTitle,
                  systemImage: filtered ? "line.3.horizontal.decrease.circle" : emptySymbol)
        } description: {
            Text(filtered
                 ? tr("\(model.total) folders are in this status, but none match the current type or search.", "此状态下共有 \(model.total) 个目录，但都不符合当前分类或搜索条件。")
                 : emptyMessage)
        } actions: {
            if hasActiveFilters {
                Button(tr("Reset filters", "重置筛选")) { resetFilters() }
            }
            if workspace.folderScope != nil {
                Button(tr("Show all projects", "显示全部项目")) { workspace.folderScope = nil }
            }
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .review: return tr("Nothing to review", "没有待确认目录")
        case .excluded: return tr("No excluded folders yet", "还没有已排除的目录")
        case .exceptions: return tr("No exceptions yet", "还没有例外目录")
        case .failed: return tr("No failures", "没有失败记录")
        }
    }

    private var emptySymbol: String {
        switch filter {
        case .review, .failed: return "checkmark.circle"
        case .excluded: return "internaldrive"
        case .exceptions: return "shield.lefthalf.filled"
        }
    }

    private var emptyMessage: String {
        switch filter {
        case .review: return tr("No folders are waiting for confirmation in this scope.", "此范围内没有等待确认的目录。")
        case .excluded: return tr("Folders you exclude from iCloud Sync will be listed here.", "从 iCloud 同步中排除的目录会显示在这里。")
        case .exceptions: return tr("Folders restored from iCloud Sync will be listed here as exceptions.", "从 iCloud 同步恢复的目录会作为例外显示在这里。")
        case .failed: return tr("Failed exclusions and restores will be listed here with their reasons.", "失败的排除或恢复会连同原因显示在这里。")
        }
    }

    private func selectionSummary(chosen: [FolderRecord], visible: [FolderRecord], mixedSelection: Bool) -> String {
        if mixedSelection { return tr("Caches and specified folders are selected together", "缓存与指定目录被同时选中") }
        guard !chosen.isEmpty else {
            var parts: [String] = [tr("\(visible.count) visible", "共 \(visible.count) 个目录")]
            let caches = visible.filter { !$0.rule.hasPrefix("/") }.count
            let specified = visible.count - caches
            if caches > 0 { parts.append(tr("\(caches) caches", "\(caches) 个缓存")) }
            if specified > 0 { parts.append(tr("\(specified) specified", "\(specified) 个指定目录")) }
            return parts.joined(separator: " · ")
        }
        let allSpecified = chosen.allSatisfy { $0.rule.hasPrefix("/") }
        let totalBytes = chosen.reduce(Int64(0)) { $0 + min(Int64.max - $0, max(0, $1.bytes)) }
        let kind = allSpecified ? tr("specified folders", "指定目录") : tr("caches", "缓存")
        return tr("\(chosen.count) of \(visible.count) selected", "已选 \(chosen.count) / \(visible.count)") + " · " + kind + " · " + sizeLabel(totalBytes)
    }

    private func footerNote(chosen: [FolderRecord], visible: [FolderRecord], specifiedRows: [FolderRecord], mixedSelection: Bool) -> String {
        if workspace.pendingAction {
            return tr("Queued. The confirmation opens after the background check finishes.", "已排队，后台检查结束后会继续打开确认。")
        }
        if mixedSelection {
            return tr("Caches and specified folders can’t be confirmed together. Clear the selection, then choose one type.", "缓存和指定目录不能一起确认。请清除选择后只选其中一类。")
        }
        if chosen.isEmpty {
            if specifiedRows.isEmpty {
                return tr("Use the checkboxes or row clicks to select visible caches, then review them together.", "使用复选框或点击行选择可见缓存，再一次性复核。")
            }
            if specifiedRows.count == visible.count {
                return tr("Specified folders include source files and documents. They are confirmed separately as entire-folder changes.", "指定目录包含源码和文档，将作为整目录变更单独确认。")
            }
            return tr("Caches and specified folders are confirmed separately. Select one group of visible rows below.", "缓存和指定目录需分别确认，请用下方按钮选择其中一类可见目录。")
        }
        if chosen.allSatisfy({ $0.rule.hasPrefix("/") }) {
            return tr("This will be confirmed separately as an entire-folder change covering source files and documents.", "将作为整目录变更单独确认，覆盖源码和文档。")
        }
        return tr("Selected visible caches will be submitted together after one confirmation.", "确认一次后，将提交已选择的可见缓存。")
    }

    private func primaryTitle(chosen: [FolderRecord], mixedSelection: Bool, excluding: Bool) -> String {
        if mixedSelection { return tr("Select one type", "请只选择一类") }
        let action = excluding ? tr("Exclude selection…", "排除所选…") : tr("Restore selection…", "恢复所选…")
        return chosen.isEmpty ? action : "\(action) (\(chosen.count))"
    }

    private func actionHelp(chosen: [FolderRecord], mixedSelection: Bool, canSubmit: Bool) -> String {
        if mixedSelection {
            return tr("Caches and specified folders must be confirmed separately. Clear the selection and pick one type.", "缓存和指定目录必须分开确认。请清除选择后只选一类。")
        }
        if chosen.isEmpty { return tr("Select one or more visible folders first.", "请先勾选一个或多个可见目录。") }
        if !canSubmit { return tr("This action is unavailable until the current operation finishes or the app is unlocked.", "当前操作完成或应用解锁后才能执行此操作。") }
        if chosen.allSatisfy({ $0.rule.hasPrefix("/") }) {
            return tr("A separate confirmation lists the folders and explains that the entire folder, including source files and documents, is affected.", "将单独弹出确认，列出目录并说明操作覆盖整个文件夹（包括源码和文档）。")
        }
        return tr("A confirmation lists the folders and explains the iCloud effect before anything changes.", "确认对话框会列出目录并说明对 iCloud 的影响，确认后才会变更。")
    }

    private func submit(_ chosen: [FolderRecord]) {
        guard !chosen.isEmpty else { return }
        let specifiedCount = chosen.filter { $0.rule.hasPrefix("/") }.count
        guard specifiedCount == 0 || specifiedCount == chosen.count else { return }
        guard Set(chosen.map(\.excluded)).count == 1 else { return }
        workspace.review(chosen)
    }

    private func toggleGroup(_ rows: [FolderRecord]) {
        guard !rows.isEmpty else { return }
        let ids = Set(rows.map(\.id))
        if rows.allSatisfy({ selection.contains($0.id) }) {
            selection.subtract(ids)
        } else {
            selection = ids
        }
    }

    private func toggle(_ row: FolderRecord, in visible: [FolderRecord]) {
        let visibleIDs = Set(visible.map(\.id))
        selection.formIntersection(visibleIDs)
        if selection.contains(row.id) {
            selection.remove(row.id)
            return
        }
        let chosen = visible.filter { selection.contains($0.id) }
        let specified = row.rule.hasPrefix("/")
        if let first = chosen.first, first.rule.hasPrefix("/") != specified {
            selection = [row.id]
        } else {
            selection.insert(row.id)
        }
    }

    private func selectionBinding(_ visible: [FolderRecord]) -> Binding<Set<String>> {
        Binding(get: { selection }, set: { proposed in
            selection = normalizedSelection(proposed, visible: visible)
        })
    }

    private func normalizedSelection(_ proposed: Set<String>, visible: [FolderRecord]) -> Set<String> {
        let byID = Dictionary(uniqueKeysWithValues: visible.map { ($0.id, $0) })
        let valid = proposed.filter { byID[$0] != nil }
        let old = selection.filter { byID[$0] != nil }
        let retained = valid.intersection(old)
        let added = valid.subtracting(old)
        guard !added.isEmpty else { return valid }
        let oldKinds = Set(retained.map { byID[$0]?.rule.hasPrefix("/") == true })
        let addedKinds = Set(added.map { byID[$0]?.rule.hasPrefix("/") == true })
        if oldKinds.count == 1, addedKinds == oldKinds {
            return retained.union(added)
        }
        if addedKinds.contains(false) {
            return Set(added.filter { byID[$0]?.rule.hasPrefix("/") != true })
        }
        return Set(added.filter { byID[$0]?.rule.hasPrefix("/") == true })
    }

    private func reasonFilter(_ model: FilterModel) -> some View {
        Picker(tr("Reason", "失败原因"), selection: $failureReason) {
            Text(tr("All reasons", "全部原因")).tag(nil as String?)
            ForEach(model.reasons) { group in
                Text(verbatim: "\(group.reason) (\(group.count))").tag(Optional(group.reason))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .onChange(of: model.reasons.map(\.reason), initial: true) { _, reasons in
            if let failureReason, !reasons.contains(failureReason) { self.failureReason = nil }
        }
    }

    private func failureList(_ model: FilterModel) -> some View {
        VStack(spacing: 0) {
            List(model.visibleFailures) { item in
                failureRow(item)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if model.visibleFailures.isEmpty {
                    ContentUnavailableView {
                        Label(model.failures.isEmpty ? tr("No failed operations", "没有处理失败的记录") : tr("No matching failures", "没有匹配的失败记录"),
                              systemImage: model.failures.isEmpty ? "checkmark.circle" : "line.3.horizontal.decrease.circle")
                    } description: {
                        Text(model.failures.isEmpty
                             ? tr("Exclusions and restores that fail will appear here with their reason.", "排除或恢复失败时会连同原因显示在这里。")
                             : tr("No failure matches the current search, reason, or type filter.", "没有失败记录符合当前搜索、失败原因或分类条件。"))
                    } actions: {
                        if model.failures.isEmpty {
                            if workspace.folderScope != nil {
                                Button(tr("Show all projects", "显示全部项目")) { workspace.folderScope = nil }
                            }
                        } else {
                            Button(tr("Reset filters", "重置筛选")) { resetFilters() }
                        }
                    }
                }
            }
            Divider()
            HStack(spacing: 10) {
                Text(tr("\(model.visibleFailures.count) of \(model.failures.count) failures", "显示 \(model.visibleFailures.count) / \(model.failures.count) 条失败记录"))
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                if hasActiveFilters {
                    Button(tr("Reset filters", "重置筛选")) { resetFilters() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
                Spacer()
            }
            .padding(14)
        }
    }

    private func failureRow(_ item: FailureRow) -> some View {
        let path = item.path
        let failure = item.failure
        let url = URL(fileURLWithPath: path, isDirectory: true)
        let row = workspace.row(path)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(failureLabel(failure), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.callout.weight(.medium))
                Text(failure.date.formatted(date: .abbreviated, time: .shortened))
                    .foregroundStyle(.secondary).font(.caption)
                Spacer()
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
                    .help(tr("Show in Finder", "在访达中显示"))
                if failure.preflight == true {
                    Button(tr("Check again", "重新检查")) { workspace.recheck(url) }
                        .disabled(workspace.blocksFolderActions)
                } else if let excluding = failure.excluding {
                    Button(excluding ? tr("Retry exclusion…", "重试排除…") : tr("Retry restore…", "重试恢复…")) {
                        workspace.review(url: url, excluding: excluding)
                    }
                    .disabled(workspace.blocksFolderActions)
                } else if let row {
                    Button(row.excluded ? tr("Restore…", "恢复同步…") : tr("Exclude…", "排除同步…")) {
                        workspace.review([row])
                    }
                    .disabled(workspace.blocksFolderActions)
                }
            }
            Text(verbatim: path).font(.callout.weight(.medium)).textSelection(.enabled)
            Text(verbatim: failure.message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
        }
        .padding(.vertical, 6)
    }

    private func failureLabel(_ failure: FolderFailure) -> String {
        if failure.preflight == true { return tr("Preflight failed", "预检未通过") }
        switch failure.excluding {
        case true: return tr("Exclusion failed", "排除失败")
        case false: return tr("Restore failed", "恢复失败")
        case nil: return tr("Failed", "处理失败")
        }
    }

    private func folderRow(_ row: FolderRecord, isSelected: Bool, switchesKind: Bool, onToggle: @escaping () -> Void) -> some View {
        let selectionHelp: String = isSelected
            ? tr("Deselect folder", "取消选择此目录")
            : (switchesKind
               ? tr("Select this folder instead. Caches and specified folders are confirmed separately, so this replaces the current selection.", "改为选择此目录。缓存和指定目录需分别确认，因此会替换当前选择。")
               : tr("Select folder for bulk action", "选择此目录以批量操作"))
        return HStack(spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(workspace.blocksFolderActions)
            .help(selectionHelp)
            .accessibilityLabel(Text((isSelected ? tr("Deselect", "取消选择") : tr("Select", "选择")) + " " + row.key))
            HStack(spacing: 8) {
                Image(systemName: row.excluded ? "internaldrive.fill" : "folder.fill")
                    .foregroundStyle(row.excluded ? Color.orange : Color.accentColor)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(row.url.lastPathComponent).font(.callout.weight(.medium)).lineLimit(1).layoutPriority(1)
                        if row.rule.hasPrefix("/") {
                            Text(tr("Specific folder", "指定目录"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .help(tr("This entry is confirmed separately and applies to the entire folder, including source files and documents.", "此条目需单独确认，操作覆盖整个文件夹（包括源码和文档）。"))
                        }
                        if let failure = workspace.library.failure(for: row) {
                            Button {
                                failureReason = nil
                                query = row.id
                                filter = .failed
                            } label: {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                            .buttonStyle(.borderless)
                            .help(failure.message)
                            .accessibilityLabel(tr("Show failure", "查看失败原因"))
                        }
                    }
                    Text(row.url.deletingLastPathComponent().path)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
                .help(row.url.path)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.files.formatted()).font(.callout.monospacedDigit()).frame(width: 72, alignment: .trailing)
            Text(sizeLabel(row.bytes)).font(.callout.monospacedDigit()).frame(width: 98, alignment: .trailing)
            HStack(spacing: 6) {
                Button { NSWorkspace.shared.activateFileViewerSelecting([row.url]) } label: { Image(systemName: "magnifyingglass") }
                    .help(tr("Reveal in Finder", "在访达中定位"))
                Button(row.excluded ? tr("Restore", "恢复同步") : tr("Exclude", "排除同步")) { workspace.review([row]) }
                    .disabled(workspace.blocksFolderActions)
            }
            .buttonStyle(.borderless)
            .frame(width: 108, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(isSelected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.38) : Color.clear, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }
}

struct ActivityList: View {
    @ObservedObject var workspace: Workspace
    @State private var failed: Bool?
    @State private var query = ""

    var body: some View {
        if workspace.library.entries.isEmpty {
            ContentUnavailableView(tr("No activity yet", "暂无活动"), systemImage: "clock", description: Text(tr("Recent changes and warnings stay on this Mac.", "操作和异常记录只保存在这台 Mac。")))
        } else {
            let visible = workspace.library.entries.filter { entry in
                guard failed == nil || failed == entry.failed else { return false }
                return query.isEmpty || entry.message.localizedCaseInsensitiveContains(query)
            }
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Picker(tr("Result", "结果"), selection: $failed) {
                        Text(tr("All", "全部")).tag(nil as Bool?)
                        Text(tr("Successful", "成功")).tag(Optional(false))
                        Text(tr("Failed", "失败")).tag(Optional(true))
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    TextField(tr("Search activity and errors", "搜索活动和失败原因"), text: $query)
                        .textFieldStyle(.roundedBorder)
                }.padding(14)
                Divider()
                List(visible) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: entry.failed ? "exclamationmark.triangle" : "checkmark.circle")
                            .foregroundStyle(entry.failed ? Color.orange : Color.green)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.message).textSelection(.enabled)
                            Text(entry.date.formatted(date: .abbreviated, time: .standard)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let copy = entry.backup {
                            Button(tr("View backup", "查看备份")) { NSWorkspace.shared.activateFileViewerSelecting([copy]) }
                        }
                    }.padding(.vertical, 6)
                }
                .scrollContentBackground(.hidden)
                .overlay {
                    if visible.isEmpty {
                        ContentUnavailableView(tr("No matching activity", "没有匹配的活动"), systemImage: "clock")
                    }
                }
                Divider()
                HStack {
                    Text(tr("\(visible.count) records", "共 \(visible.count) 条")).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("Clear all history", "清空全部记录"), role: .destructive) {
                        if workspace.confirm(tr("Clear all activity?", "清空全部活动记录？"), tr("Backups and unresolved folder failures will be kept.", "将保留本地备份和未解决的目录失败记录。"), tr("Clear", "清空")) {
                            workspace.library.entries.removeAll()
                            workspace.save()
                        }
                    }.disabled(workspace.locked || workspace.busy)
                }.padding(14)
            }
            .panelSurface(cornerRadius: 18)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
    }
}
