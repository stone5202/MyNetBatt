import SwiftUI

// MARK: - 螢幕（連接埠頁的次頁）

/// 接在連接埠上的每台螢幕各一張卡片；沒有時顯示說明。
struct DisplaysSection: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        let ports = monitor.portInfos.filter { $0.isConnected && !$0.displays.isEmpty }
        if ports.isEmpty {
            EmptyStateView(symbol: "display", title: "沒有偵測到外接螢幕", message: "接在 USB‑C、Thunderbolt 或 HDMI 連接埠的螢幕會列在這裡。")
                .cardSurface(cornerRadius: Metrics.panelRadius)
        } else {
            ForEach(ports) { port in
                ForEach(port.displays) { DisplayCard(display: $0, portName: port.name) }
            }
            if ports.contains(where: { $0.displays.contains { $0.diagnosis?.requiredGbps != nil } }) {
                Text("「最高模式需要」以 8 bit 色彩、未壓縮計算；使用影像壓縮時，實際需要的頻寬會少很多。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// 一台外接螢幕：規格、診斷結論、連線數據，以及壓縮、更新率與 HDR。
private struct DisplayCard: View {
    let display: DisplayLink
    let portName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                IconChip(symbol: "display", color: .indigo, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: display.name).font(.headline)
                    Text(verbatim: portName).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if let best = display.diagnosis?.best {
                    Text("原生 \(best.resolutionText) · 最高 \(best.refreshText)").font(.callout).foregroundStyle(.secondary)
                }
            }
            if let diagnosis = display.diagnosis {
                StatusBanner(symbol: diagnosis.level.symbol, color: diagnosis.level.color, title: diagnosis.title, detail: diagnosis.detail)
            }
            HStack(spacing: 10) {
                if let need = display.diagnosis?.requiredGbps { InfoBox(title: String(localized: "最高模式需要"), value: String(format: "%.1f Gbps", need)) }
                if let have = display.diagnosis?.availableGbps { InfoBox(title: String(localized: "連線可用"), value: String(format: "%.1f Gbps", have)) }
                if display.lanes > 0 { InfoBox(title: String(localized: "通道"), value: display.maxLanes > 0 ? "\(display.lanes) / \(display.maxLanes)" : "\(display.lanes)") }
                if !display.rate.isEmpty { InfoBox(title: String(localized: "每條通道速率"), value: display.rate) }
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 7) {
                if !display.currentMode.isEmpty {
                    GridRow { label("目前模式"); Text(verbatim: display.currentMode) }
                }
                if let compression = display.pipe?.compression {
                    GridRow { label("影像壓縮（DSC）"); Text(Self.compressionText(compression)) }
                }
                if !display.offeredRefreshes.isEmpty {
                    GridRow { label("可選更新率"); refreshRates }
                }
                if let pipe = display.pipe {
                    GridRow { label("HDR"); Text(pipe.supportsHDR ? "螢幕支援" : "不支援") }
                    GridRow {
                        label("可變更新率")
                        if let range = pipe.variableRefresh { Text(verbatim: "\(range.lowerBound)–\(range.upperBound) Hz") } else { Text("不支援") }
                    }
                }
                if !display.madeBy.isEmpty {
                    GridRow { label("製造商與年份"); Text(verbatim: display.madeBy) }
                }
            }
            .font(.callout)
        }
        .monospacedDigit()
        .padding(Metrics.panelPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: Metrics.panelRadius)
    }

    private func label(_ title: LocalizedStringKey) -> some View { Text(title).foregroundStyle(.secondary) }

    /// 目前使用的更新率用粗體標示。
    private var refreshRates: some View {
        let current = display.diagnosis?.currentRefresh.map { Int($0.rounded()) }
        return HStack(spacing: 9) {
            ForEach(display.offeredRefreshes, id: \.self) { rate in
                Text(verbatim: "\(rate)")
                    .fontWeight(rate == current ? .bold : .regular)
                    .foregroundStyle(rate == current ? Color.primary : Color.secondary)
                    .accessibilityAddTraits(rate == current ? .isSelected : [])
            }
            Text(verbatim: "Hz").foregroundStyle(.secondary)
        }
    }

    private static func compressionText(_ compression: DisplayPipe.Compression) -> LocalizedStringKey {
        switch compression {
        case .notNeeded: "不需要，連線放得下目前的模式"
        case .required: "使用中，這條連線要壓縮才放得下目前的模式（正常現象）"
        case .mixed: "視色彩格式而定，macOS 沒有說明目前是否使用"
        }
    }
}

extension DisplayDiagnosis.Level {
    var symbol: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .good: .green
        case .info: .blue
        case .warning: .orange
        }
    }
}
