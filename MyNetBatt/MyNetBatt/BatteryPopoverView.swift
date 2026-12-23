import SwiftUI

// MARK: - 電池小視窗（選單列）
/// 電量與充電狀態在最上面，接著是功率、電池狀況、周邊裝置和 48 小時圖表；選單列圖示的設定收在標題右邊的按鈕。
struct BatteryPopoverView: View {
    @Bindable var monitor: SystemMonitor
    let openDashboard: (MainTab) -> Void
    var onContentHeight: (CGFloat) -> Void = { _ in }
    @ObservedObject private var helper = PrivilegedHelperManager.shared
    @Environment(\.popoverTabs) private var tabs
    @Environment(\.popoverMaxHeight) private var maxHeight

    var body: some View {
        PopoverShell(monitor: monitor, module: .battery, title: Text("電池"), subtitle: Text(monitor.isPluggedIn ? "已接上電源" : "使用電池"),
                     onContentHeight: onContentHeight) {
            BarSettingsButton { BatteryBarSettings(monitor: monitor) }
        } content: {
            levelCard

            // 六個資訊卡：相同高度、相同間距與主資訊字級。
            HStack(spacing: 12) {
                if monitor.isPluggedIn {
                    InfoTile(symbol: "arrow.down.to.line", color: .mint, value: monitor.powerInText) { TileCaption(Text("輸入功率")) }
                } else {
                    InfoTile(symbol: "bolt.fill", color: .yellow, value: monitor.batWatts) { TileCaption(Text(verbatim: monitor.batteryPowerTitle)) }
                }
                if monitor.isCharging {
                    InfoTile(symbol: "powerplug.fill", color: .green, value: monitor.batWatts) { TileCaption(Text(verbatim: monitor.batteryPowerTitle)) }
                } else {
                    InfoTile(symbol: "cpu", color: .indigo, value: monitor.systemLoadText) { TileCaption(Text("系統耗電")) }
                }
            }
            HStack(spacing: 12) {
                InfoTile(symbol: "arrow.3.trianglepath", color: .blue, value: monitor.batCycle) { TileCaption(Text("循環次數")) }
                InfoTile(symbol: "heart.fill", color: .red, value: monitor.batHealth) { TileCaption(Text("健康度")) }
            }
            HStack(spacing: 12) {
                Button { monitor.toggleTemperatureUnit() } label: {
                    InfoTile(symbol: "thermometer.medium", color: .orange, value: monitor.batTempDisplay, centersDetail: false) { temperatureScale }
                }
                .buttonStyle(.plain)
                .help("電池溫度（點一下切換 °C／°F）")

                Button { helper.setLowPowerMode(!helper.isLowPowerModeEnabled) } label: {
                    InfoTile(symbol: helper.isLowPowerModeEnabled ? "leaf.fill" : "leaf", color: helper.isLowPowerModeEnabled ? .green : .secondary,
                                value: helper.isLowPowerModeEnabled ? String(localized: "已開啟") : String(localized: "已關閉")) {
                        TileCaption(Text(helper.isBusy ? "正在切換…" : "低耗電模式"))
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
                    // 合併時多了一列分頁：在 MacBook 內建螢幕上把圖表縮矮，整頁才放得下。
                    BatteryHistoryChart(history: monitor.batteryHistory, height: tabs == nil || maxHeight >= 900 ? 100 : (maxHeight >= 840 ? 72 : 56))
                        .padding(.top, 4)
                }
            }
        } footer: {
            PopoverFooter(monitor: monitor, module: .battery, openDashboard: openDashboard)
        }
    }

    /// 左邊電量、右邊時間（充電或使用電池時才有意義），下面是充電狀態。
    private var levelCard: some View {
        WidgetCard {
            HStack(alignment: .lastTextBaseline) {
                BigNumber(value: "\(monitor.batPct)", unit: "%", color: monitor.isLowBatteryWarning ? .red : .primary)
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

/// 選單列電池圖示的設定，和設定頁的「狀態列」是同一組。
private struct BatteryBarSettings: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        Group {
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
    }
}
