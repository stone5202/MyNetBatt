import SwiftUI
import Charts

// MARK: - CPU、記憶體、儲存空間小視窗（選單列）

struct CPUPopoverView: View {
    @Bindable var monitor: SystemMonitor
    let openDashboard: (MainTab) -> Void
    var onContentHeight: (CGFloat) -> Void = { _ in }

    var body: some View {
        PopoverShell(monitor: monitor, module: .cpu, title: Text(verbatim: "CPU"),
                     subtitle: Text("\(monitor.cpuModelStr) · \(ProcessInfo.processInfo.activeProcessorCount) 核心"), onContentHeight: onContentHeight) {
        } content: {
            WidgetCard {
                HStack(alignment: .lastTextBaseline) {
                    BigNumber(value: "\(Int(monitor.currentCpuUsage.rounded()))", unit: "%")
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: "\(Int((monitor.cpuHistory.map(\.value).max() ?? 0).rounded()))%").font(.title3.bold())
                        Text("過去 2 分鐘最高").font(.caption).foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                }
                Chart(monitor.cpuHistory) { data in
                    AreaMark(x: .value("時間", data.time), y: .value("使用率", data.value))
                        .foregroundStyle(LinearGradient(colors: [.purple.opacity(0.35), .purple.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("時間", data.time), y: .value("使用率", data.value))
                        .foregroundStyle(.purple)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: 0...100)
                .chartXAxis(.hidden)
                .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine(); AxisValueLabel().font(.caption2) } }
                .frame(height: 74)
            }
            HStack(spacing: 12) {
                InfoTile(symbol: "gauge.with.dots.needle.67percent", color: .green, value: "\(Int(monitor.currentGpuUsage.rounded()))%") { TileCaption(Text("GPU 負載")) }
                InfoTile(symbol: "bolt.fill", color: .yellow, value: monitor.systemLoadText) { TileCaption(Text("系統耗電")) }
            }
            WidgetCard {
                HStack(spacing: 10) {
                    Image(systemName: monitor.thermalLevel.symbol)
                        .foregroundStyle(monitor.thermalLevel.color)
                        .font(.title3)
                        .frame(width: 24)
                    Text("散熱狀態").font(.callout)
                    Text(verbatim: monitor.thermalLevel.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(monitor.thermalLevel.color)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(monitor.thermalLevel.color.opacity(0.14), in: Capsule())
                    Spacer(minLength: 8)
                    if !monitor.fans.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: "fan.fill").foregroundStyle(.teal).font(.caption)
                            Text(verbatim: monitor.fanSpeedText).font(.caption.bold()).monospacedDigit()
                        }
                        .help("風扇轉速")
                    }
                }
                .help(monitor.thermalLevel.detail)
            }
            TopAppsCard(title: "最耗 CPU 的 App", apps: monitor.topCpuApps) { String(format: "%.1f%%", $0) }
                .help("占整台 Mac 所有核心的百分比")
        } footer: {
            PopoverFooter(module: .cpu, openDashboard: openDashboard)
        }
    }
}

struct MemoryPopoverView: View {
    @Bindable var monitor: SystemMonitor
    let openDashboard: (MainTab) -> Void
    var onContentHeight: (CGFloat) -> Void = { _ in }

    private var parts: [(title: LocalizedStringKey, color: Color, bytes: Double)] {
        [("作用中", .orange, monitor.memoryParts.active), ("系統核心", .pink, monitor.memoryParts.wired), ("已壓縮", .purple, monitor.memoryParts.compressed)]
    }

    var body: some View {
        PopoverShell(monitor: monitor, module: .memory, title: Text("記憶體"), subtitle: Text("記憶體壓力：\(monitor.memoryPressureLabel)"),
                     onContentHeight: onContentHeight) {
        } content: {
            WidgetCard {
                HStack(alignment: .lastTextBaseline) {
                    BigNumber(value: "\(Int(monitor.ramUsagePct.rounded()))", unit: "%")
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: monitor.ramUsageStr).font(.title3.bold()).minimumScaleFactor(0.72)
                        Text("已使用／總容量").font(.caption).foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                }
                compositionBar
                HStack(spacing: 8) {
                    ForEach(parts.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Circle().fill(parts[index].color).frame(width: 7, height: 7)
                                Text(parts[index].title).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(verbatim: Self.gigabytes(parts[index].bytes)).font(.callout.weight(.semibold)).monospacedDigit()
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 2)
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.doc").font(.caption).foregroundStyle(.teal)
                    Text("快取檔案").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(verbatim: Self.gigabytes(monitor.memoryParts.cached))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
                .help("系統暫存在記憶體中的檔案，App 需要時會自動釋放")
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 12) {
                InfoTile(symbol: "gauge.with.dots.needle.33percent", color: monitor.memoryPressureColor, value: "\(Int(monitor.memoryPressurePct.rounded()))%") { TileCaption(Text("記憶體壓力")) }
                InfoTile(symbol: "arrow.up.arrow.down", color: .indigo, value: monitor.swapUsageStr.components(separatedBy: " / ")[0]) { TileCaption(Text("Swap 虛擬記憶體")) }
            }
            TopAppsCard(title: "最占記憶體的 App", apps: monitor.topMemoryApps) { Self.gigabytes($0) }
        } footer: {
            PopoverFooter(module: .memory, openDashboard: openDashboard)
        }
    }

