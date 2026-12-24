import AppKit
import SwiftUI

struct SettingsSheetView: View {
    @ObservedObject var store: DeckStore
    let multitouchStatus: MultitouchStatusSnapshot
    let onClose: () -> Void

    @State private var selectedTab: SettingsTab = .appsVisibility
    @State private var appFilterText: String = ""
    @State private var orderedAppIDs: [String] = []
    @State private var launchAtLogin: Bool = LaunchAtLoginManager.isEnabled
    @State private var statusBanner: String? = nil

    enum SettingsTab: String, CaseIterable {
        case appsVisibility = "应用显示"
        case preferences = "偏好设置"
    }

    private var displayedApps: [AppItem] {
        let base: [AppItem]
        if orderedAppIDs.isEmpty {
            base = computeInitialOrder()
        } else {
            let existing = orderedAppIDs.compactMap { store.appsByID[$0] }
            let existingSet = Set(existing.map(\.id))
            let extras = store.appsByID.values
                .filter { !existingSet.contains($0.id) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            base = existing + extras
        }

        let q = appFilterText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return base }
        return base.filter { $0.matches(query: q) }
    }

    private func computeInitialOrder() -> [AppItem] {
        store.appsByID.values.sorted { lhs, rhs in
            let lhsHidden = store.hiddenAppIDs.contains(lhs.id)
            let rhsHidden = store.hiddenAppIDs.contains(rhs.id)
            if lhsHidden != rhsHidden {
                return !lhsHidden // Visible first, hidden below
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Single Unified Header Row: Segmented Tabs (left) + Search Box (middle) + Close Button (right)
            HStack(spacing: 12) {
                Picker("", selection: $selectedTab) {
                    ForEach(SettingsTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 176)

                if selectedTab == .appsVisibility {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 12))
                        TextField("搜索应用", text: $appFilterText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                        if !appFilterText.isEmpty {
                            Button { appFilterText = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .font(.system(size: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.07)))
                } else {
                    Spacer()
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("关闭 (Esc)")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider().opacity(0.35)

            if selectedTab == .appsVisibility {
                appsVisibilityTab
            } else {
                preferencesTab
            }
        }
        .frame(width: 620, height: 500)
        .background(
            VisualEffectView(material: .popover, blendingMode: .withinWindow)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.28), radius: 24, x: 0, y: 10)
        .onAppear {
            orderedAppIDs = computeInitialOrder().map(\.id)
        }
    }

    private let visibilityGridColumns: [GridItem] = Array(
        repeating: GridItem(.flexible(), spacing: 10),
        count: 5
    )

    // MARK: - Tab 1: Unified App Show/Hide Grid

    private var appsVisibilityTab: some View {
        VStack(spacing: 0) {
            if displayedApps.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 28))
                        .foregroundStyle(.tertiary)
                    Text("没有匹配的应用")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: visibilityGridColumns, spacing: 10) {
                        ForEach(displayedApps) { item in
                            let isVisible = !store.hiddenAppIDs.contains(item.id)
                            VisibilityGridTile(item: item, isVisible: isVisible) {
                                if isVisible {
                                    store.hideApp(item.id)
                                } else {
                                    store.unhideApp(item.id)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                }
            }

            Divider().opacity(0.35)

            // Clean Footer Bar aligned with content edges
            HStack(spacing: 10) {
                Text("已显示 \(store.visibleAppsCount) · 已隐藏 \(store.hiddenApps.count)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                Spacer()

                Button("隐藏系统实用工具") {
                    store.hideAllSystemUtilities()
                }
                .controlSize(.small)

                Button("全部显示") {
                    store.unhideAll()
                }
                .controlSize(.small)
                .disabled(store.hiddenApps.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
        }
    }

    // MARK: - Tab 2: Preferences

    private var preferencesTab: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Section 1: Four-finger pinch gesture
                    settingsCard(title: "触控板手势唤起", icon: "hand.pinch") {
                        settingsToggleRow("启用四指捏合唤起 / 展开关闭", isOn: Binding(
                            get: { store.settings.fourFingerPinchEnabled },
                            set: { value in store.updateSettings { $0.fourFingerPinchEnabled = value } }
                        ))

                        Divider().opacity(0.22)

                        HStack {
                            Text("触控板状态")
                            Spacer()
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(multitouchStatus.deviceCount > 0 ? Color.green : Color.orange)
                                    .frame(width: 7, height: 7)
                                Text(multitouchStatus.deviceCount > 0
                                     ? "已连接 \(multitouchStatus.deviceCount) 个触控板"
                                     : "未检测到内置/妙控触控板")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Divider().opacity(0.22)

                        HStack {
                            Text("手势灵敏度")
                            Spacer()
                            Picker("", selection: Binding(
                                get: { store.settings.pinchSensitivity },
                                set: { val in store.updateSettings { $0.pinchSensitivity = val } }
                            )) {
                                ForEach(PinchSensitivity.allCases) { level in
                                    Text(level.label).tag(level)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 186)
                        }

                        Divider().opacity(0.22)

                        HStack {
                            Text("触发指法")
                            Spacer()
                            Picker("", selection: Binding(
                                get: { store.settings.pinchFingerMode },
                                set: { val in store.updateSettings { $0.pinchFingerMode = val } }
                            )) {
                                ForEach(PinchFingerMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 186)
                        }
                    }

                    // Section 2: Startup & Hotkey
                    settingsCard(title: "常驻后台与快捷键", icon: "bolt.fill") {
                        settingsToggleRow("开机自动启动并常驻后台", isOn: Binding(
                            get: { launchAtLogin },
                            set: { enabled in
                                let ok = LaunchAtLoginManager.setEnabled(enabled)
                                launchAtLogin = LaunchAtLoginManager.isEnabled
                                statusBanner = ok
                                    ? (enabled ? "已开启开机自启" : "已关闭开机自启")
                                    : "设置开机自启失败"
                            }
                        ))

                        Divider().opacity(0.22)

                        settingsToggleRow("在顶部菜单栏显示图标", isOn: Binding(
                            get: { store.settings.showMenuBarIcon },
                            set: { value in store.updateSettings { $0.showMenuBarIcon = value } }
                        ))

                        Divider().opacity(0.22)

                        settingsToggleRow("在程序坞显示图标", isOn: Binding(
                            get: { store.settings.showDockIcon },
                            set: { value in store.updateSettings { $0.showDockIcon = value } }
                        ))

                        Divider().opacity(0.22)

                        settingsToggleRow("启用备用全局快捷键", isOn: Binding(
                            get: { store.settings.hotKeyEnabled },
                            set: { value in store.updateSettings { $0.hotKeyEnabled = value } }
                        ))

                        if store.settings.hotKeyEnabled {
                            Divider().opacity(0.22)

                            HStack {
                                Text("快捷键方案")
                                Spacer()
                                Picker("", selection: Binding(
                                    get: { store.settings.hotKeyPreset },
                                    set: { val in store.updateSettings { $0.hotKeyPreset = val } }
                                )) {
                                    ForEach(HotKeyPreset.allCases) { preset in
                                        Text(preset.label).tag(preset)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 186)
                            }
                        }
                    }

                    // Section 3: Grid & Sources
                    settingsCard(title: "网格布局与应用来源", icon: "square.grid.3x2") {
                        HStack {
                            Text("每页网格密度")
                            Spacer()
                            Picker("", selection: Binding(
                                get: { "\(store.settings.columns)x\(store.settings.rows)" },
                                set: { value in
                                    let parts = value.split(separator: "x").compactMap { Int($0) }
                                    if parts.count == 2 {
                                        store.updateSettings {
                                            $0.columns = parts[0]
                                            $0.rows = parts[1]
                                        }
                                    }
                                }
                            )) {
                                Text("6 × 4（大图标）").tag("6x4")
                                Text("7 × 4（默认）").tag("7x4")
                                Text("8 × 5（紧凑）").tag("8x5")
                            }
                            .labelsHidden()
                            .frame(width: 186)
                        }

                        Divider().opacity(0.22)

                        settingsToggleRow("扫描系统应用 (/System/Applications)", isOn: Binding(
                            get: { store.settings.includeSystemApps },
                            set: { value in store.updateSettings { $0.includeSystemApps = value } }
                        ))

                        Divider().opacity(0.22)

                        settingsToggleRow("扫描用户目录应用 (~/Applications)", isOn: Binding(
                            get: { store.settings.includeUserHomeApps },
                            set: { value in store.updateSettings { $0.includeUserHomeApps = value } }
                        ))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }

            Divider().opacity(0.35)

            // Clean Footer Bar aligned with content edges
            HStack(spacing: 8) {
                Button("重新扫描") {
                    store.rescanApps()
                    orderedAppIDs = computeInitialOrder().map(\.id)
                    statusBanner = store.lastScanSummary
                }
                .controlSize(.small)

                Button("恢复默认排序") {
                    store.resetDefaultLayout()
                    statusBanner = "已恢复默认排序"
                }
                .controlSize(.small)

                if let statusBanner {
                    Text(statusBanner)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button(role: .destructive) {
                    NSApp.terminate(nil)
                } label: {
                    Text("退出 LaunchDeck")
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
        }
    }

    private func settingsToggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .font(.system(size: 12.5))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
        }
    }
}

private struct VisibilityGridTile: View {
    let item: AppItem
    let isVisible: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 6) {
                    Image(nsImage: IconCache.shared.icon(for: item.path, size: 96))
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 44, height: 44)
                        .saturation(isVisible ? 1.0 : 0.18)
                        .opacity(isVisible ? 1.0 : 0.45)
                        .shadow(color: .black.opacity(isVisible ? 0.16 : 0.05), radius: 3, x: 0, y: 2)

                    Text(item.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isVisible ? Color.primary : Color.secondary.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 4)
                }
                .padding(.top, 10)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88, alignment: .center)

                // Top-right selection badge
                Image(systemName: isVisible ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .medium))
                    .symbolRenderingMode(isVisible ? .palette : .monochrome)
                    .foregroundStyle(
                        isVisible ? Color.white : Color.secondary.opacity(0.45),
                        isVisible ? Color.accentColor : Color.clear
                    )
                    .padding(6)
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tileFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isVisible ? Color.accentColor.opacity(0.28) : Color.clear, lineWidth: 1)
            )
            .scaleEffect(isHovering ? 1.03 : 1.0)
            .animation(.easeOut(duration: 0.14), value: isHovering)
            .animation(.easeOut(duration: 0.16), value: isVisible)
        }
        .buttonStyle(.plain)
        .help("\(item.name)（\(isVisible ? "点击隐藏" : "点击显示")）")
        .onHover { hovering in
            isHovering = hovering
        }
    }

    private var tileFill: Color {
        if isHovering {
            return isVisible ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.08)
        }
        return isVisible ? Color.accentColor.opacity(0.055) : Color.primary.opacity(0.035)
    }
}
