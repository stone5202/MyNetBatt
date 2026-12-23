import SwiftUI

// MARK: - 選單列小視窗的共用元件

extension EnvironmentValues {
    /// 合併項目的小視窗：有哪些分頁、目前是哪一頁；單獨的小工具為 nil。
    @Entry var popoverTabs: PopoverTabs? = nil
    /// 小視窗在目前螢幕上最高可以多高；螢幕較矮時各頁自己少列幾行，盡量不用捲動。
    @Entry var popoverMaxHeight: CGFloat = 940
}

struct PopoverTabs {
    let modules: [BarModule]
    let selected: BarModule
    let select: (BarModule) -> Void
}

/// 一個選單列項目的小視窗：單獨的小工具直接顯示它的內容，合併的在最上面多一列分頁。
struct BarPopoverView: View {
    @Bindable var monitor: SystemMonitor
    let slot: Int
    let maxHeight: CGFloat
    let select: (BarModule) -> Void
    let openDashboard: (MainTab, PortsSection) -> Void
    let onContentHeight: (CGFloat) -> Void

    /// 目前這一頁被關掉或移出這個項目時，改顯示剩下的第一頁。
    static func current(_ monitor: SystemMonitor, _ slot: Int) -> BarModule? {
        let modules = monitor.barLayout.modules(in: slot)
        return modules.contains(monitor.popoverModule) ? monitor.popoverModule : modules.first
    }

    var body: some View {
        let modules = monitor.barLayout.modules(in: slot)
        let open: (MainTab) -> Void = { openDashboard($0, .ports) }
        if let module = Self.current(monitor, slot) {
            Group {
                switch module {
                case .network: NetworkPopoverView(monitor: monitor, openDashboard: open, onContentHeight: onContentHeight)
                case .cpu: CPUPopoverView(monitor: monitor, openDashboard: open, onContentHeight: onContentHeight)
                case .memory: MemoryPopoverView(monitor: monitor, openDashboard: open, onContentHeight: onContentHeight)
                case .disk: StoragePopoverView(monitor: monitor, openDashboard: open, onContentHeight: onContentHeight)
                case .battery: BatteryPopoverView(monitor: monitor, openDashboard: open, onContentHeight: onContentHeight)
                case .ports: PortsPopoverView(monitor: monitor, openDashboard: { openDashboard(.ports, $0) }, onContentHeight: onContentHeight)
                }
            }
            .environment(\.popoverTabs, modules.count > 1 ? PopoverTabs(modules: modules, selected: module, select: select) : nil)
            .environment(\.popoverMaxHeight, maxHeight)
        }
    }
}

/// 合併項目的分頁列：圖示在上、名稱在下，選取的那一格浮起並上色。
private struct PopoverTabBar: View {
    let tabs: PopoverTabs

    static let height: CGFloat = 44

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs.modules) { module in
                let selected = module == tabs.selected
                Button { tabs.select(module) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: module.symbol).font(.system(size: 13, weight: .semibold)).frame(height: 15)
                            .foregroundStyle(selected ? module.color : Color.secondary)
                        Text(verbatim: module.title).font(.system(size: 10, weight: selected ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if selected {
                            // 半透明，玻璃質感下才不會是一塊突兀的白色。
                            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.12))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: Self.height)
        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// 所有小視窗共用的外框：標題列與底部按鈕固定，中間的卡片區放不下時才捲動。
struct PopoverShell<Trailing: View, Content: View, Footer: View>: View {
    @Bindable var monitor: SystemMonitor
    let module: BarModule
    let title: Text
    let subtitle: Text
    /// 回報卡片區（加上分頁列）的實際高度，讓小視窗跟著內容伸縮。
    let onContentHeight: (CGFloat) -> Void
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer
    @Environment(\.popoverTabs) private var tabs

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let tabs { PopoverTabBar(tabs: tabs) }
            HStack(spacing: 8) {
                IconChip(symbol: module.symbol, color: module.color, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    title.font(.headline).lineLimit(1)
                    subtitle.font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                trailing()
            }
            // 有沒有右邊的按鈕都一樣高，切換分頁時標題不會上下跳。
            .frame(height: 30)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content() }
                    // 卡片的陰影會畫到外框外面：在捲動區裡留出邊距，陰影才不會被切掉。
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onContentHeight($0 + (tabs == nil ? 0 : PopoverTabBar.height + 12)) }
            }
            .padding(.horizontal, -16)
            .padding(.vertical, -14)
            // 不要系統在捲動區上下緣加的變暗漸層（會在最後一張卡片下面出現一塊灰色）。
            .scrollEdgeEffectHidden(true, for: .all)
            .scrollBounceBehavior(.basedOnSize)

            Divider()
            HStack(spacing: 8) { footer() }.controlSize(.small)
        }
        .padding(16)
        .popoverBackground(glass: monitor.glassStyle, frost: monitor.glassFrost)
        .environment(\.glassStyle, monitor.glassStyle)
    }
}

