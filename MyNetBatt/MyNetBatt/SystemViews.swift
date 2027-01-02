import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

extension SystemMonitor {
    var memoryPressureLabel: String {
        switch memoryPressureLevel {
        case 4: return String(localized: "嚴重")
        case 2: return String(localized: "警告")
        default: return String(localized: "正常")
        }
    }

    var memoryPressureColor: Color {
        switch memoryPressureLevel {
        case 4: return .red
        case 2: return .yellow
        default: return .blue
        }
    }

    var memoryCachedText: String {
        let bytes = memoryParts.cached
        return bytes >= 1_073_741_824
            ? String(format: "%.1f GB", bytes / 1_073_741_824)
            : String(format: "%.0f MB", bytes / 1_048_576)
    }
}

// MARK: - 系統效能視窗
struct SystemDetailView: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        PageScroll {
                PageHeader(title: "系統效能", subtitle: monitor.cpuModelStr, symbol: MainTab.system.symbol, color: MainTab.system.color)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    SystemCard(
                        icon: "speedometer",
                        title: String(localized: "CPU 負載"),
                        value: String(format: "%.1f %%", monitor.currentCpuUsage),
                        progress: monitor.currentCpuUsage,
                        color: .purple
                    )
                    SystemCard(
                        icon: "gauge.with.dots.needle.67percent",
                        title: String(localized: "GPU 負載"),
                        value: String(format: "%.1f %%", monitor.currentGpuUsage),
                        progress: monitor.currentGpuUsage,
                        color: .green
                    )
                    SystemCard(
                        icon: "memorychip.fill",
                        title: String(localized: "實體記憶體"),
                        value: monitor.ramUsageStr,
                        detail: String(localized: "記憶體壓力 \(Int(monitor.memoryPressurePct.rounded()))% · \(monitor.memoryPressureLabel) · 快取 \(monitor.memoryCachedText)"),
                        progress: monitor.ramUsagePct,
                        color: monitor.memoryPressureColor
                    )
                    SystemCard(
                        icon: "arrow.up.arrow.down.circle.fill",
                        title: String(localized: "Swap 虛擬記憶體"),
                        value: monitor.swapUsageStr,
                        detail: String(localized: "已使用 \(Int(monitor.swapUsagePct.rounded()))%"),
                        progress: monitor.swapUsagePct,
                        color: .orange
                    )
                }

                HStack(alignment: .top, spacing: 14) {
                    Panel(title: "CPU 即時負載", symbol: "waveform.path.ecg", color: .purple) {
                        Chart {
                            ForEach(monitor.cpuHistory) { data in
                                LineMark(x: .value("時間", data.time), y: .value("使用率", data.value))
                                    .foregroundStyle(.purple)
                                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                                    .interpolationMethod(.monotone)
                                AreaMark(x: .value("時間", data.time), y: .value("使用率", data.value))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(
                                        LinearGradient(
                                            gradient: Gradient(colors: [.purple.opacity(0.35), .clear]),
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                            }
                        }
                        .frame(minHeight: 120)
                        .chartYScale(domain: 0...100)
                        .chartXAxis(.hidden)

                    }
                    Panel(title: "GPU 即時負載", symbol: "waveform.path.ecg", color: .green) {
                        Chart {
                            ForEach(monitor.gpuHistory) { data in
                                LineMark(x: .value("時間", data.time), y: .value("使用率", data.value))
                                    .foregroundStyle(.green)
                                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                                    .interpolationMethod(.monotone)
                                AreaMark(x: .value("時間", data.time), y: .value("使用率", data.value))
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(
                                        LinearGradient(
                                            gradient: Gradient(colors: [.green.opacity(0.30), .clear]),
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                            }
                        }
                        .frame(minHeight: 120)
                        .chartYScale(domain: 0...100)
                        .chartXAxis(.hidden)
                    }
                }

                VStack(spacing: 12) {
                    SystemInfoRow(icon: "macbook", color: .gray, title: String(localized: "Mac 型號"), value: monitor.macModelStr)
                    SystemInfoRow(icon: "cpu", color: .purple, title: String(localized: "處理器 (CPU)"), value: monitor.cpuModelStr)
                    SystemInfoRow(icon: "memorychip", color: .orange, title: String(localized: "顯示卡 (GPU)"), value: monitor.gpuModelStr)
                    SystemInfoRow(icon: monitor.thermalLevel.symbol, color: monitor.thermalLevel.color, title: String(localized: "散熱狀態"), value: "\(monitor.thermalLevel.title) · \(monitor.thermalLevel.detail)")
                    if !monitor.fans.isEmpty {
                        SystemInfoRow(icon: "fan.fill", color: .teal, title: String(localized: "風扇轉速"), value: monitor.fanSpeedText)
                            .monospacedDigit()
                    }
                    Divider()
                    HStack {
                        Spacer()
                        ActivityMonitorButton(compact: false)
                    }
                }
                .padding(Metrics.panelPadding)
                .cardSurface(cornerRadius: Metrics.panelRadius)

        }
        .task {
            while !Task.isCancelled {
                monitor.fetchFans()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

struct SystemCard: View {
    let icon: String
    let title: String
    let value: String
    var detail: String? = nil
    let progress: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).foregroundStyle(color).frame(width: 22)
                Text(title).font(.headline)
                Spacer()
            }

            Text(value)
                .font(.subheadline)
                .monospacedDigit()
                .bold()
                .lineLimit(2)
                .minimumScaleFactor(0.75)

            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            MeterBar(value: progress, color: color)
        }
        .padding(16)
        .cardSurface(cornerRadius: 12, fill: 0.1)
    }
}

struct StorageVolumesCard: View {
    @Bindable var monitor: SystemMonitor
    @State private var ejectingID: String?
    @State private var ejectError: String?
    @State private var ejectingAll = false

    private var ejectableCount: Int { monitor.storageVolumes.filter(\.isEjectable).count }

    private func ejectAll() {
        ejectingAll = true
        Task {
            let failures = await monitor.ejectAllVolumes()
            ejectingAll = false
            if !failures.isEmpty {
                ejectError = failures.map { String(localized: "\($0.name)：\($0.message)") }.joined(separator: "\n")
            }
        }
    }

    private func eject(_ volume: StorageVolumeInfo) {
        ejectingID = volume.id
        Task {
            ejectError = await monitor.ejectVolume(volume)
            ejectingID = nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                IconChip(symbol: "internaldrive.fill", color: .indigo, size: 24)
                Text("磁碟")
                    .font(.headline)
                Spacer()
                Text(monitor.storageVolumes.count > 1 ? "\(monitor.storageVolumes.count) 個磁碟區" : "Macintosh HD")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    AppActions.openStorageSettings()
                } label: {
                    Label("系統儲存空間設定", systemImage: "arrow.up.forward.square")
                }
                .controlSize(.small)
                .help("在系統設定中查看儲存空間分類與最佳化建議")
                // 內建磁碟不能退出；只有一顆外接磁碟時用該列的退出按鈕即可，避免看起來像會連內建磁碟一起退出。
                if ejectableCount > 1 {
                    if ejectingAll {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            ejectAll()
                        } label: {
                            Label("全部退出", systemImage: "eject")
                        }
                        .controlSize(.small)
                        .help("退出所有外接磁碟")
                    }
                }
            }

            if monitor.storageVolumes.isEmpty {
                StorageVolumeRow(
                    name: "Macintosh HD",
                    used: monitor.diskUsedStr,
                    free: monitor.diskFreeStr,
                    total: monitor.diskTotalStr,
                    pct: monitor.diskUsagePct,
                    subtitle: "/"
                )
            } else {
                ForEach(monitor.storageVolumes) { volume in
                    StorageVolumeRow(
                        name: volume.name,
                        used: monitor.formatStorageBytesForUI(volume.usedBytes),
                        free: monitor.formatStorageBytesForUI(volume.availableBytes),
                        total: monitor.formatStorageBytesForUI(volume.totalBytes),
                        pct: volume.usagePct,
                        subtitle: volume.isInternal ? String(localized: "內建磁碟") : volume.mountPath,
                        isEjecting: ejectingID == volume.id,
                        onEject: volume.isEjectable ? { eject(volume) } : nil
                    )
                    if volume.id != monitor.storageVolumes.last?.id { Divider() }
                }
            }
        }
        .padding(Metrics.panelPadding)
        .cardSurface(cornerRadius: Metrics.panelRadius)
        .alert("無法退出磁碟", isPresented: Binding(get: { ejectError != nil }, set: { if !$0 { ejectError = nil } })) {
            Button("好") { ejectError = nil }
        } message: {
            Text(ejectError ?? "")
        }
    }
}

