import SwiftUI
import AppKit
import CloudOmitCore

struct ManagerView: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var monitor: TransferMonitor
    @AppStorage("language") private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("menuMetric") private var menuMetric = "icon"
    @AppStorage("notifications") private var notifications = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
                    Text("CloudOmit").font(.system(size: 16, weight: .semibold))
                }.padding(.horizontal, 6).padding(.vertical, 14)
                ForEach(SectionID.allCases) { page in
                    let selected = workspace.page == page
                    if page == .settings { Divider().padding(.vertical, 8) }
                    Button {
                        workspace.folderScope = nil
                        workspace.page = page
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: page.symbol).frame(width: 21).foregroundStyle(Color.accentColor)
                            Text(page.label).fontWeight(selected ? .semibold : .regular)
                            Spacer(minLength: 0)
                            if page == .exclusions && !workspace.pending.isEmpty {
                                Text(workspace.pending.count.formatted()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10).frame(height: 34)
                        .background(selected ? Color.accentColor.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer()
            }
            .padding(.horizontal, 11)
            .navigationSplitViewColumnWidth(min: 186, ideal: 207, max: 242)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Circle().fill(workspace.library.paused || workspace.locked ? .orange : (workspace.watching ? .green : .secondary)).frame(width: 7, height: 7)
                    Text(watchLabel).lineLimit(2)
                    Spacer()
                }.font(.caption).foregroundStyle(.secondary).padding(17)
            }
        } detail: {
            VStack(spacing: 0) {
                if let issue = workspace.problem {
                    HStack(spacing: 9) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(issue).textSelection(.enabled).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                        if !workspace.locked {
                            Button { workspace.problem = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless)
                        }
                    }.padding(12).background(.orange.opacity(0.09))
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(workspace.page.label)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if workspace.busy { ProgressView().controlSize(.small) }
                    Button { workspace.checkNow() } label: { Label(tr("Check now", "立即检查"), systemImage: "arrow.clockwise") }
                        .help(tr("Check project folders", "重新检查项目目录")).keyboardShortcut("r")
                        .disabled(workspace.busy || workspace.library.projects.isEmpty || workspace.locked)
                    Button { workspace.addProject() } label: { Label(tr("Add project", "添加项目"), systemImage: "folder.badge.plus") }
                        .keyboardShortcut("o").disabled(workspace.busy || workspace.locked)
                        .help(tr("Add an iCloud Drive project", "添加 iCloud 云盘项目"))
                }
            }
        }
        .frame(minWidth: 840, minHeight: 536)
        .preferredColorScheme(theme(appearance))
        .environment(\.locale, language == "system" ? .current : Locale(identifier: language == "zh" ? "zh-Hans" : "en"))
        .id(language)
        .onReceive(monitor.$readings) { readings in
            if readings.contains(where: { $0.stalled }) { workspace.notify(tr("A transfer may have stalled.", "有传输长时间没有进展。")) }
        }
    }

    private var watchLabel: String {
        if workspace.locked { return tr("Read-only mode", "只读模式") }
        if workspace.library.paused { return tr("Rules paused", "自动排除已暂停") }
        if workspace.library.projects.isEmpty { return tr("No projects yet", "尚未添加项目") }
        return workspace.watching ? tr("Watching projects", "项目监控中") : tr("Watcher unavailable", "监控不可用")
    }

    @ViewBuilder private var content: some View {
        switch workspace.page {
        case .overview: overview
        case .transfers: TransfersView(readings: monitor.readings)
        case .projects: ProjectList(workspace: workspace)
        case .exclusions: FolderList(workspace: workspace)
        case .rules: rulePanel
        case .history: ActivityList(workspace: workspace)
        case .settings:
            PreferencesView(backup: Binding(get: { workspace.library.backup }, set: { value in
                workspace.library.backup = value
                workspace.save()
            }), language: $language, appearance: $appearance, menuMetric: $menuMetric, notifications: $notifications)
        }
    }

    @ViewBuilder private var rulePanel: some View {
        if let selected = workspace.selected {
            VStack(spacing: 0) {
                Picker(tr("Project", "项目"), selection: $workspace.projectID) {
                    ForEach(workspace.library.projects) { project in
                        Text(project.url.path).lineLimit(1).truncationMode(.middle).tag(Optional(project.id))
                    }
                }.padding()
                Divider()
                RulesView(enabled: Binding(get: { selected.rules }, set: { rules in
                    workspace.updateProject(selected.id) { $0.rules = rules }
                }), custom: Binding(get: { selected.custom }, set: { patterns in
                    workspace.updateProject(selected.id) { $0.custom = patterns }
                })).disabled(workspace.busy || workspace.locked).id(selected.id)
            }
        } else { AddProjectPrompt(workspace: workspace) }
    }

    private var overview: some View {
        let totals = workspace.totals
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                TransferSummary(readings: monitor.readings, compact: false)
                    .background(LinearGradient(colors: [.accentColor.opacity(0.12), .cyan.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.accentColor.opacity(0.16)))
                HStack {
                    Text(tr("Kept on this Mac", "仅保留在这台 Mac")).font(.title3.weight(.semibold))
                    Spacer()
                    Button { workspace.folderScope = nil; workspace.page = .exclusions } label: { Text(tr("View folders", "管理目录")) }.buttonStyle(.link)
                }
                HStack(spacing: 18) {
                    metric("folder", tr("Excluded folders", "已排除目录"), totals.directories.formatted())
                    Divider()
                    metric("doc.on.doc", tr("Files", "文件数量"), totals.files.formatted())
                    Divider()
                    metric("externaldrive", tr("Estimated sync avoided", "预计减少同步"), sizeLabel(totals.bytes))
                }.padding(20).background(.background.opacity(reduceTransparency ? 1 : 0.72), in: RoundedRectangle(cornerRadius: 17))
                    .overlay(RoundedRectangle(cornerRadius: 17).stroke(.quaternary))
                if workspace.library.projects.isEmpty {
                    HStack(spacing: 20) {
                        Image(systemName: "folder.badge.gearshape").font(.system(size: 37, weight: .light)).foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr("Start with one project", "从一个项目开始")).font(.headline)
                            Text(tr("Choose a folder in iCloud Drive. The first scan only shows what could stay local.", "选择 iCloud 云盘中的项目。首次扫描只列出建议，不会改变同步设置。"))
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button(tr("Add project…", "添加项目…")) { workspace.addProject() }.buttonStyle(.borderedProminent).disabled(workspace.locked)
                    }.padding(20).quietGlass()
                } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tr("Folders to review", "待确认的目录")).font(.headline)
                            Text(tr("Review existing caches before excluding them.", "检查已有缓存，再决定是否排除。"))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(tr("Review", "查看") + " (\(workspace.pending.count))") { workspace.folderScope = nil; workspace.page = .exclusions }.buttonStyle(.borderedProminent)
                    }.padding(18).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    HStack {
                        Label(watchLabel, systemImage: "waveform.path.ecg").foregroundStyle(.secondary)
                        Spacer()
                        if let time = workspace.lastScan { Text(time, style: .time).foregroundStyle(.secondary) }
                        Button(workspace.library.paused ? tr("Resume rules", "恢复自动排除") : tr("Pause rules", "暂停自动排除")) { workspace.togglePause() }
                    }
                }
                Text(tr("Estimates use local file sizes, not your iCloud quota. No transfer data is sent to CloudOmit.", "按本机文件逻辑大小估算，不等于 iCloud 配额变化。CloudOmit 不收集传输数据。"))
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(26)
        }.background(LinearGradient(colors: [.accentColor.opacity(0.065), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private func metric(_ symbol: String, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(label, systemImage: symbol).foregroundStyle(.secondary).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.system(size: 25, weight: .medium, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
