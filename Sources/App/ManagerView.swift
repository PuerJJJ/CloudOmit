import AppKit
import CloudOmitCore
import SwiftUI

struct ManagerView: View {
    @ObservedObject var workspace: Workspace
    let monitor: TransferMonitor
    var previewDesktop = false
    @AppStorage("language") private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("menuMetric") private var menuMetric = "combined"
    @AppStorage("notifications") private var notifications = false
    @AppStorage("visualStyle") private var visualStyle = AppVisualStyle.glass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var glassActive: Bool {
        visualStyle == AppVisualStyle.glass && !reduceTransparency
    }

    var body: some View {
        ZStack {
            GlassBackdrop(style: visualStyle, previewDesktop: previewDesktop)
            HStack(spacing: 0) {
                sidebar
                Rectangle()
                    .fill(Color.primary.opacity(glassActive ? 0.10 : 0.08))
                    .frame(width: 1)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    detailHeader
                    if let issue = workspace.problem {
                        HStack(spacing: 9) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text(issue).textSelection(.enabled).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                            if !workspace.locked {
                                Button { workspace.problem = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless)
                            }
                        }
                        .padding(12)
                        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.horizontal, 22)
                        .padding(.bottom, 6)
                    }
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    glassActive
                        ? Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.34 : 0.31)
                        : Color.clear
                )
            }
            .background(WindowSurfaceConfigurator(useGlass: glassActive))
        }
        .frame(minWidth: 860, minHeight: 560)
        .preferredColorScheme(theme(appearance))
        .environment(\.locale, language == "system" ? .current : Locale(identifier: language == "zh" ? "zh-Hans" : "en"))
        .id(language)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
                Text("CloudOmit").font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 6)
            .padding(.top, 38)
            .padding(.bottom, 16)

            ForEach(SectionID.allCases) { page in
                let selected = workspace.page == page
                if page == .settings {
                    Rectangle().fill(Color.primary.opacity(0.10)).frame(height: 1).padding(.vertical, 8)
                }
                Button {
                    if workspace.folderScope != nil { workspace.folderScope = nil }
                    if workspace.page != page { workspace.page = page }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: page.symbol)
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 21)
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        Text(page.label).fontWeight(selected ? .semibold : .regular)
                        Spacer(minLength: 0)
                        if page == .exclusions && !workspace.pending.isEmpty {
                            Text(workspace.pending.count.formatted()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(
                        selected ? Color.accentColor.opacity(glassActive ? 0.20 : 0.14) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay {
                        if selected && glassActive {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.48), lineWidth: 0.8)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                Circle()
                    .fill(workspace.safetyConsentPending || workspace.library.paused || workspace.locked ? .orange : (workspace.watching ? .green : .secondary))
                    .frame(width: 7, height: 7)
                Text(watchLabel).lineLimit(2)
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 11)
        .frame(width: 214)
        .background(
            glassActive
                ? Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.22 : 0.18)
                : Color.clear
        )
    }

    private var detailHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(workspace.page.label)
                .font(.system(size: 23, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 8)
            if workspace.busy {
                ProgressView().controlSize(.small)
                    .help(tr("Checking project folders…", "正在检查项目目录…"))
            }
            Button { workspace.checkNow() } label: {
                Label(tr("Check now", "立即检查"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .help(tr("Check project folders", "重新检查项目目录"))
            .disabled(workspace.busy || workspace.library.projects.isEmpty || workspace.locked || workspace.safetyConsentPending)
            Button { workspace.addProject() } label: {
                Label(tr("Add project", "添加项目"), systemImage: "folder.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(workspace.busy || workspace.locked || workspace.safetyConsentPending)
            .help(tr("Add an iCloud Drive project", "添加 iCloud 云盘项目"))
        }
        .padding(.horizontal, 26)
        .padding(.top, 36)
        .padding(.bottom, 12)
    }

    private var watchLabel: String {
        if workspace.safetyConsentPending { return tr("Review the safety notice", "请先阅读安全提示") }
        if workspace.locked { return tr("Read-only mode", "只读模式") }
        if workspace.library.paused { return tr("Rules paused", "自动排除已暂停") }
        if workspace.library.projects.isEmpty { return tr("No projects yet", "尚未添加项目") }
        return workspace.watching ? tr("Watching projects", "项目监控中") : tr("Watcher unavailable", "监控不可用")
    }

    @ViewBuilder private var content: some View {
        switch workspace.page {
        case .overview: overview
        case .transfers: TransfersHost(monitor: monitor)
        case .projects: ProjectList(workspace: workspace)
        case .exclusions: FolderList(workspace: workspace)
        case .rules: rulePanel
        case .history: ActivityList(workspace: workspace)
        case .settings:
            PreferencesView(backup: Binding(get: { workspace.library.backup }, set: { value in
                workspace.library.backup = value
                workspace.save()
            }), language: $language, appearance: $appearance, visualStyle: $visualStyle, menuMetric: $menuMetric, notifications: $notifications)
        }
    }

    @ViewBuilder private var rulePanel: some View {
        if let selected = workspace.selected {
            VStack(spacing: 0) {
                HStack {
                    Picker(tr("Project", "项目"), selection: $workspace.projectID) {
                        ForEach(workspace.library.projects) { project in
                            Text(project.url.path).lineLimit(1).truncationMode(.middle).tag(Optional(project.id))
                        }
                    }
                    .frame(maxWidth: 520)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
                RulesView(
                    enabled: Binding(get: { selected.rules }, set: { rules in
                        workspace.updateProject(selected.id) { $0.rules = rules }
                    }),
                    custom: Binding(get: { selected.custom }, set: { patterns in
                        workspace.updateProject(selected.id) { $0.custom = patterns }
                    }),
                    specifiedFolders: selected.specifiedFolders ?? [],
                    chooseFolder: { workspace.chooseSpecifiedFolder(projectID: selected.id) },
                    addFolder: { path in
                        workspace.addSpecifiedFolder(URL(fileURLWithPath: path, isDirectory: true), projectID: selected.id)
                    },
                    removeFolder: { key in
                        workspace.removeSpecifiedFolder(key, projectID: selected.id)
                    },
                    reviewFolders: {
                        workspace.folderScope = selected.id
                        workspace.page = .exclusions
                    }
                )
                .disabled(workspace.locked || workspace.safetyConsentPending)
                .id(selected.id)
            }
        } else { AddProjectPrompt(workspace: workspace) }
    }

    private var overview: some View {
        let totals = workspace.totals
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TransferOverviewPanel(monitor: monitor)
                DiscoveryPanel(workspace: workspace)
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
                }
                .padding(20)
                .glassSurface(cornerRadius: 18, tint: Color.accentColor.opacity(0.025))

                if workspace.library.projects.isEmpty {
                    HStack(spacing: 20) {
                        Image(systemName: "folder.badge.gearshape").font(.system(size: 36, weight: .light)).foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr("Start with one project", "从一个项目开始")).font(.headline)
                            Text(tr("Choose a project folder inside a detected iCloud location. The first scan is read-only and only previews what could stay local.", "从已识别的 iCloud 位置中选择一个项目文件夹。首次扫描只读，只预览可保留在本机的目录。"))
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Button(tr("Add project…", "添加项目…")) { workspace.addProject() }
                            .buttonStyle(.borderedProminent)
                            .disabled(workspace.locked || workspace.safetyConsentPending)
                    }
                    .padding(20)
                    .glassSurface(cornerRadius: 18)
                } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tr("Folders to review", "待确认的目录")).font(.headline)
                            Text(tr("Review existing caches before excluding them.", "检查已有缓存，再决定是否排除。"))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(tr("Review", "查看") + " (\(workspace.pending.count))") { workspace.folderScope = nil; workspace.page = .exclusions }.buttonStyle(.borderedProminent)
                    }
                    .padding(18)
                    .glassSurface(cornerRadius: 18)
                    HStack {
                        Label(watchLabel, systemImage: "waveform.path.ecg").foregroundStyle(.secondary)
                        Spacer()
                        if let time = workspace.lastScan { Text(time, style: .time).foregroundStyle(.secondary) }
                        Button(workspace.library.paused ? tr("Resume rules", "恢复自动排除") : tr("Pause rules", "暂停自动排除")) { workspace.togglePause() }
                            .buttonStyle(.bordered)
                    }
                }
                Text(tr("Estimates use local file sizes, not your iCloud quota. No transfer data is sent to CloudOmit.", "按本机文件逻辑大小估算，不等于 iCloud 配额变化。CloudOmit 不收集传输数据。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
    }

    private func metric(_ symbol: String, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(label, systemImage: symbol).foregroundStyle(.secondary).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.system(size: 25, weight: .medium, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TransferOverviewPanel: View {
    @ObservedObject var monitor: TransferMonitor

    var body: some View {
        TransferSummary(readings: monitor.readings, compact: false)
            .glassSurface(cornerRadius: 18, tint: Color.accentColor.opacity(0.055))
    }
}

private struct TransfersHost: View {
    @ObservedObject var monitor: TransferMonitor

    var body: some View {
        TransfersView(readings: monitor.readings)
    }
}
