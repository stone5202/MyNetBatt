import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

// MARK: - 狀態列視圖
struct NetworkBarView: View {
    @Bindable var monitor: SystemMonitor
    var compact = false
    var body: some View {
        HStack(spacing: 4) {
            if monitor.showWiFiSignal { WiFiSignalIcon(state: monitor.barWiFi) }
            if monitor.showNetChart {
                MiniGraphView(
                    history: Array(monitor.trafficHistory.suffix(monitor.netChartPoints)),
                    globalMaxDl: monitor.trafficHistory.map(\.downloadSpeed).max() ?? 1,
                    globalMaxUl: monitor.trafficHistory.map(\.uploadSpeed).max() ?? 1,
                    style: monitor.netChartStyle, points: monitor.netChartPoints
                )
                .frame(width: monitor.netChartWidth, height: 16)
            }
            if monitor.showNetSpeed {
                NetSpeedLabel(monitor: monitor, style: monitor.netSpeedStyle, compact: compact)
            }
            // 圖表和網速都關掉時至少留一個圖示，才看得到、點得到。
            if !monitor.showNetChart && !monitor.showNetSpeed && !monitor.showWiFiSignal {
                Image(systemName: "network").font(.system(size: 13, weight: .medium))
            }
        }
        .padding(.horizontal, 2).frame(maxHeight: .infinity)
    }
}

/// 選單列的網速文字；設定頁的樣式預覽也用同一個畫面，所見即所得。
struct NetSpeedLabel: View {
    let monitor: SystemMonitor
    let style: Int
    /// 和其他小工具合併時，兩行的字級放大一點，和旁邊的百分比一致。
    var compact = false
    private var twoLineSize: CGFloat { compact ? 10 : 9 }
    /// 直條樣式用單色，顏色只留給需要注意的狀態。
    private var upColor: Color { monitor.isBarGauge(.network) ? .primary : .green }
    private var downColor: Color { monitor.isBarGauge(.network) ? .primary : .cyan }

    static let styleNames: [LocalizedStringKey] = ["上傳＋下載（兩行）", "僅上傳", "僅下載", "上傳＋下載合計", "上傳＋下載（單行）", "速度＋今日用量"]

    var body: some View {
        Group {
            switch style {
            case 1, 2:
                singleLine(monitor.barSpeedText(upload: style == 1), color: style == 1 ? upColor : downColor)
            case 3:
                singleLine(monitor.barText(monitor.totalSpeedStr, arrow: "⇅"), color: .primary)
            case 4:
                HStack(spacing: 6) {
                    singleLine(monitor.barSpeedText(upload: true), color: upColor)
                        .frame(width: monitor.netSpeedTextWidth(style: 1, compact: compact), alignment: .leading)
                    singleLine(monitor.barSpeedText(upload: false), color: downColor)
                        .frame(width: monitor.netSpeedTextWidth(style: 1, compact: compact), alignment: .leading)
                }
            case 5:
                HStack(spacing: 6) {
                    speedOverUsage(upload: true, color: upColor)
                    speedOverUsage(upload: false, color: downColor)
                }
            default:
                if monitor.isBarGauge(.network) { GaugeSpeedLines(monitor: monitor) } else { twoLineSpeeds }
            }
        }
        .frame(width: monitor.netSpeedTextWidth(style: style, compact: compact), alignment: .leading)
    }

    private var twoLineSpeeds: some View {
        VStack(alignment: .leading, spacing: -2) {
            FittedText(text: monitor.barSpeedText(upload: true), width: lineWidth, size: twoLineSize, weight: .bold).foregroundColor(.green)
            FittedText(text: monitor.barSpeedText(upload: false), width: lineWidth, size: twoLineSize, weight: .bold).foregroundColor(.cyan)
        }
    }

    /// 兩行樣式一行的寬度；「速度＋今日用量」是這樣的兩欄並排，中間隔 6 點。
    private var lineWidth: CGFloat { style == 5 ? (monitor.netSpeedTextWidth(style: 5, compact: compact) - 6) / 2 : monitor.netSpeedTextWidth(style: 0, compact: compact) }

