import SwiftUI

// MARK: - 選單列小視窗的共用元件

/// 三個小視窗共用的外框：標題列與底部按鈕固定，中間的卡片區放不下時才捲動。
struct PopoverShell<Trailing: View, Content: View, Footer: View>: View {
    @Bindable var monitor: SystemMonitor
    let tab: MainTab
    let title: Text
    let subtitle: Text
    /// 回報卡片區的實際高度，讓小視窗跟著內容伸縮。
    let onContentHeight: (CGFloat) -> Void
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                IconChip(symbol: tab.symbol, color: tab.color, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    title.font(.headline).lineLimit(1)
                    subtitle.font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                trailing()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content() }
                    // 卡片的陰影會畫到外框外面：在捲動區裡留出邊距，陰影才不會被切掉。
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onContentHeight($0) }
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

/// 電池與網路小視窗的底部按鈕：結束程式、選單列項目開關、設定、打開監控中心對應的分頁。
struct PopoverFooter: View {
    @Binding var isEnabled: Bool
    let tab: MainTab
    let openDashboard: (MainTab) -> Void

    var body: some View {
        Button("結束程式") { NSApplication.shared.terminate(nil) }
        Spacer()
        Text("啟用").font(.caption).foregroundStyle(.secondary)
        Toggle("啟用", isOn: $isEnabled).labelsHidden().toggleStyle(.switch).tint(.green).controlSize(.mini)
        Button { openDashboard(.settings) } label: { Image(systemName: "gearshape.fill").foregroundStyle(.secondary) }
            .buttonStyle(.plain).help("設定").accessibilityLabel("設定")
        Button("在監控中心查看") { openDashboard(tab) }
    }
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
