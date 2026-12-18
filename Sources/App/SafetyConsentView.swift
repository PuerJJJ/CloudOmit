import AppKit
import SwiftUI

struct SafetyConsentView: View {
    let onAccept: () -> Void
    let onQuit: () -> Void
    var previewDesktop = false
    @State private var acknowledged: Bool
    @AppStorage("language") private var language = "system"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("visualStyle") private var visualStyle = AppVisualStyle.glass
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    init(onAccept: @escaping () -> Void, onQuit: @escaping () -> Void, previewDesktop: Bool = false, initiallyAcknowledged: Bool = false) {
        self.onAccept = onAccept
        self.onQuit = onQuit
        self.previewDesktop = previewDesktop
        _acknowledged = State(initialValue: initiallyAcknowledged)
    }

    private var glassActive: Bool {
        visualStyle == AppVisualStyle.glass && !reduceTransparency
    }

    var body: some View {
        ZStack {
            GlassBackdrop(style: visualStyle, previewDesktop: previewDesktop)
            if glassActive {
                Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.24 : 0.26)
                    .ignoresSafeArea()
            }
            VStack(alignment: .leading, spacing: 16) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        warningCard(
                            symbol: "exclamationmark.triangle.fill",
                            tint: .orange,
                            title: tr("Exclusion can remove cloud copies", "排除可能移除云端副本"),
                            detail: tr(
                                "CloudOmit asks iCloud to stop syncing chosen folders. iCloud may then remove their copies from the cloud and from other devices. Only exclude caches that can be rebuilt.",
                                "CloudOmit 会让 iCloud 停止同步所选目录。iCloud 可能随后移除云端副本和其他设备上的副本。只能排除你确定可以重新生成的缓存。"
                            )
                        )
                        warningCard(
                            symbol: "folder.badge.minus",
                            tint: .red,
                            title: tr("Never treat important data as a cache", "不要把重要数据当作缓存"),
                            detail: tr(
                                "Do not exclude source code, documents, photos, databases, .git, credentials, or anything you cannot rebuild. Automatic rules only cover known safe caches; custom rules and other folders are manual, but a wrong confirmation can still cause data loss. If you are unsure, do not use this tool.",
                                "不要排除源代码、文档、照片、数据库、.git、凭据或任何无法重建的内容。自动规则只处理已知安全缓存；自定义规则和其他目录需要手动确认，但确认错目录仍可能造成数据丢失。不确定时请不要使用本工具。"
                            )
                        )
                        warningCard(
                            symbol: "arrow.counterclockwise",
                            tint: .orange,
                            title: tr("Restore does not bring back history", "恢复不会找回历史版本"),
                            detail: tr(
                                "Restore only asks iCloud to process the current local files again. It cannot recover older versions or copies already removed. Local backups are off by default; keep an independent backup of important work.",
                                "恢复只会让 iCloud 重新处理当前本机文件，无法找回旧版本或已被移除的副本。本地备份默认关闭，请为重要工作保留独立备份。"
                            )
                        )
                        warningCard(
                            symbol: "icloud.slash",
                            tint: .secondary,
                            title: tr("This is not an iCloud repair tool", "这不是 iCloud 修复工具"),
                            detail: tr(
                                "CloudOmit cannot force an upload, repair iCloud’s background service, or make a stuck queue finish. Start with one project, review paths carefully, and leave automatic exclusion off until you understand the rules.",
                                "CloudOmit 不能强制上传、修复 iCloud 后台服务或保证卡住的队列完成。请先只添加一个项目，逐项核对路径，在理解规则前不要开启自动排除。"
                            )
                        )
                    }
                    .padding(.vertical, 2)
                }
                .clipped()
                footer
            }
            .padding(.horizontal, 26)
            .padding(.top, 38)
            .padding(.bottom, 22)
            .background(WindowSurfaceConfigurator(useGlass: glassActive))
        }
        .frame(width: 680, height: 620)
        .preferredColorScheme(theme(appearance))
        .environment(\.locale, language == "system" ? .current : Locale(identifier: language == "zh" ? "zh-Hans" : "en"))
        .id(language)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 13) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Read this before using CloudOmit", "使用 CloudOmit 前请先阅读"))
                    .font(.system(size: 22, weight: .semibold))
                Text(tr("A tool that changes iCloud sync state — not a cleanup app.", "这个工具会改变 iCloud 同步状态，不是普通清理软件。"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func warningCard(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background(Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.24 : 0.30), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.46), lineWidth: 0.7)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().opacity(0.55)
            Toggle(isOn: $acknowledged) {
                Text(tr(
                    "I have read and understood the risks. I will only exclude folders I know are rebuildable and have an independent backup of important data.",
                    "我已阅读并理解上述风险，只会排除确认可重建的目录，并已为重要数据保留独立备份。"
                ))
                .font(.callout.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)
            HStack(spacing: 10) {
                Button(tr("Quit", "退出")) { onQuit() }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(tr("I Understand — Continue", "我已理解，继续")) { onAccept() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!acknowledged)
            }
        }
    }
}