    private func singleLine(_ text: String, color: Color) -> some View {
        Text(text)
            .foregroundColor(color)
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    /// 上面是即時速度，下面是今天累計的用量。
    private func speedOverUsage(upload: Bool, color: Color) -> some View {
        VStack(alignment: .leading, spacing: -2) {
            FittedText(text: monitor.barSpeedText(upload: upload), width: lineWidth, size: twoLineSize, weight: .bold).foregroundColor(color)
            FittedText(text: upload ? monitor.todayUpStr : monitor.todayDownStr, width: lineWidth, size: 8, weight: .semibold).foregroundStyle(.secondary)
        }
        .frame(width: lineWidth, alignment: .leading)
    }
}

/// 放不下時縮小字級的單行文字，不會截成「…」。
/// 不用 minimumScaleFactor：同一段文字先以合併的字級畫過，再畫單獨顯示的字級時，SwiftUI 會算錯而截斷。
struct FittedText: View {
    let text: String
    let width: CGFloat
    let size: CGFloat
    let weight: NSFont.Weight

    var body: some View {
        var font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        while font.pointSize > size * 0.6, (text as NSString).size(withAttributes: [.font: font]).width > width {
            font = .monospacedDigitSystemFont(ofSize: font.pointSize - 0.25, weight: weight)
        }
        return Text(verbatim: text).font(Font(font)).lineLimit(1)
    }
}

struct BatteryBarView: View {
    @Bindable var monitor: SystemMonitor
    /// 和其他小工具合併時縮小一點，和旁邊的百分比一致。
    var compact = false
    var body: some View {
        HStack(spacing: 2) {
            if monitor.showBatText {
                Text("\(monitor.batPct)%")
                    .font(.system(size: compact ? 11 : 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(monitor.isLowBatteryWarning ? Color.red : Color.primary)
            }
            // 百分比和圖示都關掉時仍顯示圖示，才看得到、點得到。
            if monitor.showBatIcon || !monitor.showBatText {
                BatteryGlyph(
                    level: monitor.batPct, fill: monitor.displayedBatteryColor, plugged: monitor.isPluggedIn,
                    outline: monitor.isLowBatteryWarning ? .red : .primary, height: monitor.batIconLarge ? (compact ? 10.5 : 12.5) : 9
                )
            }
        }
        .padding(.horizontal, 2).frame(maxHeight: .infinity)
    }
}

/// CPU、記憶體、儲存空間的選單列小工具：單獨顯示時是圖示加百分比；
/// 合併時改成上面小字標題、下面百分比，寬度只要一半，用量偏高時變色。
struct MetricBarView: View {
    @Bindable var monitor: SystemMonitor
    let module: BarModule
    var compact = false

    /// 剛好放下圖示和兩位數；100% 時數字略縮，不為了少見的情況一直占著位置。
    static let width: CGFloat = 46

    var body: some View {
        let info = monitor.barMetric(module), percent = Text(verbatim: "\(Int(info.value.rounded()))%")
        Group {
            if compact {
                VStack(spacing: -2) {
                    Text(verbatim: info.label).font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                    percent.font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle([Color.primary, .orange, .red][info.level])
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            } else {
                HStack(spacing: 2) {
                    Image(systemName: info.symbol).font(.system(size: 12, weight: .medium))
                    percent.font(.system(size: 12, weight: .medium).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 一個小工具在選單列上的樣子；設定頁的排列畫面也用同一個畫面。
struct BarWidgetView: View {
    @Bindable var monitor: SystemMonitor
    let module: BarModule
    /// 和其他小工具排在同一個項目裡。
    let compact: Bool

    var body: some View {
        Group {
            if monitor.isBarGauge(module), GaugeBarView.modules.contains(module) {
                GaugeBarView(monitor: monitor, module: module)
            } else {
                switch module {
                case .network: NetworkBarView(monitor: monitor, compact: compact)
                case .battery: BatteryBarView(monitor: monitor, compact: compact)
                case .ports: PortsBarView(monitor: monitor, compact: compact)
                case .cpu, .memory, .disk: MetricBarView(monitor: monitor, module: module, compact: compact)
                }
            }
        }
        .frame(width: monitor.barWidth(module, compact: compact), height: 22)
    }
}

/// 選單列上的一個項目。
struct BarSlotView: View {
    @Bindable var monitor: SystemMonitor
    let slot: Int

    var body: some View {
        let modules = monitor.visibleBarModules(in: slot)
        HStack(spacing: SystemMonitor.barSpacing) {
            ForEach(modules) { BarWidgetView(monitor: monitor, module: $0, compact: modules.count > 1) }
        }
    }
}

/// 選單列的連接埠圖示：有連接埠被線材限速時加一個橘色圓點，偵測到液體時為紅色。
struct PortsBarView: View {
    @Bindable var monitor: SystemMonitor
    var compact = false
    static let width: CGFloat = 28
    /// 加上功率文字時的寬度（例如「65 W」）。
    static let widthWithWatts: CGFloat = 64
    /// 可選的圖示樣式：直立線材、橫向線材、閃電、插頭、電源線。
    static let symbols = ["cable.connector", "cable.connector.horizontal", "bolt.fill", "powerplug.fill", "powercord.fill"]

    /// 設定打開且接著電源時，在圖示旁顯示瓦數（寬度只隨插拔改變，數字跳動不會讓選單列位移）。
    static func showsWatts(_ monitor: SystemMonitor) -> Bool {
        monitor.showPortsWatts && monitor.isPluggedIn
    }

    var body: some View {
        let wet = monitor.portInfos.contains { $0.liquidDetected == true }
        let warning = wet || monitor.portInfos.contains { $0.verdict?.level == .warning }
        let symbol = Self.symbols.indices.contains(monitor.portsIconStyle) ? Self.symbols[monitor.portsIconStyle] : Self.symbols[1]
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 12 : 13, weight: .medium))
                .overlay(alignment: .topTrailing) {
                    if warning { Circle().fill(wet ? Color.red : Color.orange).frame(width: 6, height: 6).offset(x: 3, y: -2) }
                }
            if Self.showsWatts(monitor) {
                Text(verbatim: monitor.powerInWatts > 0 ? "\(Int(monitor.powerInWatts.rounded())) W" : "-- W")
                    .font(.system(size: compact ? 11 : 12, weight: .medium).monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 自繪的電池圖示，預設與系統電池圖示同尺寸（含正極約 27×12.5 pt），電量依實際百分比連續填充。
/// 接上電源時閃電會超出外框上下緣，並在外框與填色上留出一圈間隙。
/// 外框與填色共用同一張畫布與座標，避免分開排版時像素捨入不同而錯開。
struct BatteryGlyph: View {
    let level: Int
    let fill: Color
    let plugged: Bool
    var outline: Color = .primary
    var height: CGFloat = 12.5
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let scale = max(1, displayScale)
        let pixels = { (value: CGFloat) -> CGFloat in max(1, (value * scale).rounded(.toNearestOrEven)) / scale }
        // 高度取偶數像素，在 22 點高的選單列項目裡才能剛好置中。
        let evenPixels = { (value: CGFloat) -> CGFloat in max(1, (value * scale / 2).rounded()) * 2 / scale }
        let shell = CGSize(width: pixels(height * 2), height: evenPixels(height))
        let line = pixels(height * 0.1)
        let inset = line + pixels(height * 0.09)
        // 上下留給閃電超出外框的部分，多一個像素給反鋸齒。
        let boltSize = CGSize(width: height * 0.6, height: height * 1.22)
        let margin = (max(0, (boltSize.height - shell.height) / 2 * scale).rounded(.up) + 1) / scale
        let gap = pixels(height * 0.07)
        let tip = CGSize(width: pixels(height * 0.12), height: evenPixels(shell.height * 0.36))
        let fraction = CGFloat(max(0, min(100, level))) / 100

        Canvas { context, _ in
            let frame = CGRect(origin: CGPoint(x: 0, y: margin), size: shell)
            context.stroke(
                Path(roundedRect: frame.insetBy(dx: line / 2, dy: line / 2), cornerRadius: height * 0.3 - line / 2, style: .continuous),
                with: .color(outline.opacity(0.55)), lineWidth: line
            )
            if fraction > 0 {
                var bar = frame.insetBy(dx: inset, dy: inset)
                bar.size.width = max(1 / scale, bar.width * fraction)
                context.fill(Path(roundedRect: bar, cornerRadius: min(height * 0.15, bar.width / 2), style: .continuous), with: .color(fill))
            }

            // 正極：右側為圓角的半膠囊形。
            let tipRect = CGRect(x: frame.maxX + gap, y: frame.midY - tip.height / 2, width: tip.width, height: tip.height)
            let tipShape = UnevenRoundedRectangle(bottomTrailingRadius: height * 0.12, topTrailingRadius: height * 0.12)
            context.fill(tipShape.path(in: tipRect), with: .color(outline.opacity(0.55)))

            if plugged {
                let bolt = BatteryBoltShape().path(in: CGRect(
                    x: frame.midX - boltSize.width / 2, y: frame.midY - boltSize.height / 2, width: boltSize.width, height: boltSize.height
                ))
                var cutout = context
                cutout.blendMode = .destinationOut
                cutout.stroke(bolt, with: .color(.black), style: StrokeStyle(lineWidth: height * 0.26, lineJoin: .round))
                context.fill(bolt, with: .color(outline))
            }
        }
        .frame(width: shell.width + gap + tip.width, height: shell.height + margin * 2)
        .padding(.vertical, -margin)
        // 電量與供電狀態由旁邊的文字或選單列按鈕說明。
        .accessibilityHidden(true)
    }
}

private struct BatteryBoltShape: Shape {
    func path(in rect: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [
            (0.64, 0.0), (0.06, 0.57), (0.45, 0.57), (0.34, 1.0), (0.94, 0.42), (0.55, 0.42)
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: rect.minX + point.0 * rect.width, y: rect.minY + point.1 * rect.height)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// 選單列的迷你流量圖。樣式：0 = 重疊面積、1 = 上下鏡像（上傳在上、下載在下）、2 = 長條。
struct MiniGraphView: View {
    var history: [TrafficData]; var globalMaxDl: Double; var globalMaxUl: Double
    var style: Int = 0
    var points: Int = 6

    var body: some View {
        Canvas { context, size in
            let frame = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 3)
            context.fill(frame, with: .color(Color.primary.opacity(0.08)))
            guard history.count > 1 else { return }
            // 縱軸至少 100 KB/s，閒置時不會把雜訊放大成滿格。
            let maxDl = max(globalMaxDl, 102400), maxUl = max(globalMaxUl, 102400)
            let stepX = size.width / CGFloat(max(points - 1, 1))
            // 資料不足一整排時靠右對齊，最新的點永遠在最右邊。
            let offsetX = CGFloat(points - history.count) * stepX

            switch style {
            case 1:
                let mid = size.height / 2
                var ul = Path(), dl = Path()
                for (i, data) in history.enumerated() {
                    let x = offsetX + CGFloat(i) * stepX
                    let up = mid - CGFloat(data.uploadSpeed / maxUl) * (mid - 1)
                    let down = mid + CGFloat(data.downloadSpeed / maxDl) * (mid - 1)
                    if i == 0 { ul.move(to: CGPoint(x: x, y: mid)); dl.move(to: CGPoint(x: x, y: mid)) }
                    ul.addLine(to: CGPoint(x: x, y: up)); dl.addLine(to: CGPoint(x: x, y: down))
                }
                let lastX = offsetX + CGFloat(history.count - 1) * stepX
                ul.addLine(to: CGPoint(x: lastX, y: mid)); ul.closeSubpath()
                dl.addLine(to: CGPoint(x: lastX, y: mid)); dl.closeSubpath()
                context.fill(ul, with: .color(.green.opacity(0.85)))
                context.fill(dl, with: .color(.cyan.opacity(0.85)))
                context.fill(Path(CGRect(x: 0, y: mid - 0.25, width: size.width, height: 0.5)), with: .color(Color.primary.opacity(0.3)))
            case 2:
                let barWidth = max(1, stepX * 0.36)
                for (i, data) in history.enumerated() {
                    let x = offsetX + CGFloat(i) * stepX
                    let dlHeight = max(0.5, CGFloat(data.downloadSpeed / maxDl) * (size.height - 1))
                    let ulHeight = max(0.5, CGFloat(data.uploadSpeed / maxUl) * (size.height - 1))
                    context.fill(Path(roundedRect: CGRect(x: x - barWidth, y: size.height - ulHeight, width: barWidth, height: ulHeight), cornerRadius: 0.5), with: .color(.green))
                    context.fill(Path(roundedRect: CGRect(x: x, y: size.height - dlHeight, width: barWidth, height: dlHeight), cornerRadius: 0.5), with: .color(.cyan))
                }
            default:
                var dlPath = Path(), ulPath = Path()
                for (i, data) in history.enumerated() {
                    let x = offsetX + CGFloat(i) * stepX
                    let dlY = size.height - CGFloat(data.downloadSpeed / maxDl) * size.height
                    let ulY = size.height - CGFloat(data.uploadSpeed / maxUl) * size.height
                    if i == 0 { dlPath.move(to: CGPoint(x: x, y: dlY)); ulPath.move(to: CGPoint(x: x, y: ulY)) }
                    else { dlPath.addLine(to: CGPoint(x: x, y: dlY)); ulPath.addLine(to: CGPoint(x: x, y: ulY)) }
                }
                let lastX = offsetX + CGFloat(history.count - 1) * stepX
                for (path, color) in [(dlPath, Color.cyan), (ulPath, Color.green)] {
                    var area = path
                    area.addLine(to: CGPoint(x: lastX, y: size.height)); area.addLine(to: CGPoint(x: offsetX, y: size.height)); area.closeSubpath()
                    context.fill(area, with: .color(color.opacity(0.3)))
                    context.stroke(path, with: .color(color), lineWidth: 1.0)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }
}
