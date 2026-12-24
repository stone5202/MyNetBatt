import SwiftUI
import AppKit

// MARK: - 懸浮視窗
/// 永遠置頂、不搶焦點的小視窗；只在開啟時建立，關閉後釋放，避免隱藏的畫面在背景重算。
final class FloatWindowController {
    private let monitor: SystemMonitor
    private var panel: NSPanel?
    private var moveObserver: NSObjectProtocol?
    private static let topLeftKey = "floatWindowTopLeft"
    /// 尚未有儲存位置時，等內容量出大小後放到主螢幕右上角。
    private var needsDefaultPlacement = false
    /// 內容第一次量出大小之前，視窗的尺寸只是暫定值。
    private var hasContentSize = false

    init(monitor: SystemMonitor) { self.monitor = monitor }

    /// 依目前設定顯示／隱藏視窗，並套用視窗層級的樣式。
    func update(appearance: NSAppearance?) {
        guard monitor.showFloatWindow else { close(); return }
        let panel = self.panel ?? makePanel()
        panel.appearance = appearance
        panel.hasShadow = monitor.floatShadow
        // 不透明度只作用在背景（FloatWindowView），文字與圖示維持不變；陰影依背景的透明程度重算。
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }

    private func close() {
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
        moveObserver = nil
        panel?.close()
        panel = nil
        hasContentSize = false
    }

    private func makePanel() -> NSPanel {
        // 視窗大小由內容回報後手動設定；讓 NSHostingController 自動調整視窗大小（preferredContentSize）
        // 在「大」尺寸時會於排版過程中堆疊溢位而當機。
        let rootView = FloatWindowView(monitor: monitor) { [weak self] size in
            DispatchQueue.main.async { self?.resize(to: size) }
        }
        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = []

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 44),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.contentView = hosting
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = monitor.floatShadow

        if let saved = UserDefaults.standard.string(forKey: Self.topLeftKey) {
            panel.setFrameTopLeftPoint(NSPointFromString(saved))
            // 螢幕配置改變後，儲存的位置可能已在畫面外。
            needsDefaultPlacement = !NSScreen.screens.contains { $0.frame.intersects(panel.frame) }
        } else {
            needsDefaultPlacement = true
        }

        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { notification in
            guard let window = notification.object as? NSWindow else { return }
            let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
            UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: Self.topLeftKey)
        }

        self.panel = panel
        return panel
    }

    /// 內容大小改變時以左上角為基準調整視窗；原本完整在畫面內的視窗變大後（例如換樣式）仍留在畫面內。
    private func resize(to size: CGSize) {
        guard let panel, size.width > 0, size.height > 0 else { return }
        let newSize = NSSize(width: ceil(size.width), height: ceil(size.height))
        var topLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        if needsDefaultPlacement, let visible = NSScreen.main?.visibleFrame {
            needsDefaultPlacement = false
            topLeft = NSPoint(x: visible.maxX - newSize.width - 20, y: visible.maxY - 20)
        } else if newSize == panel.frame.size {
            return
        }
        var frame = NSRect(x: topLeft.x, y: topLeft.y - newSize.height, width: newSize.width, height: newSize.height)
        if hasContentSize, let visible = panel.screen?.visibleFrame { frame = Self.keepVisible(frame, replacing: panel.frame, in: visible) }
        hasContentSize = true
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
    }

    /// 使用者刻意拖到畫面邊緣外的視窗不搬動。
    static func keepVisible(_ frame: NSRect, replacing old: NSRect, in visible: NSRect) -> NSRect {
        guard visible.contains(old) else { return frame }
        var frame = frame
        frame.origin.x = max(visible.minX, min(frame.minX, visible.maxX - frame.width))
        frame.origin.y = min(visible.maxY - frame.height, max(frame.minY, visible.minY))
        return frame
    }
}

/// 懸浮視窗的樣式；rawValue 會存檔，不可更動。
enum FloatStyle: Int, CaseIterable, Identifiable {
    case classic, rings, bars, graphs
    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .classic: return "橫條"
        case .rings: return "圓環"
        case .bars: return "清單"
        case .graphs: return "曲線"
        }
    }

    /// 設定頁縮圖的倍率，讓四種樣式在同樣大小的格子裡都放得下。
    var sampleScale: CGFloat {
        switch self {
        case .classic: return 0.95
        case .rings: return 0.72
        case .bars: return 0.62
        case .graphs: return 0.58
        }
    }
}

