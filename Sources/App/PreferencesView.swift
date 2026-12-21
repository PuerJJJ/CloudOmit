import AppKit
import CloudOmitCore
import Combine
import FinderSync
import ServiceManagement
import SwiftUI
import UserNotifications

private let cloudOmitReleasesURL = URL(string: "https://github.com/PuerJJJ/CloudOmit/releases")!

private enum LanguageChoice: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case chinese = "zh"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            return tr("System Default", "跟随系统")
        case .english:
            return tr("English", "English")
        case .chinese:
            return tr("简体中文", "简体中文")
        }
    }
}

private enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            return tr("System", "跟随系统")
        case .light:
            return tr("Light", "浅色")
        case .dark:
            return tr("Dark", "深色")
        }
    }
}

private enum MenuMetricChoice: String, CaseIterable, Identifiable {
    case combined
    case icon
    case percent
    case speed
    case items

    var id: String { rawValue }

    var title: String {
        switch self {
        case .combined:
            return tr("Speed + % + Items (Default)", "速度 + 百分比 + 数量（默认）")
        case .icon:
            return tr("Icon Only", "仅图标")
        case .percent:
            return tr("Percentage", "百分比")
        case .speed:
            return tr("Transfer Speed", "传输速度")
        case .items:
            return tr("Item Count", "项目数量")
        }
    }
}

private enum VisualStyleChoice: String, CaseIterable, Identifiable {
    case glass
    case classic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .glass:
            return tr("Translucent Glass (Default)", "透明玻璃（默认）")
        case .classic:
            return tr("Classic Opaque", "经典纯色")
        }
    }
}

private struct PreferenceStatusLabel: View {
    let title: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(color)
            Text(title)
                .foregroundStyle(color)
                .fontWeight(.medium)
        }
    }
}

private struct PreferenceNotice: View {
    let symbol: String
    let text: String
    let tint: Color
    let emphasizesText: Bool

