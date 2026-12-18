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
                                Button(tr("Rules", "管理规则") + " (\(project.rules.count + project.custom.count))") {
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
    @State private var filter = 0
    @State private var query = ""
    @State private var selection = Set<String>()
    private var matches: [FolderRecord] {
        workspace.rows.filter { row in
            guard workspace.folderScope == nil || workspace.folderScope == row.projectID else { return false }
            let exempt = workspace.project(row.projectID)?.exempts(row.key) == true
            if filter == 0 && (row.excluded || exempt) { return false }
            if filter == 1 && !row.excluded { return false }
            if filter == 2 && (!exempt || row.excluded) { return false }
            return query.isEmpty || row.url.path.localizedCaseInsensitiveContains(query)
        }.sorted { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending }
    }

    var body: some View {
        if workspace.library.projects.isEmpty { AddProjectPrompt(workspace: workspace) }
        else {
            let visible = matches
            let chosen = visible.filter { selection.contains($0.id) }
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $filter) {
                        Text(tr("Review", "待确认")).tag(0)
                        Text(tr("Excluded", "已排除")).tag(1)
                        Text(tr("Exceptions", "例外")).tag(2)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    Picker(tr("Project", "项目"), selection: $workspace.folderScope) {
                        Text(tr("All projects", "全部项目")).tag(nil as String?)
                        ForEach(workspace.library.projects) { project in
                            Text(project.url.lastPathComponent).tag(Optional(project.id))
                        }
                    }.frame(maxWidth: 260)
                }.padding()
                Divider()
                HStack(spacing: 10) {
                    Text(tr("Folder", "目录")).frame(maxWidth: .infinity, alignment: .leading)
                    Text(tr("Files", "文件")).frame(width: 72, alignment: .trailing)
                    Text(tr("Size", "大小")).frame(width: 98, alignment: .trailing)
                    Text(tr("Action", "操作")).frame(width: 122, alignment: .trailing)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 7)
                List(selection: $selection) {
                    ForEach(visible) { row in
                        folderRow(row)
                            .tag(row.id)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 10))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .overlay {
                    if visible.isEmpty {
                        ContentUnavailableView(tr("No matching folders", "没有匹配的目录"), systemImage: "folder", description: Text(tr("Check the project, search or selected rules.", "检查项目、搜索词或已启用的规则。")))
                    }
                }
                Divider()
                HStack {
                    TextField(tr("Filter paths", "筛选路径"), text: $query).textFieldStyle(.roundedBorder).frame(maxWidth: 200)
                    Text("\(visible.count) " + tr("folders", "个目录")).foregroundStyle(.secondary)
                    Spacer()
                    Button(filter == 1 ? tr("Restore selection…", "恢复所选…") : tr("Exclude selection…", "排除所选…")) {
                        workspace.review(chosen)
                    }.disabled(chosen.isEmpty || workspace.locked || workspace.busy)
                }.padding(14)
            }
            .panelSurface(cornerRadius: 18)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .onChange(of: filter) { selection.removeAll() }.onChange(of: workspace.folderScope) { selection.removeAll() }
        }
    }

    private func folderRow(_ row: FolderRecord) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: row.excluded ? "internaldrive.fill" : "folder.fill")
                    .foregroundStyle(row.excluded ? Color.orange : Color.accentColor)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.url.lastPathComponent).font(.callout.weight(.medium)).lineLimit(1)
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
            HStack(spacing: 8) {
                Button { NSWorkspace.shared.activateFileViewerSelecting([row.url]) } label: { Image(systemName: "magnifyingglass") }
                    .help(tr("Reveal", "定位"))
                Button(row.excluded ? tr("Restore", "恢复同步") : tr("Exclude", "排除同步")) { workspace.review([row]) }
                    .disabled(workspace.locked || workspace.busy)
            }
            .buttonStyle(.borderless)
            .frame(width: 122, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct ActivityList: View {
    @ObservedObject var workspace: Workspace
    var body: some View {
        if workspace.library.entries.isEmpty {
            ContentUnavailableView(tr("No activity yet", "暂无活动"), systemImage: "clock", description: Text(tr("Recent changes and warnings stay on this Mac.", "操作和异常记录只保存在这台 Mac。")))
        } else {
            List {
                ForEach(workspace.library.entries) { entry in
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
                Button(tr("Clear history", "清空记录"), role: .destructive) {
                    if workspace.confirm(tr("Clear activity?", "清空活动记录？"), tr("Backups are not removed.", "不会删除备份。"), tr("Clear", "清空")) {
                        workspace.library.entries.removeAll()
                        workspace.save()
                    }
                }.disabled(workspace.locked || workspace.busy)
            }
            .scrollContentBackground(.hidden)
            .panelSurface(cornerRadius: 18)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
    }
}
