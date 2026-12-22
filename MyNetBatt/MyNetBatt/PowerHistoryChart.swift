import SwiftUI
import Charts

/// 接著電源時的功率走勢：充電器輸入多少、其中多少充進電池；拔掉電源與睡眠的期間留白。
struct PowerHistoryChart: View {
    let history: [PowerSample]
    @State private var hours = 3.0
    /// 滑鼠指到的時間；沒有指著時圖例顯示最新一筆。
    @State private var hovered: Date?

    static let inputColor = Color.blue
    static let batteryColor = Color.green

    var body: some View {
        let now = Date()
        let points = PowerHistory.points(history, hours: hours, now: now)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Picker("範圍", selection: $hours) {
                    Text("3 小時").tag(3.0)
                    Text("24 小時").tag(24.0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 0)
                if let shown = shownPoint(points) { legend(shown) }
            }
            if points.isEmpty {
                Text("這段時間沒有接著電源。接上電源後每分鐘記錄一次功率。")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                chart(points, now: now)
            }
        }
    }

    private func shownPoint(_ points: [PowerPoint]) -> PowerPoint? {
        guard let hovered else { return points.last }
        return points.min { abs($0.time.timeIntervalSince(hovered)) < abs($1.time.timeIntervalSince(hovered)) }
    }

    private func legend(_ point: PowerPoint) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: SystemMonitor.clockFormatter.string(from: point.time)).foregroundStyle(.secondary)
            if let input = point.input { legendItem(String(localized: "充電器輸入"), input, Self.inputColor) }
            legendItem(String(localized: "充進電池"), point.battery, Self.batteryColor)
        }
        .font(.caption)
        .monospacedDigit()
        .lineLimit(1)
    }

    private func legendItem(_ title: String, _ watts: Double, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(color).frame(width: 12, height: 4)
            Text(title).foregroundStyle(.secondary)
            Text(verbatim: Self.watts(watts)).fontWeight(.semibold)
        }
        .accessibilityElement(children: .combine)
    }

    /// 四捨五入後是 0 就不帶負號。
    private static func watts(_ value: Double) -> String {
        String(format: "%.1f W", abs(value) < 0.05 ? 0 : value)
    }

    private func chart(_ points: [PowerPoint], now: Date) -> some View {
        let values = points.flatMap { [$0.input, $0.battery].compactMap { $0 } }
        let top = max(10, (values.max() ?? 0) * 1.1), bottom = min(0, (values.min() ?? 0) * 1.1)
        return Chart {
            ForEach(points) { point in
                if let input = point.input {
                    line(point, input, name: "input").foregroundStyle(Self.inputColor)
                }
                line(point, point.battery, name: "battery").foregroundStyle(Self.batteryColor)
                if point.isAlone {
                    if let input = point.input { dot(point, input).foregroundStyle(Self.inputColor) }
                    dot(point, point.battery).foregroundStyle(Self.batteryColor)
                }
            }
            if hovered != nil, let shown = shownPoint(points) {
                RuleMark(x: .value("時間", shown.time)).foregroundStyle(Color.secondary.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 1))
                if let input = shown.input { dot(shown, input).foregroundStyle(Self.inputColor) }
                dot(shown, shown.battery).foregroundStyle(Self.batteryColor)
            }
        }
        .chartXScale(domain: now.addingTimeInterval(-hours * 3600)...now)
        .chartYScale(domain: bottom...top)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                if let watts = value.as(Double.self) { AxisValueLabel("\(Int(watts)) W") }
            }
        }
        .chartXAxis {
            AxisMarks(values: axisDates(now: now)) { value in
                AxisGridLine()
                if let date = value.as(Date.self) { AxisValueLabel(SystemMonitor.clockFormatter.string(from: date)) }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let location) = phase, let plot = proxy.plotFrame {
                            hovered = proxy.value(atX: location.x - geometry[plot].minX)
                        } else {
                            hovered = nil
                        }
                    }
            }
        }
        .frame(height: 140)
        .accessibilityLabel("充電功率走勢")
    }

    private func line(_ point: PowerPoint, _ watts: Double, name: String) -> some ChartContent {
        LineMark(x: .value("時間", point.time), y: .value("功率", watts), series: .value("線", "\(name)-\(point.segment)"))
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private func dot(_ point: PowerPoint, _ watts: Double) -> some ChartContent {
        PointMark(x: .value("時間", point.time), y: .value("功率", watts)).symbolSize(40)
    }

    /// 對齊整點的刻度：3 小時每 30 分鐘、24 小時每 4 小時一格。
    private func axisDates(now: Date) -> [Date] {
        let start = now.addingTimeInterval(-hours * 3600)
        let step: TimeInterval = hours <= 3 ? 1800 : 4 * 3600
        return Array(stride(from: Calendar.current.startOfDay(for: start), through: now, by: step)).filter { $0 >= start }
    }
}