    /// 三段相加等於上面的百分比，右邊留白的是可用的記憶體。
    private var compositionBar: some View {
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        return GeometryReader { geo in
            HStack(spacing: 1.5) {
                ForEach(parts.indices, id: \.self) { index in
                    Rectangle().fill(parts[index].color.gradient).frame(width: max(0, geo.size.width * parts[index].bytes / total - 1.5))
                }
                Spacer(minLength: 0)
            }
            .background(Color.secondary.opacity(0.16))
            .clipShape(Capsule())
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }

    private static func gigabytes(_ bytes: Double) -> String {
        bytes >= 1_073_741_824 ? String(format: "%.1f GB", bytes / 1_073_741_824) : String(format: "%.0f MB", bytes / 1_048_576)
    }
}

struct StoragePopoverView: View {
    @Bindable var monitor: SystemMonitor
    let openDashboard: (MainTab) -> Void
    var onContentHeight: (CGFloat) -> Void = { _ in }
    @Bindable private var scanner = StorageScanner.shared
    @State private var ejectingID: String?
    @State private var ejectError: String?

    var body: some View {
        let externals = monitor.storageVolumes.filter { !$0.isInternal }
        let free = monitor.diskFreeStr.split(separator: " ")
        PopoverShell(monitor: monitor, module: .disk, title: Text("儲存空間"),
                     subtitle: Text(verbatim: monitor.storageVolumes.first(where: \.isInternal)?.name ?? "Macintosh HD"), onContentHeight: onContentHeight) {
            Button {
                AppActions.openStorageSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.callout.weight(.semibold))
                    .frame(width: 34, height: 28)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("系統儲存空間設定")
            .accessibilityLabel("系統儲存空間設定")
        } content: {
            WidgetCard {
                HStack(alignment: .lastTextBaseline) {
                    BigNumber(value: String(free.first ?? "--"), unit: String(localized: "\(String(free.last ?? "GB")) 可用"))
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: "\(Int(monitor.diskUsagePct.rounded()))%").font(.title3.bold())
                        Text("已使用").font(.caption).foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                }
                MeterBar(value: monitor.diskUsagePct, color: monitor.diskUsagePct >= 95 ? .red : (monitor.diskUsagePct >= 85 ? .orange : .cyan), height: 9)
                Text("已用 \(monitor.diskUsedStr) / 共 \(monitor.diskTotalStr)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            if !externals.isEmpty {
                WidgetCard {
                    ForEach(externals) { volume in
                        StorageVolumeRow(
                            name: volume.name, used: monitor.formatStorageBytesForUI(volume.usedBytes), free: monitor.formatStorageBytesForUI(volume.availableBytes),
                            total: monitor.formatStorageBytesForUI(volume.totalBytes), pct: volume.usagePct, subtitle: volume.mountPath,
                            isEjecting: ejectingID == volume.id, onEject: volume.isEjectable ? { eject(volume) } : nil
                        )
                        if volume.id != externals.last?.id { Divider() }
                    }
                    // 小視窗裡不用提示框：提示框會讓小視窗關掉。
                    if let ejectError {
                        Label(ejectError, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            foldersCard
        } footer: {
            PopoverFooter(module: .disk, openDashboard: openDashboard)
        }
    }

    /// 監控中心「資料夾大小」的掃描結果，列出最大的幾個。
    private var foldersCard: some View {
        let folders = scanner.folderResults.filter { $0.status != .denied }.sorted { $0.bytes > $1.bytes }.prefix(5)
        let peak = Double(max(folders.first?.bytes ?? 1, 1))
        return WidgetCard {
            HStack {
                Label("資料夾大小", systemImage: "folder").font(.subheadline.bold())
                Spacer(minLength: 8)
                if scanner.isScanning {
                    ProgressView().controlSize(.small)
                    Button("停止") { scanner.cancel() }.controlSize(.small)
                } else {
                    Button(scanner.lastScan == nil ? "開始掃描" : "重新掃描") { scanner.scan() }.controlSize(.small)
                }
            }
            if folders.isEmpty {
                Text("掃描後會列出桌面、文件、下載項目等資料夾各占多少空間。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(folders) { folder in
                HStack(spacing: 9) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: folder.path)).resizable().frame(width: 20, height: 20)
                    Text(verbatim: folder.name).font(.caption).lineLimit(1).frame(width: 86, alignment: .leading)
                    MeterBar(value: Double(folder.bytes), total: peak, color: .indigo, height: 5)
                    Text(verbatim: monitor.formatStorageBytesForUI(folder.bytes)).font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 62, alignment: .trailing)
                }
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
}

/// 用量最高的五個 App；還沒讀到時保留相同高度，小視窗不會跳動。
private struct TopAppsCard: View {
    let title: LocalizedStringKey
    let apps: [AppLoad]
    let format: (Double) -> String

    var body: some View {
        WidgetCard {
            HStack {
                Label(title, systemImage: "list.number").font(.subheadline.bold())
                Spacer(minLength: 8)
                ActivityMonitorButton()
            }
            VStack(spacing: 7) {
                if apps.isEmpty { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                ForEach(apps) { app in
                    TopAppRow(app: app, valueText: format(app.value))
                }
            }
            .frame(height: 128, alignment: .top)
        }
    }
}

private struct TopAppRow: View {
    let app: AppLoad
    let valueText: String
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            AppIconView(pid: nil, name: app.name, bundlePath: app.bundlePath, size: 20)
            Text(verbatim: app.name).font(.caption).lineLimit(1)
            Spacer(minLength: 6)
            Text(verbatim: valueText).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            AppRowActionButton(bundlePath: app.bundlePath, hovering: hovering)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .appRowContextMenu(bundlePath: app.bundlePath)
    }
}
