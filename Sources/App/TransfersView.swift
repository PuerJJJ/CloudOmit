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

    private let readings: [TransferReading]
    @State private var projectMode: ProjectMode = .recent
    @State private var projectFilter: ProjectFilter = .all

    init(readings: [TransferReading]) {
        self.readings = readings
    }

    private var uniqueReadings: [TransferReading] {
        TransferViewReadingCollection.unique(readings)
    }

    private var globalReadings: [TransferReading] {
        uniqueReadings.filter { reading in reading.url == nil }
    }

    private var projectReadings: [TransferReading] {
        uniqueReadings.filter { reading in reading.url != nil }
    }

    private var displayedProjectReadings: [TransferReading] {
        let filteredReadings = projectReadings.filter { reading in
            projectFilter.includes(TransferViewStateResolver.state(for: reading))
        }
        guard projectMode == .activity else {
            return filteredReadings
        }
        return filteredReadings.enumerated().sorted { firstEntry, secondEntry in
            let firstPriority = TransferViewStateResolver.state(for: firstEntry.element).activityPriority
            let secondPriority = TransferViewStateResolver.state(for: secondEntry.element).activityPriority
            if firstPriority == secondPriority {
                return firstEntry.offset < secondEntry.offset
            }
            return firstPriority < secondPriority
        }.map { entry in entry.element }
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
                VStack(spacing: 0) {
                    ForEach(Array(globalReadings.enumerated()), id: \.offset) { entry in
                        FileTransferRow(reading: entry.element)
                            .padding(.vertical, 11)
                        if entry.offset < globalReadings.count - 1 {
                            Divider().padding(.leading, 32)
                        }
                    }
                }
            }
        }
    }

    private var projectSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            projectHeader
            if projectReadings.isEmpty {
                TransferViewEmptyState(
                    symbol: "folder",
                    title: tr("No project file activity", "暂无项目文件动态"),
                    message: tr("Transfers for local project files will appear here.", "本地项目文件的传输会显示在这里。"),
                    compact: false
                )
            } else if displayedProjectReadings.isEmpty {
                TransferViewEmptyState(
                    symbol: "line.3.horizontal.decrease.circle",
                    title: tr("No matching files", "没有符合条件的文件"),
                    message: tr("Try another filter or switch between Recent and Activity.", "请尝试其他筛选，或在“最近”和“动态”之间切换。"),
                    compact: false,
                    actionTitle: tr("Clear Filter", "清除筛选"),
                    action: { projectFilter = .all }
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(displayedProjectReadings.enumerated()), id: \.offset) { entry in
                        FileTransferRow(reading: entry.element)
                            .padding(.vertical, 11)
                        if entry.offset < displayedProjectReadings.count - 1 {
                            Divider().padding(.leading, 32)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var projectHeader: some View {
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

    private var projectTitle: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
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

    private var projectCountText: String {
        projectFilter == .all ? "\(projectReadings.count)" : "\(displayedProjectReadings.count)/\(projectReadings.count)"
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
        self.readings = TransferViewReadingCollection.unique(readings).filter { reading in reading.url == nil }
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
                if let revealURL = readout.revealURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([revealURL])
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
        return readings.filter { reading in
            guard !reading.id.isEmpty else { return true }
            return identifiers.insert(reading.id).inserted
        }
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
    let revealURL: URL?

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
               url.host == nil || url.host?.isEmpty == true || url.host?.lowercased() == "localhost",
               FileManager.default.fileExists(atPath: url.path) {
                revealURL = url
            } else {
                revealURL = nil
            }
        } else {
            name = reading.uploading ? tr("Upload batch", "上传批次") : tr("Download batch", "下载批次")
            help = name
            revealURL = nil
        }
        displayName = name
        titleHelp = help
    }
}

private struct TransferViewAggregate {
    let readings: [TransferReading]

    var isEmpty: Bool { readings.isEmpty }

    var completedBytes: Int64 {
        readings.reduce(Int64(0)) { partial, reading in partial + min(Int64.max - partial, max(0, reading.completed)) }
    }

    var totalBytes: Int64 {
        readings.reduce(Int64(0)) { partial, reading in partial + min(Int64.max - partial, max(0, reading.total)) }
    }

    var progressRatio: Double? {
        TransferViewFormatting.progressRatio(completed: completedBytes, total: totalBytes)
    }

    var bytesPerSecond: Double? {
        let speeds = readings.compactMap { reading -> Double? in
            let state = TransferViewStateResolver.state(for: reading)
            guard state != .completed, state != .error, state != .stalled,
                  let speed = reading.bytesPerSecond, speed.isFinite, speed > 0 else { return nil }
            return speed
        }
        guard !speeds.isEmpty else { return nil }
        return speeds.reduce(0) { partial, speed in partial + speed }
    }

    var itemCount: Int? {
        let counts = readings.compactMap { reading in reading.itemCount }
        guard !counts.isEmpty else { return nil }
        return counts.reduce(0) { partial, count in partial + min(Int.max - partial, max(0, count)) }
    }

    var state: TransferViewState {
        guard !readings.isEmpty else { return .indeterminate }
        let states = readings.map { reading in TransferViewStateResolver.state(for: reading) }
        if states.contains(.error) { return .error }
        if states.contains(.stalled) { return .stalled }
        if states.contains(.active) { return .active }
        if states.contains(.waiting) { return .waiting }
        if states.allSatisfy({ state in state == .completed }) { return .completed }
        return .indeterminate
    }

    var direction: TransferViewDirection? {
        let directions = Set(readings.compactMap { reading -> TransferViewDirection? in
            guard TransferViewStateResolver.state(for: reading) == .active else { return nil }
            return reading.uploading ? .upload : .download
        })
        guard directions.count == 1 else { return nil }
        return directions.first
    }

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