    init(symbol: String, text: String, tint: Color, emphasizesText: Bool = false) {
        self.symbol = symbol
        self.text = text
        self.tint = tint
        self.emphasizesText = emphasizesText
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 16)
            Text(text)
                .font(.callout)
                .foregroundStyle(emphasizesText ? Color.primary : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct PreferencesView: View {
    @Binding var backup: BackupMode
    @Binding var language: String
    @Binding var appearance: String
    @Binding var visualStyle: String
    @Binding var menuMetric: String
    @Binding var notifications: Bool

    var body: some View {
        Form {
            GeneralPreferencesSection(language: $language, appearance: $appearance, visualStyle: $visualStyle, menuMetric: $menuMetric)
            BackupPreferencesSection(backup: $backup)
            LoginItemPreferencesSection()
            NotificationPreferencesSection(notifications: $notifications)
            FinderExtensionPreferencesSection()
            PermissionsHelpPreferencesSection()
            AboutPreferencesSection()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .panelSurface(cornerRadius: 18)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct GeneralPreferencesSection: View {
    @Binding var language: String
    @Binding var appearance: String
    @Binding var visualStyle: String
    @Binding var menuMetric: String

    var body: some View {
        Section {
            Picker(selection: $language) {
                ForEach(LanguageChoice.allCases) { choice in
                    Text(choice.title).tag(choice.rawValue)
                }
            } label: {
                Label(tr("Language", "语言"), systemImage: "globe")
            }
            .pickerStyle(.menu)

            Picker(selection: $appearance) {
                ForEach(AppearanceChoice.allCases) { choice in
                    Text(choice.title).tag(choice.rawValue)
                }
            } label: {
                Label(tr("Appearance", "外观"), systemImage: "circle.lefthalf.filled")
            }
            .pickerStyle(.menu)

            Picker(selection: $visualStyle) {
                ForEach(VisualStyleChoice.allCases) { choice in
                    Text(choice.title).tag(choice.rawValue)
                }
            } label: {
                Label(tr("Window Material", "窗口材质"), systemImage: "drop.halffull")
            }
            .pickerStyle(.menu)

            Picker(selection: $menuMetric) {
                ForEach(MenuMetricChoice.allCases) { choice in
                    Text(choice.title).tag(choice.rawValue)
                }
            } label: {
                Label(tr("Menu Bar Display", "菜单栏显示"), systemImage: "chart.bar")
            }
            .pickerStyle(.menu)

            Text(tr(
                "Glass makes the window translucent and lets the desktop show through behind frosted cards. If Reduce Transparency is enabled in macOS Accessibility settings, CloudOmit automatically uses the opaque appearance.",
                "透明玻璃会让窗口透出桌面背景，卡片使用磨砂玻璃材质。若在 macOS“辅助功能”中开启了“降低透明度”，CloudOmit 会自动改用不透明外观。"
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        } header: {
            Text(tr("General", "通用"))
        }
    }
}

private struct BackupPreferencesSection: View {
    @Binding var backup: BackupMode
    @State private var backupFolderExists = false

    private var displayedBackupPath: String {
        #if DEBUG
        if ProcessInfo.processInfo.environment["CLOUDOMIT_PREVIEW"] != nil {
            return "/Users/example/Library/Application Support/CloudOmit/Backups"
        }
        #endif
        return BackupStore.directory.path
    }

    var body: some View {
        Section {
            Picker(selection: $backup) {
                ForEach(BackupMode.allCases, id: \.self) { mode in
                    Text(title(for: mode)).tag(mode)
                }
            } label: {
                Label(tr("Backup Mode", "备份方式"), systemImage: "externaldrive")
            }
            .pickerStyle(.segmented)

            PreferenceNotice(
                symbol: backup == .off ? "exclamationmark.triangle.fill" : "info.circle.fill",
                text: detail(for: backup),
                tint: backup == .off ? .orange : .secondary,
                emphasizesText: backup == .off
            )

            LabeledContent {
                Button {
                    openBackupFolder()
                } label: {
                    Label(
                        backupFolderExists ? tr("Open Folder", "打开文件夹") : tr("Not Created Yet", "尚未创建"),
                        systemImage: "folder"
                    )
                }
                .disabled(!backupFolderExists)
                .help(
                    backupFolderExists
                        ? tr("Open the local backup folder in Finder.", "在访达中打开本地备份文件夹。")
                        : tr("The backup folder is created after the first backup.", "首次备份后才会创建备份文件夹。")
                )
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(tr("Local Backup Folder", "本地备份文件夹"), systemImage: "folder")
                    Text(displayedBackupPath)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(displayedBackupPath)
                }
            }
        } header: {
            Text(tr("Backup", "备份"))
        } footer: {
            Text(tr(
                "Backups can contain folder names and paths. Keep this folder private, and keep an independent backup of important work.",
                "备份可能包含文件夹名称和路径。请妥善保管此文件夹，并为重要工作保留独立备份。"
            ))
        }
        .onAppear {
            refreshBackupFolderState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshBackupFolderState()
        }
    }

    private func refreshBackupFolderState() {
        let exists = FileManager.default.fileExists(atPath: BackupStore.directory.path)
        if exists != backupFolderExists {
            backupFolderExists = exists
        }
    }

    private func title(for mode: BackupMode) -> String {
        switch mode {
        case .off:
            return tr("Off (Default)", "关闭（默认）")
        case .manual:
            return tr("Manual", "手动")
        case .always:
            return tr("Always", "始终")
        }
    }

    private func detail(for mode: BackupMode) -> String {
        switch mode {
        case .off:
            return tr(
                "Off is the default. CloudOmit will not create a backup, so exclusions and restores may be irreversible. Keep an independent backup before changing important folders.",
                "默认关闭。CloudOmit 不会创建备份，因此排除或恢复操作可能无法撤销。更改重要目录前，请保留独立备份。"
            )
        case .manual:
            return tr(
                "CloudOmit creates a backup only when you explicitly ask for one. Changes made without a backup may not be recoverable.",
                "仅当你明确请求备份时，CloudOmit 才会创建备份。未备份的更改可能无法恢复。"
            )
        case .always:
            return tr(
                "CloudOmit creates and verifies local backups as part of its managed workflow. Backup on the same Mac is not a substitute for an independent backup.",
                "CloudOmit 会在管理工作流中自动创建并校验本地备份。同一台 Mac 上的备份不能替代独立备份。"
            )
        }
    }

    private func openBackupFolder() {
        let folder = BackupStore.directory
        let exists = FileManager.default.fileExists(atPath: folder.path)
        if exists != backupFolderExists {
            backupFolderExists = exists
        }
        guard exists else { return }
        NSWorkspace.shared.open(folder)
    }
}

private struct LoginItemPreferencesSection: View {
    @State private var loginItemStatus: SMAppService.Status = SMAppService.mainApp.status
    @State private var errorMessage: String?

    private var isRegistrationPresent: Bool {
        loginItemStatus == .enabled || loginItemStatus == .requiresApproval
    }

    private var registrationBinding: Binding<Bool> {
        Binding(
            get: { self.isRegistrationPresent },
            set: { requestedValue in
                self.updateLoginItem(enabled: requestedValue)
            }
        )
    }

    private var statusPresentation: (title: String, symbol: String, color: Color) {
        switch loginItemStatus {
        case .enabled:
            return (tr("Enabled", "已启用"), "checkmark.circle.fill", .green)
        case .requiresApproval:
            return (tr("Approval Required", "需要批准"), "exclamationmark.circle.fill", .orange)
        case .notRegistered:
            return (tr("Off", "已关闭"), "minus.circle.fill", .secondary)
        case .notFound:
            return (tr("Unavailable", "不可用"), "xmark.circle.fill", .red)
        @unknown default:
            return (tr("Unknown", "未知"), "questionmark.circle.fill", .secondary)
        }
    }

    var body: some View {
        let status = statusPresentation
        Section {
            Toggle(isOn: registrationBinding) {
                Label(tr("Open at Login", "登录时打开"), systemImage: "power")
            }
            .toggleStyle(.switch)
            .disabled(loginItemStatus == .notFound)

            LabeledContent {
                PreferenceStatusLabel(
                    title: status.title,
                    symbol: status.symbol,
                    color: status.color
                )
            } label: {
                Label(tr("Login Item Status", "登录项状态"), systemImage: "checklist")
            }

            if loginItemStatus == .requiresApproval {
                PreferenceNotice(
                    symbol: "exclamationmark.triangle.fill",
                    text: tr(
                        "Approve CloudOmit in Login Items to finish enabling it.",
                        "请在“登录项”中批准 CloudOmit，以完成启用。"
                    ),
                    tint: .orange
                )
            }

            if loginItemStatus == .notFound {
                PreferenceNotice(
                    symbol: "exclamationmark.triangle.fill",
                    text: tr(
                        "Login items are unavailable for this build. Run a signed copy of CloudOmit from Applications.",
                        "此构建无法使用登录项。请从“应用程序”运行已签名的 CloudOmit。"
                    ),
                    tint: .orange
                )
            }

            if let errorMessage = errorMessage {
                PreferenceNotice(
                    symbol: "exclamationmark.triangle.fill",
                    text: errorMessage,
                    tint: .red
                )
            }

            HStack(spacing: 8) {
                Button {
                    refreshLoginItemStatus()
                } label: {
                    Label(tr("Refresh", "刷新"), systemImage: "arrow.clockwise")
                }
                .help(tr("Refresh login item status.", "刷新登录项状态。"))

                Button {
                    SMAppService.openSystemSettingsLoginItems()
                } label: {
                    Label(tr("Login Items Settings…", "登录项设置…"), systemImage: "gearshape")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        } header: {
            Text(tr("Startup", "启动"))
        } footer: {
            Text(tr(
                "Launching at login starts CloudOmit in the menu bar; it does not enable automatic exclusion. Changes take effect at the next login.",
                "登录时启动会在菜单栏中打开 CloudOmit，但不会启用自动排除。更改将在下次登录时生效。"
            ))
        }
        .onAppear {
            _ = refreshLoginItemStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLoginItemStatus()
        }
    }

    private func updateLoginItem(enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = tr("Could not update login item: ", "无法更新登录项：") + error.localizedDescription
        }
        let refreshedStatus = SMAppService.mainApp.status
        loginItemStatus = refreshedStatus
        if enabled && (refreshedStatus == .enabled || refreshedStatus == .requiresApproval) {
            errorMessage = nil
        } else if !enabled && refreshedStatus == .notRegistered {
            errorMessage = nil
        }
    }

    @discardableResult
    private func refreshLoginItemStatus() -> SMAppService.Status {
        let refreshedStatus = SMAppService.mainApp.status
        loginItemStatus = refreshedStatus
        return refreshedStatus
    }
}

private struct NotificationPreferencesSection: View {
    @Binding var notifications: Bool
    @State private var authorizationStatus: UNAuthorizationStatus?
    @State private var isUpdatingAuthorization = false
    @State private var errorMessage: String?
    @State private var showsDeniedAlert = false

    private var notificationBinding: Binding<Bool> {
        Binding(
            get: { notifications },
            set: { requestedValue in
                updateNotifications(requestedEnabled: requestedValue)
            }
        )
    }

    var body: some View {
        Section {
            Toggle(isOn: notificationBinding) {
                Label(tr("Enable Notifications", "启用通知"), systemImage: "bell")
            }
            .toggleStyle(.switch)
            .disabled(isUpdatingAuthorization)

            LabeledContent {
                authorizationStatusView
            } label: {
                Label(tr("Permission", "权限"), systemImage: "checklist")
            }

            if authorizationStatus == .denied {
                PreferenceNotice(
                    symbol: "exclamationmark.triangle.fill",
                    text: tr(
                        "Notifications are disabled for CloudOmit in System Settings. Enable access there to allow notifications.",
                        "系统设置中已禁用 CloudOmit 的通知。请先在那里允许访问，以接收通知。"
                    ),
                    tint: .orange
                )
            }

            if let errorMessage = errorMessage {
                PreferenceNotice(
                    symbol: "exclamationmark.triangle.fill",
                    text: errorMessage,
                    tint: .red
                )
            }

            HStack(spacing: 8) {
                Button {
                    refreshAuthorizationStatus()
                } label: {
                    Label(tr("Refresh", "刷新"), systemImage: "arrow.clockwise")
                }
                .disabled(isUpdatingAuthorization)
                .help(tr("Refresh notification permission.", "刷新通知权限。"))

                Button {
                    openNotificationSettings()
                } label: {
                    Label(tr("Notification Settings…", "通知设置…"), systemImage: "gearshape")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        } header: {
            Text(tr("Notifications", "通知"))
        } footer: {
            Text(tr(
                "CloudOmit asks macOS for notification permission only when you turn this on. Permission can be changed later in System Settings.",
                "仅当你开启此选项时，CloudOmit 才会向 macOS 请求通知权限。之后可随时在系统设置中更改。"
            ))
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if authorizationStatus != nil {
                refreshAuthorizationStatus()
            }
        }
        .alert(
            tr("Notifications Are Disabled", "通知已被禁用"),
            isPresented: $showsDeniedAlert
        ) {
            Button(tr("Open System Settings", "打开系统设置")) {
                openNotificationSettings()
            }
            Button(tr("Cancel", "取消"), role: .cancel) {}
        } message: {
            Text(tr(
                "Allow CloudOmit in System Settings before enabling notifications.",
                "请先在系统设置中允许 CloudOmit 发送通知，然后再启用。"
            ))
        }
    }

    @ViewBuilder
    private var authorizationStatusView: some View {
        if isUpdatingAuthorization {
            ProgressView()
                .controlSize(.small)
        } else if let authorizationStatus = authorizationStatus {
            let presentation = authorizationPresentation(for: authorizationStatus)
            PreferenceStatusLabel(
                title: presentation.title,
                symbol: presentation.symbol,
                color: presentation.color
            )
        } else {
            Label(tr("Not Checked", "尚未检查"), systemImage: "questionmark.circle")
                .foregroundStyle(.secondary)
        }
    }

    private func authorizationPresentation(for status: UNAuthorizationStatus) -> (title: String, symbol: String, color: Color) {
        switch status {
        case .notDetermined:
            return (tr("Not Requested", "尚未请求"), "questionmark.circle.fill", .secondary)
        case .denied:
            return (tr("Denied", "已拒绝"), "xmark.circle.fill", .red)
        case .authorized:
            return (tr("Allowed", "已允许"), "checkmark.circle.fill", .green)
        case .provisional:
            return (tr("Provisional", "临时允许"), "clock.fill", .orange)
        @unknown default:
            return (tr("Unknown", "未知"), "questionmark.circle.fill", .secondary)
        }
    }

    private func isAuthorized(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional
    }

    private func updateNotifications(requestedEnabled: Bool) {
        errorMessage = nil
        if !requestedEnabled {
            notifications = false
            return
        }
        guard !isUpdatingAuthorization else { return }

        isUpdatingAuthorization = true
        Task { @MainActor in
            defer { isUpdatingAuthorization = false }
            let center = UNUserNotificationCenter.current()
            let currentSettings = await center.notificationSettings()
            authorizationStatus = currentSettings.authorizationStatus

            switch currentSettings.authorizationStatus {
            case .authorized, .provisional:
                notifications = true
            case .denied:
                notifications = false
                showsDeniedAlert = true
            case .notDetermined:
                do {
                    let granted = try await center.requestAuthorization(options: [.alert, .sound])
                    let updatedSettings = await center.notificationSettings()
                    authorizationStatus = updatedSettings.authorizationStatus
                    if granted && isAuthorized(updatedSettings.authorizationStatus) {
                        notifications = true
                    } else {
                        notifications = false
                        if updatedSettings.authorizationStatus == .denied {
                            showsDeniedAlert = true
                        }
                    }
                } catch {
                    let updatedSettings = await center.notificationSettings()
                    authorizationStatus = updatedSettings.authorizationStatus
                    notifications = false
                    errorMessage = tr("Could not request notification permission: ", "无法请求通知权限：") + error.localizedDescription
                }
            @unknown default:
                notifications = false
            }
        }
    }

    private func refreshAuthorizationStatus() {
        guard !isUpdatingAuthorization else { return }
        isUpdatingAuthorization = true
        Task { @MainActor in
            defer { isUpdatingAuthorization = false }
            let currentSettings = await UNUserNotificationCenter.current().notificationSettings()
            authorizationStatus = currentSettings.authorizationStatus
        }
    }

    private func openNotificationSettings() {
        if let identifier = Bundle.main.bundleIdentifier,
           let appSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(identifier)"),
           NSWorkspace.shared.open(appSettingsURL) {
            return
        }
        if let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(settingsURL)
        }
    }
}

private struct FinderExtensionPreferencesSection: View {
    @State private var extensionEnabled: Bool = FIFinderSyncController.isExtensionEnabled

    var body: some View {
        Section {
            LabeledContent {
                PreferenceStatusLabel(
                    title: extensionEnabled ? tr("Enabled", "已启用") : tr("Disabled", "已停用"),
                    symbol: extensionEnabled ? "checkmark.circle.fill" : "xmark.circle.fill",
                    color: extensionEnabled ? .green : .secondary
                )
            } label: {
                Label(tr("Finder Extension", "访达扩展"), systemImage: "folder")
            }

            HStack(spacing: 8) {
                Button {
                    refreshStatus()
                } label: {
                    Label(tr("Refresh", "刷新"), systemImage: "arrow.clockwise")
                }
                .help(tr("Refresh Finder extension status.", "刷新访达扩展状态。"))

                Button {
                    FIFinderSyncController.showExtensionManagementInterface()
                } label: {
                    Label(tr("Manage Extension…", "管理扩展…"), systemImage: "gearshape")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        } header: {
            Text(tr("Finder", "访达"))
        } footer: {
            Text(tr(
                "Enable CloudOmit in Finder extensions to use its Finder actions. Finder Sync is best-effort; use the main app when it is unavailable.",
                "在访达扩展中启用 CloudOmit 后即可使用访达操作。访达扩展为尽力提供的集成方式；不可用时请使用主应用。"
            ))
        }
        .onAppear {
            refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshStatus()
        }
    }

    private func refreshStatus() {
        let enabled = FIFinderSyncController.isExtensionEnabled
        if enabled != extensionEnabled {
            extensionEnabled = enabled
        }
    }
}

private struct PermissionsHelpPreferencesSection: View {
    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(tr("Folder Access", "文件夹访问权限"), systemImage: "lock.shield")
                    .font(.body.weight(.medium))
                Text(tr(
                    "macOS controls access to protected locations such as iCloud Drive, Desktop, and Documents. CloudOmit only works with folders you select and does not request extra permissions on its own.",
                    "macOS 会控制对 iCloud 云盘、桌面和文稿等受保护位置的访问。CloudOmit 仅处理你选择的文件夹，不会自行请求额外权限。"
                ))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)

            Button {
                openPrivacySettings()
            } label: {
                Label(tr("Open Files & Folders Settings…", "打开“文件与文件夹”设置…"), systemImage: "gearshape")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            LabeledContent {
                Link(destination: cloudOmitReleasesURL) {
                    Label(tr("View Releases", "查看发布页面"), systemImage: "arrow.up.right.square")
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(tr("Help & Release Notes", "帮助与发行说明"), systemImage: "questionmark.circle")
                    Text(tr(
                        "Check the latest release for setup notes and troubleshooting.",
                        "查看最新版本，了解设置说明和故障排查信息。"
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        } header: {
            Text(tr("Permissions & Help", "权限与帮助"))
        } footer: {
            Text(tr(
                "If macOS blocks a folder, allow CloudOmit in Files & Folders. Grant Full Disk Access only if CloudOmit is not listed there.",
                "如果 macOS 阻止访问文件夹，请在“文件与文件夹”中允许 CloudOmit。仅当其中未列出 CloudOmit 时，才授予“完全磁盘访问权限”。"
            ))
        }
    }

    private func openPrivacySettings() {
        if let privacyURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"),
           NSWorkspace.shared.open(privacyURL) {
            return
        }
        if let fallbackURL = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
            NSWorkspace.shared.open(fallbackURL)
        }
    }
}

private struct AboutPreferencesSection: View {
    var body: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "icloud.slash")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.gradient)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("CloudOmit", "CloudOmit"))
                        .font(.headline)
                    Text(versionText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)

            LabeledContent {
                Link(destination: cloudOmitReleasesURL) {
                    Label(tr("Releases", "发布页面"), systemImage: "arrow.up.right.square")
                }
            } label: {
                Label(tr("Release Notes", "发行说明"), systemImage: "sparkles")
            }
        } header: {
            Text(tr("About", "关于"))
        }
    }

    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let displayVersion: String
        if let version = version, !version.isEmpty {
            displayVersion = version
        } else {
            displayVersion = tr("Unknown", "未知")
        }
        if let build = build, !build.isEmpty {
            return String(format: tr("Version %@ (Build %@)", "版本 %@（构建 %@）"), displayVersion, build)
        }
        return String(format: tr("Version %@", "版本 %@"), displayVersion)
    }
}
