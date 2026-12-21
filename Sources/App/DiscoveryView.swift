import AppKit
import CloudOmitCore
import SwiftUI

func iCloudLocationTitle(_ kind: ICloudLocationKind) -> String {
    switch kind {
    case .iCloudDrive:
        return tr("iCloud Drive", "iCloud 云盘")
    case .documents:
        return tr("Documents · iCloud", "文稿 · iCloud 同步")
    case .desktop:
        return tr("Desktop · iCloud", "桌面 · iCloud 同步")
    }
}

func iCloudLocationSymbol(_ kind: ICloudLocationKind) -> String {
    switch kind {
    case .iCloudDrive:
        return "icloud.fill"
    case .documents:
        return "doc.text.fill"
    case .desktop:
        return "display"
    }
}

struct DetectedLocationButtons: View {
    @ObservedObject var workspace: Workspace

    var body: some View {
        if !workspace.iCloudLocations.isEmpty {
            HStack(spacing: 8) {
                ForEach(workspace.iCloudLocations) { location in
                    Button {
                        workspace.addProject(startingAt: location.url)
                    } label: {
                        Label(iCloudLocationTitle(location.kind), systemImage: iCloudLocationSymbol(location.kind))
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(workspace.locked || workspace.busy)
                    .help(tr("Browse this iCloud location in the project picker.", "在该 iCloud 位置中选择一个项目。"))
                }
            }
        }
    }
}

private struct DiscoveryExclusionSummary {
    let visible: [DiscoveredExclusion]
    let totalBytes: Int64
    let totalFiles: Int
}

private struct DiscoveryExclusionsList: View, Equatable {
    let items: [DiscoveredExclusion]
    let totalBytes: Int64
    let totalFiles: Int

    var body: some View {
        let preview = Array(items.prefix(4))
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "internaldrive.fill")
                .foregroundStyle(.orange)
            Text(tr(
                "\(items.count) already excluded · \(totalFiles.formatted()) files · \(sizeLabel(totalBytes))",
                "已发现 \(items.count) 个已排除目录 · \(totalFiles.formatted()) 个文件 · \(sizeLabel(totalBytes))"
            ))
            .font(.callout.weight(.medium))
        }
        VStack(spacing: 8) {
            ForEach(preview) { item in
                exclusionRow(item)
            }
        }
        if items.count > 4 {
            Text(tr(
                "And \(items.count - 4) more excluded cache folders.",
                "另有 \(items.count - 4) 个已排除缓存目录。"
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Text(tr(
            "These folders were already marked excluded in macOS. To review or restore one, add its parent project under Projects.",
            "这些目录在 macOS 中已被标记为排除。如需复核或恢复，请在“项目管理”中添加其上级项目。"
        ))
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func exclusionRow(_ item: DiscoveredExclusion) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill")
                .foregroundStyle(.orange)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.url.lastPathComponent)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(item.url.deletingLastPathComponent().path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(sizeLabel(item.bytes))
                    .font(.caption.monospacedDigit())
                Text(tr("\(item.fileCount.formatted()) files", "\(item.fileCount.formatted()) 个文件"))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help(tr("Reveal in Finder", "在访达中显示"))
            .accessibilityLabel(Text(tr("Reveal in Finder", "在访达中显示")))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct DiscoveryPanel: View {
    @ObservedObject var workspace: Workspace

    private func exclusionSummary() -> DiscoveryExclusionSummary {
        var visible: [DiscoveredExclusion] = []
        var totalBytes: Int64 = 0
        var totalFiles = 0
        for item in workspace.discoveredExclusions where !workspace.trackedPaths.contains(item.id) {
            visible.append(item)
            totalBytes += min(Int64.max - totalBytes, max(0, item.bytes))
            totalFiles += min(Int.max - totalFiles, max(0, item.fileCount))
        }
        return DiscoveryExclusionSummary(visible: visible, totalBytes: totalBytes, totalFiles: totalFiles)
    }

    var body: some View {
        let summary = exclusionSummary()
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Label(tr("Detected iCloud locations", "已自动识别 iCloud 同步位置"), systemImage: "icloud.fill")
                    .font(.headline)
                Spacer(minLength: 8)
                if workspace.discoveryBusy {
                    ProgressView()
                        .controlSize(.small)
                    Text(tr("Checking…", "正在检查…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    workspace.refreshDiscovery()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(workspace.discoveryBusy || workspace.safetyConsentPending)
                .help(tr("Refresh detected iCloud locations and existing exclusions.", "重新检测 iCloud 位置和已有排除目录。"))
                .accessibilityLabel(Text(tr("Refresh iCloud discovery", "重新检测 iCloud")))
            }

            if workspace.iCloudLocations.isEmpty {
                Text(tr(
                    "No active iCloud sync location was detected. Check that iCloud Drive is signed in and Desktop & Documents sync is enabled in System Settings.",
                    "暂未检测到正在同步的 iCloud 位置。请确认已登录 iCloud 云盘，并在系统设置中确认是否需要开启“桌面与文稿文件夹”同步。"
                ))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        ForEach(workspace.iCloudLocations) { location in
                            locationChip(location)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(workspace.iCloudLocations) { location in
                            locationChip(location)
                        }
                    }
                }
            }

            Divider().opacity(0.5)

            if workspace.discoveryBusy {
                HStack(spacing: 8) {
                    Image(systemName: "internaldrive")
                        .foregroundStyle(.secondary)
                    Text(tr("Read-only scan for caches already excluded from iCloud…", "正在只读查找已从 iCloud 排除的已知缓存目录…"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if summary.visible.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(.secondary)
                    Text(tr("No already-excluded known cache folders were found.", "未发现已标记为排除的已知缓存目录。"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else {
                DiscoveryExclusionsList(
                    items: summary.visible,
                    totalBytes: summary.totalBytes,
                    totalFiles: summary.totalFiles
                )
            }

            if workspace.discoveryIsIncomplete && !workspace.discoveryBusy {
                Label(
                    workspace.discoveryFailureCount > 0
                        ? tr("Some iCloud locations could not be read. Results may be incomplete.", "部分 iCloud 位置无法读取，检测结果可能不完整。")
                        : tr("The read-only scan reached its entry limit. Results may be incomplete.", "只读检查达到项目数上限，检测结果可能不完整。"),
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            }

            Label(tr(
                "Read-only detection: no project is added, excluded or restored automatically.",
                "只读识别：不会自动添加项目、排除或恢复任何目录。"
            ), systemImage: "lock.shield")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 18, tint: Color.cyan.opacity(0.035))
    }

    private func locationChip(_ location: ICloudLocation) -> some View {
        Button {
            workspace.addProject(startingAt: location.url)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: iCloudLocationSymbol(location.kind))
                    .foregroundStyle(Color.accentColor)
                Text(iCloudLocationTitle(location.kind))
                    .font(.callout.weight(.medium))
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.055), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(workspace.locked || workspace.busy)
        .help(tr("Choose a project inside this iCloud location.", "选择此 iCloud 位置内的一个项目。"))
    }
}