struct FloatWindowView: View {
    @Bindable var monitor: SystemMonitor
    var onSizeChange: (CGSize) -> Void = { _ in }

    /// 設定的尺寸（0 小、1 中、2 大）對應的倍率。
    static func scale(_ size: Int) -> CGFloat { [0.85, 1.0, 1.25][max(0, min(2, size))] }

    var body: some View {
        let scale = Self.scale(monitor.floatSize)
        let shape = RoundedRectangle(cornerRadius: 12 * scale, style: .continuous)
        FloatContent(monitor: monitor, style: FloatStyle(rawValue: monitor.floatStyle) ?? .classic, scale: scale)
            .background {
                Group {
                    if monitor.glassStyle {
                        Color.clear.glassEffect(.regular, in: shape)
                    } else if monitor.floatBlur {
                        // 懸浮視窗不會成為作用中視窗；SwiftUI 的 material 在非作用中視窗會變灰，因此用固定為 active 的版本。
                        BehindWindowMaterial()
                    } else {
                        Color(NSColor.windowBackgroundColor)
                    }
                }
                .opacity(monitor.floatOpacity)
            }
            .clipShape(shape)
            .overlay { if monitor.floatBorder { shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1) } }
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { onSizeChange($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .tint(monitor.accentColor)
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents(true)
            .contextMenu {
                Button("打開監控中心") { NotificationCenter.default.post(name: NSNotification.Name("OpenSettings"), object: nil) }
                Divider()
                Button("關閉懸浮視窗") { monitor.showFloatWindow = false }
            }
    }
}

/// 懸浮視窗的內容（不含背景）；設定頁的樣式選項也用它顯示實際的樣子。
struct FloatContent: View {
    @Bindable var monitor: SystemMonitor
    let style: FloatStyle
    let scale: CGFloat
    /// 設定頁的縮圖：固定只畫 CPU 與 GPU，看得出樣式就好。
    var isSample = false

    private struct Metric: Identifiable {
        let id: String
        let value: Double
        let color: Color
        let history: KeyPath<SystemMonitor, [SimpleData]>
    }

    /// 要顯示的系統負載；配色和總覽頁的小圓環相同。
    private var metrics: [Metric] {
        var list: [Metric] = []
        if isSample || monitor.floatShowCpu { list.append(Metric(id: "CPU", value: monitor.currentCpuUsage, color: .purple, history: \.cpuHistory)) }
        if isSample || monitor.floatShowGpu { list.append(Metric(id: "GPU", value: monitor.currentGpuUsage, color: .green, history: \.gpuHistory)) }
        if !isSample, monitor.floatShowMemory { list.append(Metric(id: "RAM", value: monitor.ramUsagePct, color: .orange, history: \.ramHistory)) }
        return list
    }

    /// 全部關掉時仍顯示網速，避免出現空白視窗。
    private var showsNet: Bool { !isSample && (monitor.floatShowNet || (!monitor.floatShowBattery && metrics.isEmpty)) }
    private var showsBattery: Bool { !isSample && monitor.floatShowBattery }

    var body: some View {
        Group {
            switch style {
            case .classic: classic
            case .rings: rings
            case .bars: bars
            case .graphs: graphs
            }
        }
        .padding(.horizontal, 12 * scale)
        .padding(.vertical, (style == .classic ? 7 : 10) * scale)
        .fixedSize()
    }

