import SwiftUI
import AppKit

// MARK: - 設定頁
/// 設定的分類；進到設定時，監控中心的側邊欄會換成這份清單。rawValue 會存檔，不可更動。
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, look, notifications, data, menuBar, floating, network, battery, ports
    var id: String { rawValue }

    static let groups: [(title: LocalizedStringKey, sections: [SettingsSection])] = [
        ("App", [.general, .look, .notifications, .data]),
        ("顯示在哪裡", [.menuBar, .floating]),
        ("功能", [.network, .battery, .ports])
    ]

    /// 和監控中心同名的分類沿用那一頁的名稱、圖示與顏色。
    private var tab: MainTab? {
        switch self {
        case .network: return .network
        case .battery: return .battery
        case .ports: return .ports
        default: return nil
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .general: return "一般"
        case .look: return "外觀"
        case .notifications: return "通知"
        case .data: return "資料"
        case .menuBar: return "選單列"
        case .floating: return "懸浮視窗"
        case .network, .battery, .ports: return tab?.title ?? ""
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .look: return "paintbrush.fill"
        case .notifications: return "bell.fill"
        case .data: return "archivebox.fill"
        case .menuBar: return "menubar.rectangle"
        case .floating: return "pip.fill"
        case .network, .battery, .ports: return tab?.symbol ?? ""
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .look: return .blue
        case .notifications: return .red
        case .data: return .brown
        case .menuBar: return .indigo
        case .floating: return .purple
        case .network, .battery, .ports: return tab?.color ?? .gray
        }
    }
}

