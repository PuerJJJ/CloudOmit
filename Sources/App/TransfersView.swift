import AppKit
import CloudOmitCore
import SwiftUI

struct TransfersView: View {
    private enum ProjectMode: Hashable {
        case recent
        case activity
    }

    private enum ProjectFilter: Hashable, CaseIterable {
        case all
        case active
        case waiting
        case completed
        case attention
        case indeterminate

        var title: String {
            switch self {
            case .all: return tr("All Statuses", "全部状态")
            case .active: return tr("Active", "进行中")
            case .waiting: return tr("Waiting", "等待中")
            case .completed: return tr("Completed", "已完成")
            case .attention: return tr("Needs Attention", "需要处理")
            case .indeterminate: return tr("Indeterminate", "状态未知")
            }
        }

        func includes(_ state: TransferViewState) -> Bool {
            switch self {
            case .all: return true
            case .active: return state == .active
            case .waiting: return state == .waiting
            case .completed: return state == .completed
            case .attention: return state == .error || state == .stalled
            case .indeterminate: return state == .indeterminate
            }
        }
    }

    private let globalReadings: [TransferReading]
    private let projectReadings: [TransferReading]
    @State private var projectMode: ProjectMode = .recent
    @State private var projectFilter: ProjectFilter = .all

    init(readings: [TransferReading]) {
        let unique = TransferViewReadingCollection.unique(readings)
        globalReadings = unique.filter { $0.url == nil }
        projectReadings = unique.filter { $0.url != nil }
    }

    private var displayedProjectReadings: [TransferReading] {
        let filter = projectFilter
        if projectMode == .recent {
            guard filter != .all else { return projectReadings }
            return projectReadings.filter { filter.includes(TransferViewStateResolver.state(for: $0)) }
        }
        // Preserve the original order within each priority and resolve each status once.
        var groups: [Int: [TransferReading]] = [:]
        for reading in projectReadings {
            let state = TransferViewStateResolver.state(for: reading)
            if filter.includes(state) { groups[state.activityPriority, default: []].append(reading) }
        }
        return groups.keys.sorted().flatMap { groups[$0] ?? [] }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                globalSection
                Divider()
                projectSection
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var globalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label {
                    Text(tr("iCloud Drive", "iCloud 云盘"))
                        .font(.title3.weight(.semibold))
                } icon: {
                    Image(systemName: "icloud")
                        .foregroundStyle(Color.accentColor)
                }
                Spacer(minLength: 8)
                if !globalReadings.isEmpty {
                    Text(verbatim: "\(globalReadings.count)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if globalReadings.isEmpty {
                TransferViewEmptyState(
                    symbol: "globe",
                    title: tr("No progress reported", "iCloud 暂未报告传输进度"),
                    message: tr("macOS may report only part of its activity. No reading does not mean everything is synced.", "macOS 可能只报告部分任务，没有数据不代表同步已完成。"),
                    compact: true
                )
            } else {
                transferRows(globalReadings)
            }
        }
    }

