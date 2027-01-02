import SwiftUI
import Charts

// MARK: - 網路小視窗（選單列）
/// 全部區塊都打開時，在 MacBook 內建螢幕上也不用捲動：上傳與下載並排，狀態列的開關收在標題右邊的按鈕。
struct NetworkPopoverView: View {
    @Bindable var monitor: SystemMonitor
    let openDashboard: (MainTab) -> Void
    var onContentHeight: (CGFloat) -> Void = { _ in }
    @State private var showDetails = false
    @Environment(\.popoverTabs) private var tabs
    @Environment(\.popoverMaxHeight) private var maxHeight

    /// 儲存空間已經是合併項目的一頁時不重複顯示。
    private var showsDisk: Bool { monitor.popNetShowDisk && tabs?.modules.contains(.disk) != true }

    var body: some View {
        let activeRows = maxHeight < 840 ? 2 : 3
        PopoverShell(monitor: monitor, module: .network,
                     title: Text(verbatim: monitor.wifiInfo?.ssid ?? (monitor.networkInterfaceName == "en0" ? "Wi‑Fi" : monitor.networkInterfaceName)),
                     subtitle: Text(verbatim: monitor.networkDetailStatus), onContentHeight: onContentHeight) {
            if monitor.popNetShowCaptive { CaptiveHeaderButton(monitor: monitor) }
            BarSettingsButton { NetworkBarSettings(monitor: monitor) }
            Button { showDetails.toggle() } label: {
                Image(systemName: "ellipsis").font(.title3.bold()).frame(width: 34, height: 28).background(Color.secondary.opacity(0.08)).clipShape(Capsule())
            }.buttonStyle(.plain).help("網路詳細資訊").accessibilityLabel("網路詳細資訊")
            .popover(isPresented: $showDetails, arrowEdge: .top) {
                NetworkDetailsPopover(monitor: monitor)
            }
        } content: {
            // 需要處理時才出現的提醒條（方案五）
            if monitor.popNetShowCaptive { CaptiveAttentionStrip(monitor: monitor) }

            WidgetCard {
                HStack(spacing: 14) {
                    NetworkLiveColumn(title: String(localized: "上傳"), arrow: "arrow.up", speed: monitor.upSpeedStr, total: monitor.totalUpStr, average: monitor.avgUpStr, history: monitor.trafficHistory, upload: true, color: .pink)
                    Divider()
                    NetworkLiveColumn(title: String(localized: "下載"), arrow: "arrow.down", speed: monitor.downSpeedStr, total: monitor.totalDownStr, average: monitor.avgDownStr, history: monitor.trafficHistory, upload: false, color: .green)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if monitor.popNetShowTotals {
                WidgetCard {
                    Text("今日數據用量").font(.subheadline.bold())
                    HStack(alignment: .top, spacing: 16) {
                        HourlyUsageColumn(title: String(localized: "上傳"), bytes: monitor.hourlyTraffic.upload, color: .pink, monitor: monitor)
                        HourlyUsageColumn(title: String(localized: "下載"), bytes: monitor.hourlyTraffic.download, color: .green, monitor: monitor)
                    }
                }
            }

            if monitor.popNetShowActive {
                WidgetCard {
                    Label("正在使用網路", systemImage: "arrow.up.arrow.down")
                        .font(.subheadline.bold())
                    // 固定保留每一列的高度，清單增減時下方內容不會跳動。
                    VStack(alignment: .leading, spacing: 7) {
                        ActiveNetworkAppsList(monitor: monitor, maxRows: activeRows, iconSize: 20, speedWidth: 68)
                    }
                    .frame(maxWidth: .infinity, minHeight: CGFloat(activeRows) * 27 - 7, alignment: .topLeading)
                }
            }

            // 螢幕較矮時少列兩個，整個小視窗才放得下。
            if monitor.popNetShowAppUsage { CompactAppUsageList(monitor: monitor, maxRows: maxHeight < (tabs != nil && showsDisk ? 900 : 840) ? 3 : 5) }

            if showsDisk {
                WidgetCard {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: "Macintosh HD").font(.subheadline.bold())
                        Spacer(minLength: 8)
                        Text("\(monitor.diskFreeStr) 可用（共 \(monitor.diskTotalStr)）").font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: String(format: "%.0f%%", monitor.diskUsagePct)).font(.callout.bold())
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                    MeterBar(value: monitor.diskUsagePct, color: .cyan)
                }
            }
        } footer: {
            PopoverFooter(module: .network, openDashboard: openDashboard)
        }
        .tint(monitor.accentColor)
    }
}