struct SettingsDetailView: View {
    @Bindable var monitor: SystemMonitor
    @ObservedObject private var helper = PrivilegedHelperManager.shared
    @State private var pendingReset: RecordReset?
    @State private var showsHelp = false
    @State private var exportError: String?
    @State private var notchMessage: String?
    @State private var notchApplied = NotchWallpaper.isApplied
    @AppStorage("settingsSection") private var section: SettingsSection = .general

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                PageHeader(title: section.title, symbol: section.symbol, color: section.color)
                Spacer(minLength: 0)
                if !helpTopics.isEmpty { helpButton }
            }
            // 表單在寬的視窗裡會置中（區塊最寬 704），標題跟著對齊。
            .frame(maxWidth: 688)
            .padding(.horizontal, Metrics.pagePadding)
            .frame(maxWidth: .infinity)
            .padding(.top, Metrics.pagePadding)

            // 排列畫面固定在上方，往下捲動調整樣式時也看得到變化。
            if section == .menuBar {
                BarArrangeView(monitor: monitor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .cardSurface(cornerRadius: 10, fill: 0.06)
                    // 和下方表單的區塊同寬；表單太寬時會置中。
                    .frame(maxWidth: 704)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .frame(maxWidth: .infinity)
                    // 拖動中的小工具超出範圍時，不要被下方的表單蓋住。
                    .zIndex(1)
            }

            Form {
                switch section {
                case .general: generalSections
                case .look: lookSections
                case .notifications: notificationSections
                case .data: dataSections
                case .menuBar: menuBarSections
                case .floating: floatingSections
                case .network: networkSections
                case .battery: batterySections
                case .ports: portSections
                }
            }
            .formStyle(.grouped)
            .toggleStyle(SettingsSwitchStyle())
            // 換分類時從頂端開始。
            .id(section)
        }
    }

    /// 說明平常收在標題右邊的問號按鈕裡；警告與狀態仍直接顯示在頁面上。
    private var helpButton: some View {
        HelpLink { showsHelp.toggle() }
            .popover(isPresented: $showsHelp, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(helpTopics.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(helpTopics[index].title).fontWeight(.semibold)
                            Text(helpTopics[index].text).foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 320, alignment: .leading)
                .padding(16)
            }
    }

    /// 目前這一頁的說明；沒有顯示的功能不列。
    private var helpTopics: [(title: LocalizedStringKey, text: LocalizedStringKey)] {
        switch section {
        case .general:
            return [
                ("語言", "桌面小工具也會跟著使用這個語言。"),
                ("鍵盤快捷鍵", "按一下後輸入組合鍵（需包含 ⌘、⌥ 或 ⌃）；按 Esc 取消。小工具沒放在選單列時，會改開監控中心裡對應的那一頁。")
            ]
        case .look:
            return [
                ("玻璃質感", "小視窗、懸浮視窗與監控中心改用系統的玻璃材質，會透出後方的內容"),
                ("抹黑劉海", "只會改變目前桌面空間的桌布，原本的桌布會記下來，可以隨時還原。更換桌布後再按一次「重新產生」。")
            ]
        case .notifications:
            return (monitor.notifyLowBattery ? [("低電量通知", "使用電池時，電量每降到一個選取的百分比就提醒一次；接上電源後重新計算。")] : [])
                + [("裝置與連接埠", "接上時說明連線速度與線材規格；線材限制了速度時會播放提示音。")]
        case .data:
            return [
                ("匯出", "CSV 包含電量、充電功率、電池健康、睡眠耗電與 App 數據用量。診斷報告給回報問題用，不含 Wi‑Fi 名稱、IP、MAC 位址、序號、磁碟名稱與 App 名稱。"),
                ("重置紀錄", "按下後會先說明清除的內容，確認後才重置。")
            ]
        case .menuBar:
            return [("排列", "一個框就是選單列上的一個項目，可以有好幾組。拖動小工具：放進同一個框就合併，放到框外就自成一個；合併的框可以拖左邊的把手整組移動，也可以按右鍵選擇。要和其他 App 的圖示換位置，請按住 ⌘ 直接在選單列上拖動。"),
                    ("樣式", "直條：左邊的直條是用量；數字平常是單色，偏高時才和直條一起變成橘色或紅色。可一次套用全部，或依各組與單一小工具分別設定。")]
                + [("顯示時機", "選「收進箭頭」的小工具平常不顯示，選單列會多一個箭頭，按一下展開、再按一下收起；展開時，其他暫時沒出現的小工具也會一起顯示。「偏高時」和小工具變色的時機相同，電量低是「圖示變紅的電量」。狀況持續幾秒才會出現，恢復後約 20 秒收起。"),
                   ("自動切換排列", "依外接螢幕或電源換成另一組，排列、樣式和顯示時機都分開記住；圖示顏色和變紅的電量兩組共用。在最上方選要調整哪一組，選單列會先換成那一組讓你看效果，離開這一頁就恢復。")]
                + (monitor.isBarModuleOn(.ports) ? [("連接埠", "點擊會顯示各連接埠的連線速度、線材規格與充電狀態；有連接埠被線材限速時，圖示會出現橘色圓點。")] : [])
        case .floating:
            return monitor.showFloatWindow && monitor.glassStyle ? [("外框效果", "已開啟「外觀」的玻璃質感，懸浮視窗使用玻璃材質")] : []
        case .network:
            return [
                ("Wi‑Fi 自動登入", "網路清單、教學模式與紀錄在監控中心的「網路」頁。清單是空的時候只在換網路或醒來時檢查一次。"),
                ("數據用量", "Helper 等附屬程序的流量會算在所屬的 App 上。選「僅 App」時，系統服務與指令列工具合併顯示為「其他程序」。")
            ]
        case .battery:
            return [
                ("低耗電模式自動化", "使用電池且電量降到門檻時開啟低耗電模式；接上電源後，會關閉由這個功能開啟的低耗電模式。"),
                ("通知", "低電量、充滿、高溫等提醒在「通知」。")
            ]
        case .ports:
            return [("連接埠頁", "技術細節包括支援的傳輸方式、插拔次數、過電流次數與線材識別碼。選單列的連接埠小視窗只列出使用中的連接埠。")]
        }
    }

    /// 可以複選的標籤，一個標籤就是一個開關。
    private func chip(_ title: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        ChoiceChip(title: Text(title), selected: isOn.wrappedValue, monitor: monitor) { isOn.wrappedValue.toggle() }
    }

    // MARK: 一般
    @ViewBuilder
    private var generalSections: some View {
        Section {
            Toggle("開機時自動啟動", isOn: $monitor.isAutoStartEnabled)
            Picker("溫度單位", selection: $monitor.tempDisplayInFahrenheit) {
                Text("°C").tag(false)
                Text("°F").tag(true)
            }
            .pickerStyle(.segmented)
            Picker("語言", selection: $monitor.appLanguage) {
                Text("跟隨系統").tag(0)
                Text(verbatim: "繁體中文").tag(1)
                Text(verbatim: "English").tag(2)
            }
            .pickerStyle(.segmented)
            if monitor.languageNeedsRelaunch {
                HStack {
                    Label("重新啟動 MyNetBatt 後套用新的語言", systemImage: "arrow.clockwise.circle.fill")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("立即重新啟動") { monitor.relaunch() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }

        Section {
            ForEach(HotKeyAction.allCases, id: \.rawValue) { action in
                LabeledContent(action.title) { ShortcutRecorder(action: action) }
            }
        } header: {
            Text("鍵盤快捷鍵")
        }
    }

    // MARK: 外觀
    @ViewBuilder
    private var lookSections: some View {
        Section {
            LabeledContent("外觀") {
                HStack(spacing: 14) {
                    // appearanceMode：0 自動、1 淺色、2 深色。
                    ForEach([(1, String(localized: "淺色")), (2, String(localized: "深色")), (0, String(localized: "自動"))], id: \.0) { mode, title in
                        ThemeOptionButton(monitor: monitor, mode: mode, title: LocalizedStringKey(title))
                    }
                }
            }

            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("玻璃質感")
                    Toggle("玻璃質感", isOn: $monitor.glassStyle)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    GlassStylePreview(glass: monitor.glassStyle, frost: monitor.glassFrost)
                    if monitor.glassStyle {
                        HStack(spacing: 8) {
                            Image(systemName: "square.on.square.dashed")
                            Slider(value: $monitor.glassFrost, in: 0...1).labelsHidden()
                            Image(systemName: "square.fill.on.square.fill")
                        }
                        .foregroundStyle(.secondary)
                        .help("霧化程度：往左較通透，往右較霧；後方內容始終是模糊的")
                    }
                }
                .frame(width: 290)
            }
            .help("小視窗、懸浮視窗與監控中心改用系統的玻璃材質，會透出後方的內容")
            LabeledContent("主題顏色") {
                HStack(spacing: 12) {
                    ForEach(SystemMonitor.accentPalette.indices, id: \.self) { index in
                        let item = SystemMonitor.accentPalette[index]
                        ColorSwatch(color: item.color, name: item.name, ring: item.color, selected: monitor.accentColorIndex == index) {
                            monitor.accentColorIndex = index
                        }
                    }
                }
                // 留出選取色名稱的高度。
                .padding(.bottom, 18)
            }
        }

        Section {
            LabeledContent {
                HStack(spacing: 8) {
                    if notchApplied {
                        Button("還原原本的桌布") {
                            notchMessage = NotchWallpaper.restore()
                            notchApplied = NotchWallpaper.isApplied
                        }
                    }
                    Button(notchApplied ? "重新產生" : "套用") {
                        notchMessage = NotchWallpaper.apply()
                        notchApplied = NotchWallpaper.isApplied
                    }
                    .buttonStyle(.borderedProminent)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("抹黑劉海")
                    Text(notchApplied ? "已套用：選單列為全黑" : (NotchWallpaper.hasNotch ? "產生一張上緣全黑的桌布，讓劉海和選單列融為一體" : "這台 Mac 的螢幕沒有劉海；套用後主螢幕的選單列會變成全黑"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let notchMessage {
                Label(notchMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        } header: {
            Text("劉海")
        }
    }

    // MARK: 選單列
    @ViewBuilder
    private var menuBarSections: some View {
        Section {
            HStack(spacing: 8) {
                PreviewTile(title: "全部標準", selected: monitor.allBarGaugeState == false, tint: monitor.accentColor, height: 26) {
                    monitor.barGauge = false
                } content: {
                    HStack(spacing: SystemMonitor.barSpacing) {
                        MetricBarView(monitor: monitor, module: .cpu, compact: true).frame(width: SystemMonitor.metricColumnWidth)
                        BatteryBarView(monitor: monitor, compact: true)
                    }
                }
                PreviewTile(title: "全部直條", selected: monitor.allBarGaugeState == true, tint: monitor.accentColor, height: 26) {
                    monitor.barGauge = true
                } content: {
                    HStack(spacing: SystemMonitor.barSpacing) {
                        ForEach([BarModule.cpu, .battery]) { GaugeBarView(monitor: monitor, module: $0).frame(width: GaugeBarView.width) }
                    }
                }
            }
            ForEach(monitor.barLayout.groups) { group in
                let modules = group.modules.filter(\.supportsGauge)
                if modules.count == 1, let module = modules.first {
                    barGaugePicker(label: module.title, selection: monitor.barGaugeBinding(module))
                } else if modules.count > 1 {
                    let groupTitle = modules.map(\.title).joined(separator: String(localized: "、"))
                    barGaugeGroupPicker(label: String(localized: "整組（\(groupTitle)）"), modules: modules)
                    ForEach(modules) { module in
                        barGaugePicker(label: module.title, selection: monitor.barGaugeBinding(module))
                            .padding(.leading, Self.indent)
                    }
                }
            }
        } header: {
            Text("樣式")
        }

        Section {
            ForEach(BarModule.allCases.filter(monitor.isBarModuleOn)) { module in
                Picker(selection: monitor.barRuleBinding(module)) {
                    ForEach(module.rules, id: \.self) { Text(verbatim: module.title(of: $0)).tag($0) }
                } label: {
                    Text(verbatim: module.title)
                }
                .pickerStyle(.segmented)
            }
            Picker("自動切換排列", selection: Binding(get: { monitor.barProfileTrigger }, set: { monitor.setBarProfileTrigger($0) })) {
                ForEach(BarProfileTrigger.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("顯示時機")
        }

        if monitor.isBarModuleOn(.network) {
            Section("網路") {
                Toggle("Wi‑Fi 訊號圖示", isOn: $monitor.showWiFiSignal)
                    .help("顯示訊號強弱、個人熱點、有線網路，以及需要登入或沒有網路；可以取代系統的 Wi‑Fi 圖示")
                Toggle("流量圖表", isOn: $monitor.showNetChart)
                if monitor.showNetChart {
                    Group {
                        Picker("圖表樣式", selection: $monitor.netChartStyle) {
                            Text("面積").tag(0)
                            Text("上下對稱").tag(1)
                            Text("長條").tag(2)
                        }
                        .pickerStyle(.segmented)
                        Toggle("加寬圖表（顯示較長的時間）", isOn: $monitor.netChartWide)
                    }
                    .padding(.leading, Self.indent)
                }
                Toggle("即時速度", isOn: $monitor.showNetSpeed)
                if monitor.showNetSpeed {
                    Group {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("網速樣式")
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                ForEach(NetSpeedLabel.styleNames.indices, id: \.self) { style in
                                    PreviewTile(title: NetSpeedLabel.styleNames[style], selected: monitor.netSpeedStyle == style, tint: monitor.accentColor, height: 26) {
                                        monitor.netSpeedStyle = style
                                    } content: {
                                        NetSpeedLabel(monitor: monitor, style: style)
                                    }
                                }
                            }
                        }
                        Picker("網速寬度", selection: $monitor.netBarCompact) {
                            Text("寬").tag(false)
                            Text("窄").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if !monitor.isBarGauge(.network) { Toggle("顯示箭頭", isOn: $monitor.showNetArrow) }
                    }
                    .padding(.leading, Self.indent)
                }
            }
        }

        Section("電池") {
            // 直條樣式固定顯示直條與百分比，這些選項用不到。
            if monitor.isBarModuleOn(.battery) && !monitor.isBarGauge(.battery) {
                LabeledContent("顯示內容") {
                    HStack(spacing: 6) {
                        chip("圖示", $monitor.showBatIcon)
                        chip("百分比", $monitor.showBatText)
                    }
                }
                // 兩個都關掉時選單列仍會顯示圖示。
                if monitor.showBatIcon || !monitor.showBatText {
                    Toggle("電池圖示使用系統尺寸", isOn: $monitor.batIconLarge)
                }
            }
            // 小視窗、總覽與懸浮視窗也用這個顏色，沒放在選單列時照樣可以調整。
            LabeledContent("圖示顏色") {
                HStack(spacing: 12) {
                    ForEach(SystemMonitor.batteryColorOptions.indices, id: \.self) { index in
                        ColorSwatch(color: SystemMonitor.batteryColorOptions[index], name: nil, label: SystemMonitor.batteryColorNames[index],
                                    ring: monitor.accentColor, selected: monitor.selectedColorIndex == index) {
                            monitor.selectedColorIndex = index
                        }
                    }
                }
            }
            LabeledContent("圖示變紅的電量") {
                HStack(spacing: 8) {
                    Text("\(monitor.lowBatteryThreshold)%").monospacedDigit()
                    Stepper("圖示變紅的電量", value: $monitor.lowBatteryThreshold, in: 5...50, step: 5).labelsHidden()
                }
            }
        }

        if monitor.isBarModuleOn(.ports) {
            Section {
                LabeledContent("圖示") {
                    Picker("圖示", selection: $monitor.portsIconStyle) {
                        ForEach(PortsBarView.symbols.indices, id: \.self) { index in
                            Image(systemName: PortsBarView.symbols[index]).tag(index)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                Toggle("接上電源時顯示輸入功率", isOn: $monitor.showPortsWatts)
            } header: {
                Text("連接埠")
            }
        }
    }

    private func barGaugePicker(label: String, selection: Binding<Bool>) -> some View {
        Picker(selection: selection) {
            Text("標準").tag(false)
            Text("直條").tag(true)
        } label: {
            Text(verbatim: label)
        }
        .pickerStyle(.segmented)
    }

    private func barGaugeGroupPicker(label: String, modules: [BarModule]) -> some View {
        let binding = Binding<Bool?>(
            get: { monitor.barGaugeConfig.uniformState(for: modules) },
            set: { if let value = $0 { monitor.setBarGauge(value, for: modules) } }
        )
        return Picker(selection: binding) {
            Text("標準").tag(Optional(false))
            Text("直條").tag(Optional(true))
        } label: {
            Text(verbatim: label)
        }
        .pickerStyle(.segmented)
    }

    // MARK: 懸浮視窗
    @ViewBuilder
    private var floatingSections: some View {
        if monitor.showFloatWindow {
            Section { FloatPreview(monitor: monitor) }
        }

        Section {
            Toggle("顯示懸浮視窗", isOn: $monitor.showFloatWindow)
            if monitor.showFloatWindow {
                Group {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("樣式")
                        HStack(spacing: 8) {
                            ForEach(FloatStyle.allCases) { style in
                                PreviewTile(title: style.title, selected: monitor.floatStyle == style.rawValue, tint: monitor.accentColor, height: 48) {
                                    monitor.floatStyle = style.rawValue
                                } content: {
                                    FloatContent(monitor: monitor, style: style, scale: style.sampleScale, isSample: true)
                                }
                            }
                        }
                    }
                    LabeledContent("顯示內容") {
                        HStack(spacing: 6) {
                            chip("網速", $monitor.floatShowNet)
                            chip("電量", $monitor.floatShowBattery)
                            chip("CPU", $monitor.floatShowCpu)
                            chip("GPU", $monitor.floatShowGpu)
                            chip("記憶體", $monitor.floatShowMemory)
                        }
                    }
                    Picker("尺寸", selection: $monitor.floatSize) {
                        Text("小").tag(0)
                        Text("中").tag(1)
                        Text("大").tag(2)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("背景不透明度") {
                        HStack {
                            Slider(value: $monitor.floatOpacity, in: 0...1.0)
                            Text("\(Int((monitor.floatOpacity * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                    LabeledContent("外框效果") {
                        HStack(spacing: 6) {
                            // 玻璃質感打開時固定用玻璃材質，模糊背景沒有作用。
                            if !monitor.glassStyle { chip("模糊背景", $monitor.floatBlur) }
                            chip("邊框", $monitor.floatBorder)
                            chip("陰影", $monitor.floatShadow)
                        }
                    }
                }
                .padding(.leading, Self.indent)
            }
        }
    }

    // MARK: 網路
    @ViewBuilder
    private var networkSections: some View {
        Section("小視窗") {
            VStack(alignment: .leading, spacing: 8) {
                Text("顯示內容")
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    chip("今日數據用量", $monitor.popNetShowTotals)
                    chip("Wi‑Fi 自動登入", $monitor.popNetShowCaptive)
                    chip("正在使用網路的 App", $monitor.popNetShowActive)
                    chip("今日 App 用量", $monitor.popNetShowAppUsage)
                    chip("儲存空間", $monitor.popNetShowDisk)
                }
            }
        }

        CaptivePortalSettingsSection()

        Section {
            Picker("數據用量顯示", selection: $monitor.usageGrouping) {
                Text("僅 App").tag(0)
                Text("App 與程序").tag(1)
            }
            .pickerStyle(.segmented)
            Toggle("暫停記錄 App 數據用量", isOn: $monitor.usageTrackingPaused)
        } header: {
            Text("數據用量")
        }
    }

    // MARK: 電池
    @ViewBuilder
    private var batterySections: some View {
        Section("小視窗") {
            LabeledContent("顯示內容") {
                HStack(spacing: 6) {
                    chip("過去 48 小時圖表", $monitor.popBatShowChart)
                    chip("周邊裝置電量", $monitor.popBatShowDevices)
                }
            }
        }

        Section {
            Toggle("電量偏低時自動開啟", isOn: $monitor.autoLowPowerMode)
            if monitor.autoLowPowerMode {
                LabeledContent("開啟門檻") {
                    HStack(spacing: 8) {
                        Text("\(monitor.autoLowPowerThreshold)%").monospacedDigit()
                        Stepper("開啟門檻", value: $monitor.autoLowPowerThreshold, in: 10...80, step: 5).labelsHidden()
                    }
                }
                .padding(.leading, Self.indent)
            }
            if monitor.autoLowPowerMode, helper.registrationState != .enabled {
                Label("尚未啟用 Helper，請先到「電池」頁切換一次低耗電模式完成啟用。", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("低耗電模式自動化")
        }
    }

    // MARK: 連接埠
    @ViewBuilder
    private var portSections: some View {
        Section {
            Toggle("隱藏未使用的連接埠", isOn: $monitor.portsHideIdle)
            Toggle("顯示技術細節", isOn: $monitor.portsShowTechDetails)
        } header: {
            Text("連接埠頁")
        }
    }

    // MARK: 通知
    @ViewBuilder
    private var notificationSections: some View {
        if monitor.notificationPermissionDenied {
            Section {
                HStack {
                    Label("通知權限已被關閉", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("開啟系統設定") { monitor.openNotificationSettings() }
                }
            }
        }

        Section {
            Toggle("低電量通知", isOn: $monitor.notifyLowBattery)
            if monitor.notifyLowBattery {
                LabeledContent("提醒時機") {
                    HStack(spacing: 6) {
                        ForEach(SystemMonitor.lowBatteryAlertChoices, id: \.self) { level in
                            ChoiceChip(title: Text("\(level)%").monospacedDigit(), selected: monitor.lowBatteryAlertLevels.contains(level), monitor: monitor) {
                                if monitor.lowBatteryAlertLevels.contains(level) {
                                    // 至少保留一個提醒時機。
                                    if monitor.lowBatteryAlertLevels.count > 1 { monitor.lowBatteryAlertLevels.remove(level) }
                                } else {
                                    monitor.lowBatteryAlertLevels.insert(level)
                                }
                            }
                        }
                    }
                }
                .padding(.leading, Self.indent)
            }
            Toggle("充滿通知", isOn: $monitor.notifyFullyCharged)
            Toggle("電池高溫通知（\(monitor.highTemperatureLabel) 以上）", isOn: $monitor.notifyHighTemperature)
            Toggle("健康度下降通知", isOn: $monitor.notifyHealthDrop)
            Toggle("耗電暴增通知（使用電池時持續一分鐘）", isOn: $monitor.notifyPowerSurge)
            if monitor.notifyPowerSurge {
                LabeledContent("耗電暴增門檻") {
                    HStack(spacing: 8) {
                        Text("\(monitor.powerSurgeThreshold) W").monospacedDigit()
                        Stepper("耗電暴增門檻", value: $monitor.powerSurgeThreshold, in: 10...80, step: 5).labelsHidden()
                    }
                }
                .padding(.leading, Self.indent)
            }
            Toggle("睡眠耗電偏高通知", isOn: $monitor.notifySleepDrain)
        } header: {
            Text("電池")
        }

        Section {
            Toggle("周邊裝置電量低於 10% 通知", isOn: $monitor.notifyPeripheralLow)
            Toggle("連接埠接上或拔除時通知", isOn: $monitor.notifyPortChanges)
            if monitor.portInfos.contains(where: { $0.liquidDetected != nil }) {
                Toggle("連接埠偵測到液體時通知", isOn: $monitor.notifyLiquid)
            }
        } header: {
            Text("裝置與連接埠")
        }

        Section("提示音") {
            Toggle("播放提示音", isOn: $monitor.notificationSound)
            if monitor.notificationSound {
                LabeledContent("音效") {
                    HStack(spacing: 8) {
                        Picker("音效", selection: $monitor.notificationSoundName) {
                            ForEach(BatteryNotifier.soundChoices, id: \.self) { name in
                                Text(name.isEmpty ? String(localized: "系統預設") : name).tag(name)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Button {
                            if monitor.notificationSoundName.isEmpty {
                                NSSound.beep()
                            } else {
                                NSSound(named: NSSound.Name(monitor.notificationSoundName))?.play()
                            }
                        } label: {
                            Image(systemName: "play.fill")
                        }
                        .help("試聽")
                    }
                }
                .padding(.leading, Self.indent)
            }
        }
    }

    // MARK: 資料
    @ViewBuilder
    private var dataSections: some View {
        Section {
            LabeledContent("匯出") {
                HStack(spacing: 8) {
                    Button("紀錄（CSV）…") { Task { exportError = await monitor.exportCSV() } }
                    Button("診斷報告…") { Task { exportError = await monitor.exportDiagnosticReport() } }
                }
            }
            if let exportError {
                Label(exportError, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }

        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("重置紀錄")
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(RecordReset.allCases, id: \.self) { reset in
                        Button(reset.title, role: .destructive) { pendingReset = reset }
                    }
                }
            }
            .confirmationDialog(
                pendingReset?.question ?? "", isPresented: Binding(get: { pendingReset != nil }, set: { if !$0 { pendingReset = nil } }),
                presenting: pendingReset
            ) { reset in
                Button("重置", role: .destructive) { reset.perform(on: monitor) }
                Button("取消", role: .cancel) {}
            } message: { reset in
                Text(reset.message)
            }
        }
    }

    /// 依附在上一個開關底下的細項往內縮。
    private static let indent: CGFloat = 18
}

/// 可以重置的紀錄；都會先跳出確認。
private enum RecordReset: CaseIterable {
    case totals, health, usage, battery

    var title: LocalizedStringKey {
        switch self {
        case .totals: return "累計上傳／下載量…"
        case .health: return "電池健康紀錄…"
        case .usage: return "數據用量與 App 數據用量…"
        case .battery: return "電量歷史紀錄…"
        }
    }

    var question: LocalizedStringKey {
        switch self {
        case .totals: return "確定要重置累計上傳／下載量嗎？"
        case .health: return "確定要重置電池健康紀錄嗎？"
        case .usage: return "確定要重置數據用量嗎？"
        case .battery: return "確定要重置電量歷史紀錄嗎？"
        }
    }

    var message: LocalizedStringKey {
        switch self {
        case .totals: return "累計量會從 0 重新計算；重新開機後會回到系統自開機以來的累計值。"
        case .health: return "會清除每天記錄的健康度與循環次數，無法復原。"
        case .usage: return "會清除每個 App 的每日與每月用量紀錄，無法復原。"
        case .battery: return "會清除過去 48 小時的電量趨勢、24 小時的充電功率與睡眠耗電紀錄，無法復原。"
        }
    }

    func perform(on monitor: SystemMonitor) {
        switch self {
        case .totals: monitor.resetTrafficTotals()
        case .health: monitor.resetBatteryHealthLog()
        case .usage: monitor.resetAppUsageHistory()
        case .battery: monitor.resetBatteryHistory()
        }
    }
}

/// 可以複選的標籤；選取時填滿強調色。
private struct ChoiceChip: View {
    let title: Text
    let selected: Bool
    let monitor: SystemMonitor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(.callout.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? monitor.accentContrastColor : Color.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(selected ? monitor.accentColor : Color.secondary.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 樣式的一個選項：上面是實際顯示的樣子，下面是名稱；選取時加上強調色的框。
private struct PreviewTile<Content: View>: View {
    let title: LocalizedStringKey
    let selected: Bool
    let tint: Color
    let height: CGFloat
    let action: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button(action: action) {
            VStack(spacing: 5) {
                content().frame(height: height).accessibilityHidden(true)
                Text(title)
                    .font(.callout.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Color.secondary.opacity(0.12), in: shape)
            .overlay(shape.strokeBorder(tint, lineWidth: selected ? 2 : 0))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 懸浮視窗的預覽：風景上浮著目前設定的樣子。
/// 高度只跟著尺寸變，換樣式時下面的選項才不會跳動。
private struct FloatPreview: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        let scale = FloatWindowView.scale(monitor.floatSize)
        let shape = RoundedRectangle(cornerRadius: 12 * scale, style: .continuous)
        FloatContent(monitor: monitor, style: FloatStyle(rawValue: monitor.floatStyle) ?? .classic, scale: scale)
            .background {
                Group {
                    // 這裡用材質而不用 glassEffect，原因同 GlassStylePreview。
                    if monitor.glassStyle || monitor.floatBlur {
                        shape.fill(.ultraThinMaterial)
                    } else {
                        shape.fill(Color(nsColor: .windowBackgroundColor))
                    }
                }
                .opacity(monitor.floatOpacity)
                .shadow(color: .black.opacity(monitor.floatShadow ? 0.3 : 0), radius: 6, y: 3)
            }
            .overlay { if monitor.floatBorder { shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1) } }
            .frame(maxWidth: .infinity)
            .frame(height: 160 * scale + 24)
            .background { PreviewLandscape() }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// 預覽用的風景：天空、雲與山坡。
private struct PreviewLandscape: View {
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [Color(red: 0.36, green: 0.62, blue: 0.93), Color(red: 0.70, green: 0.85, blue: 0.97)],
                    startPoint: .top, endPoint: .bottom
                )
                Circle().fill(Color.white.opacity(0.85)).frame(width: 46, height: 46).offset(x: -70, y: geo.size.height - 70)
                Circle().fill(Color.white.opacity(0.75)).frame(width: 60, height: 60).offset(x: -34, y: geo.size.height - 64)
                Ellipse().fill(Color(red: 0.24, green: 0.50, blue: 0.20)).frame(width: geo.size.width * 0.9, height: 90).offset(x: -geo.size.width * 0.31, y: geo.size.height - 42)
                Ellipse().fill(Color(red: 0.36, green: 0.62, blue: 0.26)).frame(width: geo.size.width * 0.97, height: 80).offset(x: geo.size.width * 0.28, y: geo.size.height - 26)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .clipped()
    }
}

/// 外觀的一個選項：仿系統設定的縮圖（桌布、選單列、選取色與一個視窗），下方是名稱；「自動」左半淺色、右半深色。
private struct ThemeOptionButton: View {
    @Bindable var monitor: SystemMonitor
    let mode: Int
    let title: LocalizedStringKey

    private static let size = CGSize(width: 76, height: 50)

    var body: some View {
        let selected = monitor.appearanceMode == mode
        Button {
            monitor.appearanceMode = mode
        } label: {
            VStack(spacing: 5) {
                thumbnail
                    .frame(width: Self.size.width, height: Self.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                    // 選取框和縮圖之間留一圈空隙，和系統設定一樣。
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(monitor.accentColor, lineWidth: selected ? 3 : 0))
                Text(title)
                    .font(.callout.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var thumbnail: some View {
        switch mode {
        case 1: scene(dark: false)
        case 2: scene(dark: true)
        default:
            ZStack {
                scene(dark: false)
                scene(dark: true)
                    .mask(alignment: .trailing) { Rectangle().frame(width: Self.size.width / 2) }
            }
        }
    }

    /// 桌布、選單列、左上的選取色塊，以及右下方露出一角、帶紅黃綠按鈕的視窗。
    private func scene(dark: Bool) -> some View {
        let panel = dark ? Color(red: 0.13, green: 0.14, blue: 0.18) : Color(white: 0.96)
        return ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: dark ? [Color(red: 0.20, green: 0.16, blue: 0.62), Color(red: 0.06, green: 0.10, blue: 0.42)]
                             : [Color(red: 0.55, green: 0.80, blue: 0.98), Color(red: 0.16, green: 0.42, blue: 0.90)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            // 桌布上的斜向光帶。
            Capsule()
                .fill(Color.white.opacity(dark ? 0.12 : 0.35))
                .frame(width: 130, height: 12)
                .rotationEffect(.degrees(-32))
                .offset(x: -20, y: 26)
            Rectangle().fill(dark ? Color.black.opacity(0.35) : Color.white.opacity(0.55)).frame(height: 6)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(monitor.accentColor)
                .frame(width: 34, height: 9)
                .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                .offset(x: 6, y: 12)
            HStack(spacing: 3) {
                ForEach([Color.red, Color.yellow, Color.green], id: \.self) { color in
                    Circle().fill(color).frame(width: 5, height: 5)
                }
            }
            .padding(.leading, 7)
            .frame(width: 50, height: 30, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            .offset(x: Self.size.width - 40, y: Self.size.height - 22)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }
}

/// 玻璃質感的預覽：風景上浮著一排工具列按鈕，開啟時按鈕是透出後方的玻璃，關閉時是不透明的底色。
private struct GlassStylePreview: View {
    let glass: Bool
    let frost: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .top) {
            PreviewLandscape()

            HStack(spacing: 8) {
                pill {
                    Image(systemName: "square.and.arrow.up")
                    Image(systemName: "ellipsis")
                }
                pill { Image(systemName: "square.on.square") }
                pill {
                    Image(systemName: "magnifyingglass")
                    Text("搜尋").foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(10)
        }
        .frame(width: 290, height: 104)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        .animation(.easeInOut(duration: 0.2), value: glass)
        .accessibilityHidden(true)
    }

    /// 這裡用材質而不用 glassEffect：設定頁上出現玻璃元件時，系統會把整頁背景提亮。
    private func pill<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background {
                if glass {
                    // 和監控中心同一種做法：模糊不變，只改變壓在上面的底色濃度。
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill((colorScheme == .dark ? Color.black : Color.white).opacity(frost * 0.75))
                } else {
                    Capsule().fill(Color(nsColor: .controlBackgroundColor))
                }
            }
            .overlay(Capsule().strokeBorder(Color.white.opacity(glass ? 0.5 : 0.15), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
    }
}

/// 顏色選項的圓點：選取時外圍多一圈環，有名稱時顯示在下方（和系統設定的「顏色」相同）。
struct ColorSwatch: View {
    let color: Color
    /// 選取時顯示在下方的名稱；nil 為不顯示。
    let name: String?
    /// 只給提示與輔助使用的名稱；沒有指定時用 name。
    var label: String? = nil
    let ring: Color
    let selected: Bool
    var size: CGFloat = 20
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
                .padding(size * 0.15)
                .overlay(Circle().strokeBorder(ring, lineWidth: selected ? 2.5 : 0))
                .overlay(alignment: .bottom) {
                    if selected, let name {
                        Text(name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                            .offset(y: 17)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label ?? name ?? "")
        .accessibilityLabel(label ?? name ?? String(localized: "顏色"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 設定頁的開關：標題在左、小尺寸的開關靠右，和系統設定一致。
private struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            Toggle(isOn: configuration.$isOn) { EmptyView() }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        } label: {
            configuration.label
        }
    }
}