    private func transferRows(_ rows: [TransferReading]) -> some View {
        let lastID = rows.last?.id
        return LazyVStack(spacing: 0) {
            ForEach(rows) { reading in
                FileTransferRow(reading: reading)
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) {
                        if reading.id != lastID { Divider().padding(.leading, 32) }
                    }
            }
        }
    }

    private var projectSection: some View {
        let visible = displayedProjectReadings
        return VStack(alignment: .leading, spacing: 10) {
            projectHeader(visibleCount: visible.count)
            if projectReadings.isEmpty {
                TransferViewEmptyState(
                    symbol: "folder",
                    title: tr("No project file activity", "暂无项目文件动态"),
                    message: tr("Transfers for local project files will appear here.", "本地项目文件的传输会显示在这里。"),
                    compact: false
                )
            } else if visible.isEmpty {
                TransferViewEmptyState(
                    symbol: "line.3.horizontal.decrease.circle",
                    title: tr("No matching files", "没有符合条件的文件"),
                    message: tr("Try another filter or switch between Recent and Activity.", "请尝试其他筛选，或在“最近”和“动态”之间切换。"),
                    compact: false,
                    actionTitle: tr("Clear Filter", "清除筛选"),
                    action: { projectFilter = .all }
                )
            } else {
                transferRows(visible)
            }
        }
    }

    @ViewBuilder private func projectHeader(visibleCount: Int) -> some View {
        let projectTitle = self.projectTitle(visibleCount: visibleCount)
        if projectReadings.isEmpty {
            projectTitle
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    projectTitle.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 12)
                    projectControls.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 10) {
                    projectTitle
                    projectControls
                }
            }
        }
    }

    private func projectTitle(visibleCount: Int) -> some View {
        let total = projectReadings.count
        let projectCountText = projectFilter == .all ? String(total) : "\(visibleCount)/\(total)"
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Label {
                Text(tr("Project Files", "项目文件")).font(.title3.weight(.semibold))
            } icon: {
                Image(systemName: "folder").foregroundStyle(Color.accentColor)
            }
            if !projectReadings.isEmpty {
                Text(verbatim: projectCountText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private var projectControls: some View {
        HStack(spacing: 10) {
            Picker(tr("Project View", "项目视图"), selection: $projectMode) {
                Text(tr("Recent", "最近")).tag(ProjectMode.recent)
                Text(tr("Activity", "动态")).tag(ProjectMode.activity)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .frame(width: 154)
            .help(projectMode == .recent ? tr("Show recent project files", "按最近顺序显示项目文件") : tr("Show active files first", "优先显示活动中的文件"))

            Menu {
                ForEach(ProjectFilter.allCases, id: \.self) { filter in
                    Button {
                        projectFilter = filter
                    } label: {
                        if projectFilter == filter {
                            Label(filter.title, systemImage: "checkmark")
                        } else {
                            Text(filter.title)
                        }
                    }
                }
            } label: {
                Label(projectFilter.title, systemImage: "line.3.horizontal.decrease.circle").font(.callout)
            }
            .menuStyle(.borderlessButton)
            .controlSize(.small)
            .fixedSize()
            .help(tr("Filter project files", "筛选项目文件"))
        }
    }
}

struct TransferSummary: View {
    private let readings: [TransferReading]
    private let compact: Bool

    init(readings: [TransferReading], compact: Bool) {
        self.readings = TransferViewReadingCollection.unique(readings.filter { reading in reading.url == nil })
        self.compact = compact
    }

    private var aggregate: TransferViewAggregate {
        TransferViewAggregate(readings: readings)
    }

    var body: some View {
        let summary = aggregate
        return Group {
            if summary.isEmpty { emptyContent } else { summaryContent(summary) }
        }
        .padding(.horizontal, compact ? 12 : 20)
        .padding(.vertical, compact ? 10 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryContent(_ summary: TransferViewAggregate) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            HStack(alignment: .center, spacing: 8) {
                Label(tr("iCloud Drive", "iCloud 云盘"), systemImage: "icloud.fill")
                    .font(compact ? Font.headline : Font.title3.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 6)
                TransferViewStatusBadge(state: summary.state, direction: summary.direction, compact: compact)
            }

            TransferViewProgressBar(ratio: summary.progressRatio, state: summary.state)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: summary.bytesText)
                    .font(compact ? Font.callout.monospacedDigit() : Font.body.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Spacer(minLength: 6)
                if let percentText = summary.percentText {
                    Text(verbatim: percentText)
                        .font(compact ? Font.callout.weight(.semibold).monospacedDigit() : Font.body.weight(.semibold).monospacedDigit())
                        .fixedSize()
                }
            }

            Divider()

            HStack(alignment: .top, spacing: compact ? 10 : 16) {
                TransferViewSummaryMetric(title: tr("Speed", "速度"), value: summary.speedText)
                Divider().frame(height: compact ? 30 : 34)
                TransferViewSummaryMetric(title: tr(compact ? "Batch total" : "Batch items · not remaining", "批次总项数 · 非剩余"), value: summary.itemCountText)
            }
        }
    }

    private var emptyContent: some View {
        HStack(spacing: 10) {
            Image(systemName: "icloud")
                .font(compact ? Font.title3 : Font.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("No progress reported", "iCloud 暂未报告传输进度")).font(compact ? Font.callout.weight(.medium) : Font.body.weight(.medium))
                Text(tr("No reading does not mean sync is complete.", "没有进度数据不代表同步已完成。")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct FileTransferRow: View {
    private let reading: TransferReading

    init(reading: TransferReading) {
        self.reading = reading
    }

    var body: some View {
        let readout = TransferViewReadout(reading: reading)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: reading.url == nil ? "globe" : "doc.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(readout.state.tint)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(readout.displayName)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(readout.titleHelp)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                TransferViewStatusBadge(state: readout.state, direction: readout.direction, compact: true)
                if let candidate = readout.revealCandidate {
                    TransferRevealButton(url: candidate)
                }
            }

            TransferViewProgressBar(ratio: readout.progressRatio, state: readout.state).padding(.leading, 32)
            metadata(readout).padding(.leading, 32)

            if readout.state == .stalled {
                Label(tr("No progress is being reported.", "未检测到传输进度。"), systemImage: "pause.circle")
                .font(.caption)
                .foregroundStyle(.orange)
                .padding(.leading, 32)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metadata(_ readout: TransferViewReadout) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                Text(verbatim: readout.bytesText)
                if let percentText = readout.percentText {
                    Text(verbatim: "·").foregroundStyle(.tertiary)
                    Text(verbatim: percentText).foregroundStyle(.primary)
                }
                Text(verbatim: "·").foregroundStyle(.tertiary)
                Text(verbatim: "\(tr("Speed", "速度")) \(readout.speedText)")
                if let itemCountText = readout.itemCountText {
                    Text(verbatim: "·").foregroundStyle(.tertiary)
                    Text(verbatim: "\(tr("TOTAL ITEMS", "总项目数")) \(itemCountText)")
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: readout.bytesText)
                    if let percentText = readout.percentText {
                        Text(verbatim: "·").foregroundStyle(.tertiary)
                        Text(verbatim: percentText).foregroundStyle(.primary)
                    }
                }
                HStack(spacing: 6) {
                    Text(verbatim: "\(tr("Speed", "速度")) \(readout.speedText)")
                    if let itemCountText = readout.itemCountText {
                        Text(verbatim: "·").foregroundStyle(.tertiary)
                        Text(verbatim: "\(tr("TOTAL ITEMS", "总项目数")) \(itemCountText)")
                    }
                }
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }
}

private enum TransferViewDirection: Hashable {
    case upload
    case download
}

private struct TransferRevealButton: View {
    let url: URL
    @State private var exists = false

    var body: some View {
        Group {
            if exists {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Image(systemName: "folder").imageScale(.medium)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .foregroundStyle(.secondary)
                .help(tr("Reveal in Finder", "在 Finder 中显示"))
                .accessibilityLabel(Text(tr("Reveal in Finder", "在 Finder 中显示")))
            }
        }
        .task(id: url) {
            exists = false
            let path = url.path
            let found = await Task.detached(priority: .utility) {
                FileManager.default.fileExists(atPath: path)
            }.value
            guard !Task.isCancelled else { return }
            exists = found
        }
    }
}

private enum TransferViewState: Equatable {
    case waiting
    case active
    case error
    case completed
    case stalled
    case indeterminate

    func label(direction: TransferViewDirection?) -> String {
        switch self {
        case .waiting: return tr("Waiting", "等待中")
        case .active:
            if direction == .upload { return tr("Uploading", "正在上传") }
            if direction == .download { return tr("Downloading", "正在下载") }
            return tr("Active", "进行中")
        case .error: return tr("Error", "错误")
        case .completed: return tr("Transfer finished", "传输结束")
        case .stalled: return tr("No recent progress", "暂未见进展")
        case .indeterminate: return tr("Indeterminate", "状态未知")
        }
    }

    func symbol(direction: TransferViewDirection?) -> String {
        switch self {
        case .waiting: return "clock"
        case .active:
            if direction == .upload { return "arrow.up.circle.fill" }
            if direction == .download { return "arrow.down.circle.fill" }
            return "arrow.up.arrow.down.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .completed: return "checkmark.circle.fill"
        case .stalled: return "pause.circle.fill"
        case .indeterminate: return "ellipsis.circle"
        }
    }

    var tint: Color {
        switch self {
        case .waiting: return .secondary
        case .active: return .accentColor
        case .error: return .red
        case .completed: return .green
        case .stalled: return .orange
        case .indeterminate: return .secondary
        }
    }

    var activityPriority: Int {
        switch self {
        case .active: return 0
        case .waiting: return 1
        case .stalled: return 2
        case .error: return 3
        case .indeterminate: return 4
        case .completed: return 5
        }
    }
}

private enum TransferViewStateResolver {
    static func state(for reading: TransferReading) -> TransferViewState {
        let status = reading.status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if reading.stalled && status != "error" { return .stalled }
        switch status {
        case "waiting": return .waiting
        case "active": return .active
        case "error": return .error
        case "completed": return .completed
        default: return .indeterminate
        }
    }
}

private enum TransferViewReadingCollection {
    static func unique(_ readings: [TransferReading]) -> [TransferReading] {
        var identifiers = Set<String>()
        identifiers.reserveCapacity(readings.count)
        var unique = readings.filter { $0.id.isEmpty || identifiers.insert($0.id).inserted }
        // Preserve distinct anonymous readings when SwiftUI uses the reading ID as its row identity.
        for index in unique.indices where unique[index].id.isEmpty {
            var id = "anonymous:\(index)"
            while !identifiers.insert(id).inserted { id.append("_") }
            unique[index].id = id
        }
        return unique
    }
}

private enum TransferViewFormatting {
    static func progressRatio(completed: Int64, total: Int64) -> Double? {
        guard total > 0 else { return nil }
        let rawRatio = Double(max(Int64(0), completed)) / Double(total)
        return min(max(rawRatio, 0), 1)
    }

    static func percent(_ ratio: Double) -> String {
        let percentage = Int((min(max(ratio, 0), 1) * 100).rounded(.toNearestOrAwayFromZero))
        return "\(percentage)%"
    }

    static func bytes(_ count: Int64) -> String {
        if count <= 0 {
            return tr("0 bytes", "0 字节")
        }
        return ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func bytesProgress(completed: Int64, total: Int64) -> String {
        if total > 0 { return "\(bytes(completed)) / \(bytes(total))" }
        if completed > 0 { return "\(bytes(completed)) / —" }
        return "—"
    }

    static func speed(_ bytesPerSecond: Double?) -> String? {
        guard let bytesPerSecond, bytesPerSecond.isFinite, bytesPerSecond > 0 else { return nil }
        let boundedSpeed = min(bytesPerSecond, Double(Int64.max / 2))
        return bytes(Int64(boundedSpeed.rounded())) + "/s"
    }

    static func integer(_ value: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
    }
}

private struct TransferViewReadout {
    let state: TransferViewState
    let direction: TransferViewDirection
    let displayName: String
    let titleHelp: String
    let progressRatio: Double?
    let percentText: String?
    let bytesText: String
    let speedText: String
    let itemCountText: String?
    let revealCandidate: URL?

    init(reading: TransferReading) {
        state = TransferViewStateResolver.state(for: reading)
        direction = reading.uploading ? .upload : .download
        progressRatio = TransferViewFormatting.progressRatio(completed: reading.completed, total: reading.total)
        percentText = progressRatio.map { ratio in TransferViewFormatting.percent(ratio) }
        bytesText = TransferViewFormatting.bytesProgress(completed: reading.completed, total: reading.total)
        speedText = TransferViewFormatting.speed(reading.bytesPerSecond) ?? "—"
        if let itemCount = reading.itemCount {
            itemCountText = TransferViewFormatting.integer(itemCount)
        } else if reading.url == nil {
            itemCountText = "—"
        } else {
            itemCountText = nil
        }

        let name: String
        let help: String
        if let url = reading.url {
            let fileName = url.lastPathComponent
            if !fileName.isEmpty {
                name = fileName
            } else if url.isFileURL, !url.path.isEmpty {
                name = url.path
            } else if let host = url.host, !host.isEmpty {
                name = host
            } else if !url.absoluteString.isEmpty {
                name = url.absoluteString
            } else {
                name = tr("Untitled transfer", "未命名传输")
            }
            help = url.path.isEmpty ? url.absoluteString : url.path
            if url.isFileURL,
               url.host == nil || url.host?.isEmpty == true || url.host?.lowercased() == "localhost" {
                revealCandidate = url
            } else {
                revealCandidate = nil
            }
        } else {
            name = reading.uploading ? tr("Upload batch", "上传批次") : tr("Download batch", "下载批次")
            help = name
            revealCandidate = nil
        }
        displayName = name
        titleHelp = help
    }
}

private struct TransferViewAggregate {
    let readings: [TransferReading]
    let completedBytes: Int64
    let totalBytes: Int64
    let progressRatio: Double?
    let bytesPerSecond: Double?
    let itemCount: Int?
    let state: TransferViewState
    let direction: TransferViewDirection?

    init(readings: [TransferReading]) {
        self.readings = readings
        var completed: Int64 = 0
        var total: Int64 = 0
        var speedTotal: Double = 0
        var hasSpeed = false
        var itemTotal = 0
        var hasItems = false
        var hasError = false
        var hasStalled = false
        var hasActive = false
        var hasWaiting = false
        var hasActiveUpload = false
        var hasActiveDownload = false
        var allCompleted = !readings.isEmpty

        for reading in readings {
            completed += min(Int64.max - completed, max(0, reading.completed))
            total += min(Int64.max - total, max(0, reading.total))
            let readingState = TransferViewStateResolver.state(for: reading)
            if readingState != .completed {
                allCompleted = false
            }
            switch readingState {
            case .error:
                hasError = true
            case .stalled:
                hasStalled = true
            case .active:
                hasActive = true
                if reading.uploading {
                    hasActiveUpload = true
                } else {
                    hasActiveDownload = true
                }
            case .waiting:
                hasWaiting = true
            case .completed, .indeterminate:
                break
            }
            if readingState != .completed, readingState != .error, readingState != .stalled,
               let speed = reading.bytesPerSecond, speed.isFinite, speed > 0 {
                speedTotal += speed
                hasSpeed = true
            }
            if let count = reading.itemCount {
                itemTotal += min(Int.max - itemTotal, max(0, count))
                hasItems = true
            }
        }

        self.completedBytes = completed
        self.totalBytes = total
        self.progressRatio = TransferViewFormatting.progressRatio(completed: completed, total: total)
        self.bytesPerSecond = hasSpeed ? speedTotal : nil
        self.itemCount = hasItems ? itemTotal : nil
        if readings.isEmpty {
            self.state = .indeterminate
        } else if hasError {
            self.state = .error
        } else if hasStalled {
            self.state = .stalled
        } else if hasActive {
            self.state = .active
        } else if hasWaiting {
            self.state = .waiting
        } else if allCompleted {
            self.state = .completed
        } else {
            self.state = .indeterminate
        }
        if hasActiveUpload != hasActiveDownload {
            self.direction = hasActiveUpload ? .upload : .download
        } else {
            self.direction = nil
        }
    }

    var isEmpty: Bool { readings.isEmpty }

    var bytesText: String {
        TransferViewFormatting.bytesProgress(completed: completedBytes, total: totalBytes)
    }

    var speedText: String {
        TransferViewFormatting.speed(bytesPerSecond) ?? "—"
    }

    var itemCountText: String {
        guard let itemCount else { return "—" }
        return TransferViewFormatting.integer(itemCount)
    }

    var percentText: String? {
        progressRatio.map { ratio in TransferViewFormatting.percent(ratio) }
    }
}

private struct TransferViewStatusBadge: View {
    let state: TransferViewState
    let direction: TransferViewDirection?
    let compact: Bool

    var body: some View {
        Label {
            Text(state.label(direction: direction))
        } icon: {
            Image(systemName: state.symbol(direction: direction))
        }
        .font(compact ? Font.caption.weight(.medium) : Font.callout.weight(.medium))
        .foregroundStyle(state.tint)
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 4)
        .background(state.tint.opacity(0.11), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

private struct TransferViewProgressBar: View {
    let ratio: Double?
    let state: TransferViewState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clampedRatio: Double? {
        ratio.map { value in
            min(max(value, 0), 1)
        }
    }

    private var accessibilityValueText: Text {
        if let clampedRatio {
            return Text(verbatim: TransferViewFormatting.percent(clampedRatio))
        }
        return Text(tr("Indeterminate", "状态未知"))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.16))
                if let clampedRatio {
                    Capsule()
                        .fill(state == .indeterminate ? Color.accentColor : state.tint)
                        .frame(width: geometry.size.width * clampedRatio)
                        .animation(.smooth(duration: 0.35), value: clampedRatio)
                } else {
                    let segmentWidth = max(24, geometry.size.width * 0.28)
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
                        let seconds = timeline.date.timeIntervalSinceReferenceDate
                        let phase = reduceMotion ? 0.5 : (sin(seconds * 2.6) + 1) / 2
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: segmentWidth)
                            .offset(x: (geometry.size.width - segmentWidth) * phase)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(tr("Transfer progress", "传输进度")))
        .accessibilityValue(accessibilityValueText)
    }
}

private struct TransferViewSummaryMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.callout.weight(.medium).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct TransferViewEmptyState: View {
    let symbol: String
    let title: String
    let message: String
    let compact: Bool
    let actionTitle: String?
    let action: (() -> Void)?

    init(
        symbol: String,
        title: String,
        message: String,
        compact: Bool,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.compact = compact
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol)
                .font((compact ? Font.title3 : Font.title2).weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(compact ? Font.callout.weight(.medium) : Font.body.weight(.medium))
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 10 : 13)
        .frame(maxWidth: .infinity, minHeight: compact ? 68 : 86, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.12), lineWidth: 1)
        }
    }
}
