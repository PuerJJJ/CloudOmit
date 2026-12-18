import AppKit
import CloudOmitCore
import Foundation
import SwiftUI

struct RulesView: View {
    @Binding var enabled: Set<String>
    @Binding var custom: [String]

    @State private var searchText = ""
    @State private var draftPattern = ""
    @State private var validationMessage: String?
    @FocusState private var isSearchFocused: Bool

    private struct FamilyGroup: Identifiable {
        let family: String
        let rules: [CacheRule]
        var id: String { family }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            presetBar
            searchBar
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if visibleRules.isEmpty && visibleCustomPatterns.isEmpty {
                        emptyState
                    }
                    if !visibleCustomPatterns.isEmpty {
                        customPatternsCard
                    }
                    ForEach(familyGroups) { group in
                        familyCard(group)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            Divider()
            addPatternBar
        }
        .background(Color.clear)
        .frame(minWidth: 420, idealWidth: 660, maxWidth: .infinity, minHeight: 320, idealHeight: 490, maxHeight: .infinity)
    }

    private var normalizedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var normalizedDraftPattern: String {
        draftPattern.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var visibleRules: [CacheRule] {
        let query = normalizedSearchText
        guard !query.isEmpty else { return CacheRules.all }
        return CacheRules.all.filter { rule in
            rule.pattern.localizedCaseInsensitiveContains(query)
                || rule.family.localizedCaseInsensitiveContains(query)
                || rule.id.localizedCaseInsensitiveContains(query)
        }
    }

    private var visibleCustomPatterns: [String] {
        let query = normalizedSearchText
        guard !query.isEmpty else { return custom }
        return custom.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    private var familyGroups: [FamilyGroup] {
        var order: [String] = []
        var buckets: [String: [CacheRule]] = [:]
        for rule in visibleRules {
            if buckets[rule.family] == nil {
                order.append(rule.family)
            }
            buckets[rule.family, default: []].append(rule)
        }
        return order.map { family in
            FamilyGroup(family: family, rules: buckets[family] ?? [])
        }
    }

    private var enabledBuiltInCount: Int {
        CacheRules.all.reduce(0) { count, rule in
            count + (enabled.contains(rule.id) ? 1 : 0)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 24, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundColor(.accentColor)
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(tr("Choose folders to detect", "选择要识别的目录"))
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 8)
                    Text(tr("\(enabledBuiltInCount) of \(CacheRules.all.count) enabled", "已启用 \(enabledBuiltInCount) / \(CacheRules.all.count)"))
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(.accentColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                        .fixedSize()
                }
                Text(tr("Rules detect folders. Existing matches, custom rules and items marked “Confirm first” always require review.", "规则用于识别目录。已有缓存、自定义规则和标记“先确认”的项目，都需要你确认后才会排除。"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var presetBar: some View {
        HStack(spacing: 8) {
            Label(tr("Quick presets", "一键选择"), systemImage: "bolt.fill")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            ForEach(CacheRulePreset.allCases) { preset in
                presetButton(preset)
            }
            Spacer(minLength: 8)
            if !CacheRulePreset.allCases.contains(where: { enabled == CacheRules.preset($0) }) {
                Text(tr("Custom selection", "自定义选择"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 2)
    }

    private func presetButton(_ preset: CacheRulePreset) -> some View {
        let rules = CacheRules.preset(preset)
        let active = enabled == rules
        return Button {
            enabled = rules
        } label: {
            HStack(spacing: 5) {
                if active {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                }
                Text(presetTitle(preset))
                    .font(.caption.weight(.semibold))
                Text(rules.count.formatted())
                    .font(.caption2.monospacedDigit())
                    .opacity(active ? 0.85 : 0.55)
            }
            .foregroundStyle(active ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .frame(height: 25)
            .background(
                active ? Color.accentColor : Color(nsColor: .controlBackgroundColor),
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .strokeBorder(
                        active ? Color.clear : Color(nsColor: .separatorColor).opacity(0.7),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(presetHelp(preset))
    }

    private func presetTitle(_ preset: CacheRulePreset) -> String {
        switch preset {
        case .recommended: return tr("Recommended", "推荐")
        case .enhanced: return tr("Enhanced", "加强")
        case .strongest: return tr("Strongest", "最强")
        }
    }

    private func presetHelp(_ preset: CacheRulePreset) -> String {
        switch preset {
        case .recommended:
            return tr(
                "Use the \(CacheRules.recommended.count) default, lower-risk rules. This is the same as resetting defaults and keeps custom patterns.",
                "使用 \(CacheRules.recommended.count) 条默认的低风险规则，等同恢复默认，并保留自定义规则。"
            )
        case .enhanced:
            return tr(
                "Add common dependency and build caches to Recommended. Items marked “Confirm first” still require confirmation.",
                "在推荐基础上加入常见依赖和构建缓存；标记“先确认”的项目仍然需要确认。"
            )
        case .strongest:
            return tr(
                "Enable every built-in rule, including general or ambiguous names. Confirmation rules are not made automatic.",
                "启用全部内置规则，包括通用或含义较宽的目录名；需要确认的规则不会变成自动排除。"
            )
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(tr("Search rules or ecosystems", "搜索规则或生态"), text: $searchText)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .accessibilityLabel(Text(tr("Search rules", "搜索规则")))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text(tr("Clear search", "清除搜索")))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isSearchFocused ? Color.accentColor.opacity(0.85) : Color(nsColor: .separatorColor),
                        lineWidth: isSearchFocused ? 1.5 : 1
                    )
            }
            .animation(.easeOut(duration: 0.12), value: isSearchFocused)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(
                normalizedSearchText.isEmpty
                    ? tr("No rules available", "暂无可用规则")
                    : tr("No matching rules", "没有匹配的规则"),
                systemImage: "magnifyingglass"
            )
        } description: {
            Text(
                normalizedSearchText.isEmpty
                    ? tr("Built-in and custom rules will appear here.", "内置规则和自定义规则会显示在这里。")
                    : tr("Try another pattern or ecosystem name.", "请尝试其他规则关键词或生态名称。")
            )
        } actions: {
            if !normalizedSearchText.isEmpty {
                Button(tr("Clear search", "清除搜索")) {
                    searchText = ""
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var customPatternsCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "tag.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundColor(.accentColor)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Custom patterns", "自定义规则"))
                        .font(.headline)
                    Text(tr("Manual-only additions; they never change built-in switches.", "仅作为手动补充，不会改变内置规则开关。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(
                    visibleCustomPatterns.count == custom.count
                        ? "\(custom.count)"
                        : "\(visibleCustomPatterns.count)/\(custom.count)"
                )
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.12), in: Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()
            ForEach(visibleCustomPatterns.indices, id: \.self) { index in
                let pattern = visibleCustomPatterns[index]
                HStack(spacing: 10) {
                    Image(systemName: "doc.text")
                        .foregroundStyle(.secondary)
                        .frame(width: 20)
                    Text(pattern)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Button(role: .destructive) {
                        deleteCustomPattern(pattern)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help(tr("Delete this custom pattern", "删除此自定义规则"))
                    .accessibilityLabel(Text(tr("Delete", "删除") + " " + pattern))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                if index < visibleCustomPatterns.count - 1 {
                    Divider()
                        .padding(.leading, 44)
                }
            }
        }
        .rulesCardSurface()
    }

    private func familyCard(_ group: FamilyGroup) -> some View {
        let enabledCount = group.rules.reduce(0) { count, rule in
            count + (enabled.contains(rule.id) ? 1 : 0)
        }
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: familySymbol(for: group.family))
                    .font(.system(size: 13, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundColor(.accentColor)
                    .frame(width: 20)
                Text(familyTitle(for: group.family))
                    .font(.headline)
                Spacer(minLength: 8)
                Text("\(enabledCount)/\(group.rules.count)")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                    .accessibilityLabel(Text(tr("\(enabledCount) of \(group.rules.count) enabled", "已启用 \(enabledCount) / \(group.rules.count)")))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Divider()
            ForEach(group.rules.indices, id: \.self) { index in
                let rule = group.rules[index]
                ruleRow(rule)
                if index < group.rules.count - 1 {
                    Divider()
                        .padding(.leading, 44)
                }
            }
        }
        .rulesCardSurface()
    }

    private func ruleRow(_ rule: CacheRule) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(rule.pattern)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if rule.requiresConfirmation {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(tr("Confirm first", "先确认"))
                    }
                    .font(.caption.weight(.medium))
                    .foregroundColor(.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.13), in: Capsule())
                    .help(tr("CloudOmit asks for confirmation before excluding this type of cache.", "排除此类缓存前，CloudOmit 会先请求确认。"))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(tr("Requires confirmation before exclusion", "排除前需要确认")))
                }
            }
            Spacer(minLength: 12)
            Toggle(rule.pattern, isOn: enabledBinding(for: rule))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(.accentColor)
                .accessibilityLabel(Text(rule.pattern))
                .accessibilityHint(
                    Text(
                        rule.requiresConfirmation
                            ? tr("Exclusion requires confirmation.", "排除前会请求确认。")
                            : tr("Toggles this exclusion rule.", "开启或关闭此排除规则。")
                    )
                )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, rule.requiresConfirmation ? 9 : 8)
        .help(rule.enabledByDefault ? tr("Enabled by default", "默认启用") : tr("Disabled by default", "默认关闭"))
    }

    private var addPatternBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .foregroundColor(.accentColor)
                Text(tr("Custom pattern", "自定义规则"))
                    .font(.subheadline.weight(.medium))
                    .fixedSize()
                TextField(tr("Folder pattern, e.g. tool-cache-*", "目录名通配符，例如 tool-cache-*"), text: $draftPattern)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        if !normalizedDraftPattern.isEmpty {
                            addCustomPattern()
                        }
                    }
                    .onChange(of: draftPattern) { _, _ in
                        if validationMessage != nil {
                            validationMessage = nil
                        }
                    }
                Button(tr("Add", "添加")) {
                    addCustomPattern()
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentColor)
                .disabled(normalizedDraftPattern.isEmpty)
            }
            if let validationMessage {
                Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Text(tr("Invalid pattern", "规则无效") + ": " + validationMessage))
            } else {
                Text(tr("One folder name. Use * or ? for wildcards. Confirmation is always required.", "填写单层目录名，可使用 * 或 ?。自定义目录始终需要确认。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func enabledBinding(for rule: CacheRule) -> Binding<Bool> {
        Binding(
            get: {
                enabled.contains(rule.id)
            },
            set: { isEnabled in
                if isEnabled {
                    enabled.insert(rule.id)
                } else {
                    enabled.remove(rule.id)
                }
            }
        )
    }

    private func familyTitle(for family: String) -> String {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? tr("Other", "其他") : trimmed
    }

    private func familySymbol(for family: String) -> String {
        let name = family.lowercased()
        if name.contains("apple") || name.contains("mac") || name.contains("ios")
            || name.contains("system") || name.contains("苹果") || name.contains("系统") {
            return "apple.logo"
        }
        if name.contains("browser") || name.contains("chrome") || name.contains("safari")
            || name.contains("firefox") || name.contains("edge") || name.contains("浏览器") {
            return "globe"
        }
        if name.contains("developer") || name.contains("xcode") || name.contains("swift")
            || name.contains("compiler") || name.contains("开发") {
            return "hammer.fill"
        }
        if name.contains("adobe") || name.contains("creative") || name.contains("design")
            || name.contains("photo") || name.contains("创意") || name.contains("设计") {
            return "paintbrush.fill"
        }
        if name.contains("microsoft") || name.contains("office") || name.contains("word")
            || name.contains("excel") || name.contains("办公") {
            return "doc.text.fill"
        }
        if name.contains("mail") || name.contains("outlook") || name.contains("邮件") {
            return "envelope.fill"
        }
        if name.contains("game") || name.contains("steam") || name.contains("游戏") {
            return "gamecontroller.fill"
        }
        if name.contains("media") || name.contains("video") || name.contains("audio")
            || name.contains("music") || name.contains("媒体") || name.contains("音视频") {
            return "play.rectangle.fill"
        }
        if name.contains("terminal") || name.contains("shell") || name.contains("command")
            || name.contains("终端") {
            return "terminal.fill"
        }
        return "shippingbox.fill"
    }

    private func addCustomPattern() {
        let pattern = normalizedDraftPattern
        if let error = customPatternError(for: pattern) {
            validationMessage = error
            return
        }
        custom.append(pattern)
        draftPattern = ""
        validationMessage = nil
    }

    private func deleteCustomPattern(_ pattern: String) {
        if let index = custom.firstIndex(of: pattern) {
            custom.remove(at: index)
        }
    }

    private func customPatternError(for pattern: String) -> String? {
        if pattern.isEmpty {
            return tr("Enter a folder name pattern.", "请输入目录名模式。")
        }
        if pattern.count > 64 {
            return tr("Keep patterns to 64 characters or fewer.", "规则不能超过 64 个字符。")
        }
        if pattern.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:")) != nil {
            return tr("Use a leaf folder name only; path separators are not allowed.", "仅填写目录名，不能包含路径分隔符。")
        }
        if pattern.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            return tr("Remove control characters from the pattern.", "请移除规则中的控制字符。")
        }
        if pattern.rangeOfCharacter(from: CharacterSet(charactersIn: "[]{}<>|\"")) != nil {
            return tr("Use only * and ? as wildcard characters.", "通配符只能使用 * 和 ?。")
        }
        let literalCharacters = pattern.filter { character in
            character != "*" && character != "?"
        }
        let significantCharacters = literalCharacters.filter { character in
            character.isLetter || character.isNumber
        }
        if significantCharacters.count < 2 {
            return tr("This pattern is too broad. Add at least two literal characters.", "该规则过于宽泛，请至少加入两个明确字符。")
        }
        let hasLeadingWildcard = pattern.first == "*" || pattern.first == "?"
        let hasTrailingWildcard = pattern.last == "*" || pattern.last == "?"
        if hasLeadingWildcard && hasTrailingWildcard && significantCharacters.count < 4 {
            return tr("Use a more specific folder name pattern instead of surrounding a short fragment with wildcards.", "请写得更具体，不要用通配符包住过短的关键词。")
        }
        if custom.contains(where: { $0.caseInsensitiveCompare(pattern) == .orderedSame }) {
            return tr("This custom pattern already exists.", "该自定义规则已存在。")
        }
        if CacheRules.all.contains(where: { $0.pattern.caseInsensitiveCompare(pattern) == .orderedSame }) {
            return tr("This pattern is already included in built-in rules.", "内置规则中已包含此模式。")
        }
        return nil
    }
}

private extension View {
    func rulesCardSurface() -> some View {
        panelSurface(cornerRadius: 10)
    }
}
