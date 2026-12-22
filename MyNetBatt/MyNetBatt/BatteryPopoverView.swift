import SwiftUI

// MARK: - 電池小視窗（選單列）
/// 電量與充電狀態在最上面，接著是功率、電池狀況、周邊裝置和 48 小時圖表；選單列圖示的設定收在標題右邊的按鈕。
struct BatteryPopoverView: View {
    @Bindable var monitor: SystemMonitor
    let openDashboard: (MainTab) -> Void
    var onContentHeight: (CGFloat) -> Void = { _ in }
    @ObservedObject private var helper = PrivilegedHelperManager.shared
    @State private var showBarSettings = false

    var body: some View {
        PopoverShell(monitor: monitor, tab: .battery, title: Text("電池"), subtitle: Text(monitor.isPluggedIn ? "已接上電源" : "使用電池"),
                     onContentHeight: onContentHeight) {
            Button { showBarSettings.toggle() } label: {
                Image(systemName: "slider.horizontal.3").font(.callout.weight(.semibold))
                    .frame(width: 34, height: 28).background(Color.secondary.opacity(0.08)).clipShape(Capsule())
            }
            .buttonStyle(.plain).help("狀態列顯示").accessibilityLabel("狀態列顯示")
            .popover(isPresented: $showBarSettings, arrowEdge: .bottom) { BatteryBarSettings(monitor: monitor) }
        } content: {
            levelCard

            // 六個資訊卡：相同高度、相同間距與主資訊字級。
            HStack(spacing: 12) {
                if monitor.isPluggedIn {
                    BatteryTile(symbol: "arrow.down.to.line", color: .mint, value: monitor.powerInText) { caption(Text("輸入功率")) }
                } else {
                    BatteryTile(symbol: "bolt.fill", color: .yellow, value: monitor.batWatts) { caption(Text(verbatim: monitor.batteryPowerTitle)) }
                }
                if monitor.isCharging {
                    BatteryTile(symbol: "powerplug.fill", color: .green, value: monitor.batWatts) { caption(Text(verbatim: monitor.batteryPowerTitle)) }
                } else {
                    BatteryTile(symbol: "cpu", color: .indigo, value: monitor.systemLoadText) { caption(Text("系統耗電")) }
                }
            }
            HStack(spacing: 12) {
                BatteryTile(symbol: "arrow.3.trianglepath", color: .blue, value: monitor.batCycle) { caption(Text("循環次數")) }
                BatteryTile(symbol: "heart.fill", color: .red, value: monitor.batHealth) { caption(Text("健康度")) }
            }
            HStack(spacing: 12) {
                Button { monitor.toggleTemperatureUnit() } label: {
                    BatteryTile(symbol: "thermometer.medium", color: .orange, value: monitor.batTempDisplay, centersDetail: false) { temperatureScale }
                }
                .buttonStyle(.plain)
                .help("電池溫度（點一下切換 °C／°F）")

                Button { helper.setLowPowerMode(!helper.isLowPowerModeEnabled) } label: {
                    BatteryTile(symbol: helper.isLowPowerModeEnabled ? "leaf.fill" : "leaf", color: helper.isLowPowerModeEnabled ? .green : .secondary,
                                value: helper.isLowPowerModeEnabled ? String(localized: "已開啟") : String(localized: "已關閉")) {
                        caption(Text(helper.isBusy ? "正在切換…" : "低耗電模式"))
                    }
                }
                .buttonStyle(.plain)
                .disabled(helper.isBusy)
                .help("切換 macOS 低耗電模式")
            }

            if monitor.popBatShowDevices { PeripheralStrip(monitor: monitor) }

            if monitor.popBatShowChart {
                WidgetCard {
                    Text("過去 48 小時").font(.caption).foregroundStyle(monitor.accentColor).bold()
                    BatteryHistoryChart(history: monitor.batteryHistory, height: 100)
                        .padding(.top, 4)
                }
            }
        } footer: {
            PopoverFooter(isEnabled: $monitor.showBatModule, tab: .battery, openDashboard: openDashboard)
        }
    }

    /// 左邊電量、右邊時間（充電或使用電池時才有意義），下面是充電狀態。
    private var levelCard: some View {
        WidgetCard {
            HStack(alignment: .lastTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(verbatim: "\(monitor.batPct)")
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(monitor.isLowBatteryWarning ? Color.red : Color.primary)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: monitor.batPct)
                    Text(verbatim: "%").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("剩餘電量")
                .accessibilityValue(Text(verbatim: "\(monitor.batPct)%"))
                Spacer(minLength: 12)
                if monitor.isCharging || !monitor.isPluggedIn {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: monitor.batTimeRemain).font(.title3.bold()).minimumScaleFactor(0.72)
                        Text(verbatim: monitor.batteryTimeCaption).font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                }
            }
            .monospacedDigit()
            MeterBar(value: Double(monitor.batPct), color: monitor.displayedBatteryColor, height: 9)
            if let state = monitor.chargeState { ChargeStatusRow(monitor: monitor, state: state).padding(.top, 2) }
        }
    }

    private func caption(_ text: Text) -> some View {
        text.font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.72)
    }

    private var temperatureScale: some View {
        HStack(spacing: 4) {
            // 兩端標示給固定寬度，切換 °C／°F 時刻度條長度不變。
            Text(monitor.tempScaleLabels.low).frame(width: 12, alignment: .trailing)
            TemperatureScaleBar(celsius: monitor.batTempDouble > 0 ? monitor.batTempDouble : nil, height: 5)
            Text(monitor.tempScaleLabels.high).frame(width: 28, alignment: .leading)
        }
        .font(.system(size: 9, weight: .semibold))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 資訊卡：圖示靠左，文字對整張卡片置中後再往右偏 10pt（左邊有圖示，正中央看起來會右邊偏空）。
private struct BatteryTile<Detail: View>: View {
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

/// 選單列電池圖示的設定，和設定頁的「狀態列」是同一組。
private struct BatteryBarSettings: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("狀態列顯示").font(.headline)
            HStack(spacing: 18) {
                Toggle("百分比", isOn: $monitor.showBatText)
                Toggle("圖示", isOn: $monitor.showBatIcon)
            }
            .toggleStyle(.switch).tint(monitor.accentColor).controlSize(.mini)
            HStack(spacing: 4) {
                Text("圖標顏色")
                Spacer(minLength: 16)
                ForEach(SystemMonitor.batteryColorOptions.indices, id: \.self) { index in
                    ColorSwatch(color: SystemMonitor.batteryColorOptions[index], name: nil, label: SystemMonitor.batteryColorNames[index],
                                ring: monitor.accentColor, selected: monitor.selectedColorIndex == index, size: 16) {
                        monitor.selectedColorIndex = index
                    }
                }
            }
            Stepper(value: $monitor.lowBatteryThreshold, in: 5...50, step: 5) {
                HStack {
                    Text("圖示變紅的電量")
                    Spacer(minLength: 16)
                    Text(verbatim: "\(monitor.lowBatteryThreshold)%").monospacedDigit()
                }
            }
            .controlSize(.small)
        }
        .font(.callout)
        .padding(16)
        .frame(width: 280)
    }
}