/// 小視窗的底部按鈕：結束程式、選單列小工具開關、設定、打開監控中心對應的分頁。
struct PopoverFooter: View {
    let monitor: SystemMonitor
    let module: BarModule
    let openDashboard: (MainTab) -> Void

    var body: some View {
        Button("結束程式") { NSApplication.shared.terminate(nil) }
        Spacer()
        Text("啟用").font(.caption).foregroundStyle(.secondary)
        Toggle("啟用", isOn: monitor.barEnabledBinding(module)).labelsHidden().toggleStyle(.switch).tint(.green).controlSize(.mini)
        Button { openDashboard(.settings) } label: { Image(systemName: "gearshape.fill").foregroundStyle(.secondary) }
            .buttonStyle(.plain).help("設定").accessibilityLabel("設定")
        Button("在監控中心查看") { openDashboard(module.tab) }
    }
}

/// 標題右邊的「狀態列顯示」按鈕：打開這個小工具在選單列上的樣式設定。
struct BarSettingsButton<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var isShown = false

    var body: some View {
        Button { isShown.toggle() } label: {
            Image(systemName: "slider.horizontal.3").font(.callout.weight(.semibold))
                .frame(width: 34, height: 28).background(Color.secondary.opacity(0.08)).clipShape(Capsule())
        }
        .buttonStyle(.plain).help("狀態列顯示").accessibilityLabel("狀態列顯示")
        .popover(isPresented: $isShown, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Text("狀態列顯示").font(.headline)
                content()
            }
            .font(.callout)
            .padding(16)
            .frame(width: 280)
        }
    }
}

/// 卡片裡最大的那個數字，單位縮小放在右邊。
struct BigNumber: View {
    let value: String
    let unit: String
    var color: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(verbatim: value)
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
            Text(verbatim: unit).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// 資訊卡下面那行小字。
struct TileCaption: View {
    let text: Text
    init(_ text: Text) { self.text = text }
    var body: some View { text.font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.72) }
}

/// 接著電源時的充電狀態：圖示、結論與充電器；沒在充電、供電不足或充電器與線材不搭時才解釋原因。
struct ChargeStatusRow: View {
    @Bindable var monitor: SystemMonitor
    let state: ChargeState

    var body: some View {
        // 協商的電壓電流寫在供電的那個連接埠卡片上；對應不到連接埠時才寫在這裡。
        let contract = monitor.portInfos.contains { $0.power?.isSupplying == true } ? nil : monitor.activeSupply?.contract?.text
        let summary = [monitor.chargerMaxWatts > 0 ? String(localized: "\(monitor.chargerMaxWatts) W 充電器") : nil, contract]
            .compactMap { $0 }.joined(separator: " · ")
        HStack(spacing: 10) {
            Image(systemName: state.symbol).font(.title2).foregroundStyle(state.color).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.title).font(.callout.weight(.semibold))
                if !summary.isEmpty { Text(verbatim: summary).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
            }
        }
        if state == .onHold || state == .drainingOnCharger { explanation(Text(state.detail(chargerWatts: monitor.chargerMaxWatts))) }
        if let verdict = monitor.chargingVerdict, verdict.limited {
            Label { explanation(Text(verbatim: verdict.text)) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption) }
        }
    }

    private func explanation(_ text: Text) -> some View {
        text.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// 資訊卡：圖示靠左，文字對整張卡片置中後再往右偏 10pt（左邊有圖示，正中央看起來會右邊偏空）。
struct InfoTile<Detail: View>: View {
    let symbol: String
    let color: Color
    let value: String
    /// 刻度條不置中：從圖示右邊一路排到卡片右緣，右側才不會空一塊。
    var centersDetail = true
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        WidgetCard {
            ZStack(alignment: .leading) {
                Image(systemName: symbol).foregroundStyle(color).font(.title2).frame(width: 28)
                VStack(spacing: 2) {
                    Text(verbatim: value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
                        .padding(.leading, 36).padding(.trailing, 16)
                    detail()
                        .padding(.leading, centersDetail ? 36 : 34).padding(.trailing, centersDetail ? 16 : 0)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 62)
    }
}