/// 選單列網路小工具的常用設定；圖表樣式、網速樣式等在設定頁的「選單列」。
private struct NetworkBarSettings: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        HStack(spacing: 18) {
            Toggle("流量圖表", isOn: $monitor.showNetChart)
            Toggle("即時速度", isOn: $monitor.showNetSpeed)
        }
        .toggleStyle(.switch).tint(monitor.accentColor).controlSize(.mini)
    }
}

private struct CompactAppUsageList: View {
    @Bindable var monitor: SystemMonitor
    let maxRows: Int

    private var items: [AppDataUsageItem] {
        Array(monitor.appDataUsageItems(days: 1).prefix(maxRows))
    }

    var body: some View {
        WidgetCard {
            HStack {
                Label("今日 App 用量", systemImage: "app.badge")
                    .font(.subheadline.bold())
                Spacer()
                Text(monitor.formatBytesForUI(monitor.appDataUsageTotal(days: 1)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(monitor.appNetworkStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            } else {
                VStack(spacing: 7) {
                    ForEach(items) { item in
                        HStack(spacing: 9) {
                            AppIconView(pid: item.pid, name: item.name, bundlePath: item.bundlePath, size: 20)
                            Text(item.name)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(monitor.formatBytesForUI(item.bytes))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// 今天 0～24 時每小時用量的長條圖，下方是今日總量；還沒有用量的小時以淺灰短條佔位。
private struct HourlyUsageColumn: View {
    let title: String
    let bytes: [UInt64]
    let color: Color
    let monitor: SystemMonitor

    var body: some View {
        let peak = Double(max(bytes.max() ?? 0, 1))
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ForEach(Array(bytes.enumerated()), id: \.offset) { hour, value in
                    // 用量再小也保留一點高度，才看得出該小時有流量。
                    let height = value > 0 ? max(Double(value) / peak, 0.08) : 0.12
                    RectangleMark(xStart: .value("起", Double(hour) + 0.14), xEnd: .value("迄", Double(hour) + 0.86), yStart: .value(title, 0), yEnd: .value(title, height))
                        .foregroundStyle(value > 0 ? AnyShapeStyle(LinearGradient(colors: [color, color.opacity(0.7)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.secondary.opacity(0.18)))
                        .cornerRadius(2)
                }
            }
            .chartXScale(domain: 0...24)
            .chartYScale(domain: 0...1)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: [0, 12, 24]) { value in
                    AxisValueLabel(anchor: value.index == 0 ? .topLeading : (value.index == 2 ? .topTrailing : .top)) {
                        if let hour = value.as(Int.self) { Text("\(hour)H").font(.caption2) }
                    }
                }
            }
            .frame(height: 48)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).font(.caption).foregroundStyle(color)
                Text(monitor.formatBytesForUI(bytes.reduce(0, +))).font(.title3.bold()).monospacedDigit().minimumScaleFactor(0.7)
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 即時速度的一欄：方向、目前速度、最近一分鐘的走勢，以及累計量與平均。
private struct NetworkLiveColumn: View {
    let title: String; let arrow: String; let speed: String; let total: String; let average: String; let history: [TrafficData]; let upload: Bool; let color: Color
    var body: some View {
        let parts = speed.split(separator: " ", maxSplits: 1)
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: arrow).font(.caption.bold()).foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: String(parts.first ?? "")).font(.system(size: 28, weight: .bold, design: .rounded))
                Text(verbatim: parts.count > 1 ? String(parts[1]) : "").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            }
            .minimumScaleFactor(0.7)
            Chart {
                ForEach(history) { d in
                    LineMark(x: .value("t", d.time), y: .value(title, upload ? d.uploadSpeed : d.downloadSpeed)).foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).interpolationMethod(.monotone)
                    AreaMark(x: .value("t", d.time), y: .value(title, upload ? d.uploadSpeed : d.downloadSpeed)).foregroundStyle(LinearGradient(colors: [color.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 34)
            Text("\(total) • 平均 \(average)").font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.75)
        }
        .monospacedDigit()
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NetworkDetailsPopover: View {
    @Bindable var monitor: SystemMonitor
    var body: some View {
        let speedTest = monitor.speedTest
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { monitor.refreshNetworkDetails() } label: { Label("刷新", systemImage: "arrow.clockwise") }.buttonStyle(.plain)
                Spacer()
                Text(verbatim: monitor.networkDetailStatus)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(monitor.networkConnectionStatus.color)
            }
            Divider()
            NetworkDetailLine(title: String(localized: "介面"), value: monitor.networkInterfaceName)
            NetworkDetailLine(title: String(localized: "本機 IP"), value: monitor.networkLocalIP, copyable: true)
            NetworkDetailLine(title: String(localized: "公網 IP"), value: monitor.networkPublicIP, copyable: true)
            NetworkDetailLine(title: String(localized: "預設閘道"), value: monitor.networkGateway)
            NetworkDetailLine(title: "DNS", value: monitor.networkDNS)
            if let wifi = monitor.wifiInfo {
                Divider()
                HStack {
                    Text("Wi‑Fi 詳情").font(.caption).foregroundStyle(monitor.accentColor).bold()
                    Spacer()
                    if wifi.ssid == nil { WiFiNameAccessButton(monitor: monitor) }
                }
                if let ssid = wifi.ssid { NetworkDetailLine(title: String(localized: "無線網路"), value: ssid) }
                NetworkDetailLine(title: String(localized: "頻道"), value: wifi.channel)
                NetworkDetailLine(title: String(localized: "訊號強度"), value: wifi.rssiText)
                NetworkDetailLine(title: String(localized: "傳輸率"), value: wifi.transmitRateText)
                NetworkDetailLine(title: String(localized: "安全性"), value: wifi.security)
                NetworkDetailLine(title: String(localized: "MAC 位址"), value: wifi.macAddress, copyable: true)
            }
            Divider()
            HStack {
                Text("網路測速").font(.caption).foregroundStyle(monitor.accentColor).bold()
                Spacer()
                if speedTest.isRunning {
                    ProgressView().controlSize(.small)
                    Button("停止") { speedTest.cancel() }.controlSize(.small)
                } else {
                    Button("開始測速") { speedTest.start() }.controlSize(.small)
                }
            }
            if speedTest.isRunning {
                Text("測速進行中，會產生實際流量…").font(.caption).foregroundStyle(.secondary)
            } else if let error = speedTest.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            }
            if let result = speedTest.lastResult {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("下載").font(.caption2).foregroundStyle(.secondary)
                        Text(verbatim: result.downloadText).font(.callout.bold()).foregroundStyle(.green)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("上傳").font(.caption2).foregroundStyle(.secondary)
                        Text(verbatim: result.uploadText).font(.callout.bold()).foregroundStyle(.pink)
                    }
                    Spacer()
                    if let latency = result.latencyText {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("延遲").font(.caption2).foregroundStyle(.secondary)
                            Text(verbatim: latency).font(.caption.weight(.semibold))
                        }
                    }
                }
                .monospacedDigit()
                Text("上次測速：\(result.testedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }.padding(16).frame(width: 290)
    }
}

struct NetworkDetailLine: View {
    let title: String; let value: String; var copyable = false
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.caption).foregroundStyle(.secondary); Text(value).font(.body).textSelection(.enabled) }
            Spacer(minLength: 8)
            if copyable { CopyButton(value: value) }
        }
    }
}