struct StorageVolumeRow: View {
    let name: String
    let used: String
    let free: String
    let total: String
    let pct: Double
    let subtitle: String
    var isEjecting = false
    var onEject: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline)
                    Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text("\(String(format: "%.1f", pct))% 已使用")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if let onEject {
                    if isEjecting {
                        ProgressView().controlSize(.small)
                    } else {
                        Button(action: onEject) { Image(systemName: "eject.fill") }
                            .buttonStyle(.borderless)
                            .help("退出「\(name)」")
                            .accessibilityLabel("退出 \(name)")
                    }
                }
            }
            Text("已用 \(used) / 共 \(total)")
                .font(.subheadline.weight(.semibold)).monospacedDigit()
            Text("可用 \(free)")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            MeterBar(value: pct, color: .cyan)
        }
    }
}

struct SystemInfoRow: View {
    let icon: String
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack {
            Image(systemName: icon).foregroundStyle(color).frame(width: 24)
            Text(title).foregroundStyle(.secondary).font(.headline)
            Spacer()
            Text(value).bold().font(.headline)
        }
    }
}

/// 淡色底的結論：圖示、標題與說明。
struct StatusBanner: View {
    let symbol: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: symbol).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// 由左到右排列，排不下就換行；每個子元件保持完整、不會在中間斷開。
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].items.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row(items: [index], width: size.width, height: size.height))
            } else {
                rows[rows.count - 1].items.append(index)
                rows[rows.count - 1].width = needed
                rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            }
        }
        return rows.filter { !$0.items.isEmpty }
    }
}