    // MARK: 橫條
    private var classic: some View {
        HStack(spacing: 10 * scale) {
            if showsNet { speeds }
            if showsBattery {
                if showsNet { separator }
                HStack(spacing: 5 * scale) {
                    batteryGlyph
                    batteryText(size: 12)
                }
            }
            if !metrics.isEmpty {
                if showsNet || showsBattery { separator }
                // 三項排成兩列會不整齊，改成一項一欄。
                if metrics.count == 3 {
                    ForEach(metrics) { metric in
                        VStack(spacing: 1 * scale) { label(metric.id, metric.color); number(metric.value) }
                            .frame(minWidth: 32 * scale)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 1 * scale) {
                        ForEach(metrics) { metric in
                            HStack(spacing: 4 * scale) {
                                label(metric.id, metric.color)
                                number(metric.value).frame(width: 34 * scale, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: 圓環
    private var rings: some View {
        HStack(spacing: 12 * scale) {
            if showsNet { speeds }
            ForEach(metrics) { metric in
                ring(metric.value, metric.color) { label(metric.id) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: metric.id))
                    .accessibilityValue(Text(verbatim: percent(metric.value)))
            }
            if showsBattery {
                ring(Double(monitor.batPct), monitor.displayedBatteryColor) {
                    Image(systemName: monitor.isPluggedIn ? "bolt.fill" : "battery.100percent")
                        .font(.system(size: 8.5 * scale, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("電池")
                .accessibilityValue(Text(verbatim: percent(Double(monitor.batPct))))
            }
        }
    }

    private func ring<Caption: View>(_ value: Double, _ color: Color, @ViewBuilder caption: () -> Caption) -> some View {
        VStack(spacing: 4 * scale) {
            RingGauge(fraction: value / 100, color: color, lineWidth: 4 * scale) {
                Text(verbatim: "\(Int(value.rounded()))")
                    .font(.system(size: 12 * scale, weight: .bold, design: .rounded).monospacedDigit())
            }
            .frame(width: 34 * scale, height: 34 * scale)
            caption().frame(height: 10 * scale)
        }
    }

    // MARK: 清單
    private var bars: some View {
        VStack(alignment: .leading, spacing: 7 * scale) {
            if showsNet {
                HStack(spacing: 6 * scale) {
                    speedRow(symbol: "arrow.down", text: monitor.downSpeedStr, color: Palette.download)
                    speedRow(symbol: "arrow.up", text: monitor.upSpeedStr, color: Palette.upload)
                }
            }
            ForEach(metrics) { metric in
                barRow(metric.value, metric.color) { label(metric.id) } value: { number(metric.value) }
            }
            if showsBattery {
                barRow(Double(monitor.batPct), monitor.displayedBatteryColor) { batteryGlyph } value: { batteryText(size: 11) }
            }
        }
    }

    private func barRow<Title: View, Value: View>(_ value: Double, _ color: Color, @ViewBuilder title: () -> Title, @ViewBuilder value text: () -> Value) -> some View {
        HStack(spacing: 6 * scale) {
            title().frame(width: 28 * scale, alignment: .leading)
            FloatMeter(fraction: value / 100, color: color).frame(width: 96 * scale, height: 5 * scale)
            text().frame(width: 36 * scale, alignment: .trailing)
        }
    }

    // MARK: 曲線
    private var graphs: some View {
        let cells = graphCells
        return Grid(horizontalSpacing: 10 * scale, verticalSpacing: 8 * scale) {
            ForEach(Array(stride(from: 0, to: cells.count, by: 2)), id: \.self) { index in
                GridRow {
                    if index + 1 < cells.count {
                        graphCell(cells[index])
                        graphCell(cells[index + 1])
                    } else {
                        // 落單的最後一格佔滿整列。
                        graphCell(cells[index]).gridCellColumns(cells.count > 1 ? 2 : 1)
                    }
                }
            }
        }
    }

    private enum GraphCell { case download, upload, metric(Metric), battery }

    private var graphCells: [GraphCell] {
        (showsNet ? [.download, .upload] : []) + metrics.map(GraphCell.metric) + (showsBattery ? [.battery] : [])
    }

    @ViewBuilder
    private func graphCell(_ cell: GraphCell) -> some View {
        switch cell {
        case .download: speedGraph("arrow.down", monitor.downSpeedStr, Palette.download, \.downloadSpeed)
        case .upload: speedGraph("arrow.up", monitor.upSpeedStr, Palette.upload, \.uploadSpeed)
        case .metric(let metric):
            graphFrame { label(metric.id) } value: { number(metric.value) } graph: {
                FloatSparkline(values: monitor[keyPath: metric.history].map(\.value), peak: 100, color: metric.color)
            }
        case .battery:
            // 電量幾分鐘內幾乎不變，畫成曲線看不出東西，改用長條。
            graphFrame { batteryGlyph } value: { batteryText(size: 11) } graph: {
                FloatMeter(fraction: Double(monitor.batPct) / 100, color: monitor.displayedBatteryColor).frame(height: 5 * scale)
            }
        }
    }

    private func speedGraph(_ symbol: String, _ text: String, _ color: Color, _ value: KeyPath<TrafficData, Double>) -> some View {
        let values = monitor.trafficHistory.map { $0[keyPath: value] }
        return graphFrame { arrow(symbol, color) } value: { speedText(text) } graph: {
            // 至少以 10 KB/s 為滿格，閒置時的零星流量才不會畫成大起大落。
            FloatSparkline(values: values, peak: max(10_240, values.max() ?? 0), color: color)
        }
    }

    private func graphFrame<Title: View, Value: View, Graph: View>(@ViewBuilder title: () -> Title, @ViewBuilder value: () -> Value, @ViewBuilder graph: () -> Graph) -> some View {
        VStack(spacing: 3 * scale) {
            HStack(spacing: 4 * scale) {
                title()
                Spacer(minLength: 0)
                value()
            }
            .frame(height: 14 * scale)
            graph().frame(height: 24 * scale)
        }
        .frame(minWidth: 92 * scale, maxWidth: .infinity)
    }

    // MARK: 共用元件
    private var separator: some View {
        Rectangle().fill(Color.primary.opacity(0.15)).frame(width: 1, height: 22 * scale)
    }

    private var speeds: some View {
        VStack(alignment: .leading, spacing: 1 * scale) {
            speedRow(symbol: "arrow.up", text: monitor.upSpeedStr, color: Palette.upload)
            speedRow(symbol: "arrow.down", text: monitor.downSpeedStr, color: Palette.download)
        }
    }

    private func speedRow(symbol: String, text: String, color: Color) -> some View {
        HStack(spacing: 4 * scale) {
            arrow(symbol, color)
            speedText(text).frame(width: 70 * scale, alignment: .leading)
        }
    }

    private func arrow(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 8.5 * scale, weight: .bold)).foregroundStyle(color)
    }

    private func speedText(_ text: String) -> some View {
        // 破 1000 的網速（例如「1023.9 MB/s」）比欄寬略長，縮小一點而不是折成兩行。
        Text(text).font(.system(size: 11 * scale, weight: .semibold, design: .rounded).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.8)
    }

    private var batteryGlyph: some View {
        BatteryGlyph(level: monitor.batPct, fill: monitor.displayedBatteryColor, plugged: monitor.isPluggedIn, height: 11 * scale)
    }

    private func batteryText(size: CGFloat) -> some View {
        Text("\(monitor.batPct)%")
            .font(.system(size: size * scale, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(monitor.isLowBatteryWarning ? Color.red : Color.primary)
    }

    private func label(_ title: String, _ color: Color = .secondary) -> some View {
        Text(verbatim: title).font(.system(size: 8.5 * scale, weight: .bold)).foregroundStyle(color)
    }

    private func number(_ value: Double) -> some View {
        Text(verbatim: percent(value)).font(.system(size: 11 * scale, weight: .semibold, design: .rounded).monospacedDigit())
    }

    private func percent(_ value: Double) -> String { String(format: "%.0f%%", value) }
}

/// 膠囊形的比例條。
private struct FloatMeter: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(color.opacity(0.2))
                .overlay(alignment: .leading) {
                    Capsule().fill(color).frame(width: max(geo.size.height, geo.size.width * max(0, min(1, fraction))))
                }
        }
        .accessibilityHidden(true)
    }
}

/// 最近 60 筆的走勢；剛啟動、筆數還不夠時靠右畫，和之後往左捲的方向一致。
private struct FloatSparkline: View {
    let values: [Double]
    let peak: Double
    let color: Color
    private static let capacity = 60

    var body: some View {
        Canvas { context, size in
            let values = values.suffix(Self.capacity)
            guard values.count > 1, peak > 0 else { return }
            let step = size.width / CGFloat(Self.capacity - 1)
            let start = size.width - step * CGFloat(values.count - 1)
            var line = Path()
            for (offset, value) in values.enumerated() {
                // 上下各留 1 點，線條才不會被切掉一半。
                let y = 1 + (size.height - 2) * (1 - CGFloat(max(0, min(1, value / peak))))
                let point = CGPoint(x: start + step * CGFloat(offset), y: y)
                if offset == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: start, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(
                Gradient(colors: [color.opacity(0.4), color.opacity(0.05)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityHidden(true)
    }
}
