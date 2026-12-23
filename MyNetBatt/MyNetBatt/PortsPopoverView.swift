import SwiftUI

// MARK: - 連接埠小視窗（選單列）
/// 一眼看完：有沒有在充電、每個使用中的連接埠跑多快與誰是上限、接了什麼。細節點一下到監控中心看。
struct PortsPopoverView: View {
    @Bindable var monitor: SystemMonitor
    /// 打開監控中心連接埠頁的指定次頁。
    let openDashboard: (PortsSection) -> Void
    /// 回報卡片區的實際高度，讓小視窗跟著內容伸縮。
    var onContentHeight: (CGFloat) -> Void = { _ in }

    var body: some View {
        let listed = monitor.portInfos.filter(\.needsAttentionOrConnected)
        let active = listed.filter(\.isConnected).count, idle = monitor.portInfos.count - listed.count
        PopoverShell(monitor: monitor, module: .ports, title: Text("連接埠"), subtitle: Text(active == 0 ? "沒有連接埠在使用" : "\(active) 個連接埠使用中"),
                     onContentHeight: onContentHeight) {
            Button {
                monitor.fetchPortInfo()
                monitor.fetchThunderboltDevices()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("重新整理")
            .accessibilityLabel("重新整理")
        } content: {
            if let state = monitor.chargeState { WidgetCard { ChargeStatusRow(monitor: monitor, state: state) } }
            if listed.isEmpty {
                WidgetCard {
                    Text("接上充電器、線材或裝置後，這裡會顯示連線速度與線材規格。")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(listed) { portCard($0) }
            }
            devicesCard
        } footer: {
            if idle > 0 { Text("\(idle) 個連接埠未使用").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Button("在監控中心查看") { openDashboard(.ports) }
        }
    }

    // MARK: 連接埠

    private func portCard(_ port: PortInfo) -> some View {
        WidgetCard {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: port.symbol).font(.title3).foregroundStyle(port.isConnected ? Color.blue : Color.secondary).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: port.name).font(.callout.weight(.semibold))
                    if !port.partner.isEmpty { Text(verbatim: port.partner).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                if port.isConnected { TransportTags(names: port.transportNames) }
            }
            if port.liquidDetected == true { LiquidBanner() }
            if port.isConnected {
                if let link = port.link, !port.speedLimits.isEmpty {
                    speedSummary(port, link)
                    if let verdict = port.verdict { verdictLine(verdict, Text(verbatim: verdict.detail).font(.caption).foregroundStyle(.secondary)) }
                } else if let verdict = port.verdict {
                    verdictLine(verdict, Text(verbatim: verdict.title).font(.callout))
                    if verdict.level != .good { explanation(Text(verbatim: verdict.detail)) }
                }
                Divider()
                VStack(spacing: 0) { PortItemRows(port: port, cableName: monitor.cableName(port.cable), openSection: openDashboard) }
            }
        }
    }

    /// 左邊是實際速度，右邊是 Mac、線材、裝置各自的上限；決定速度的那一格用藍底標出來。
    private func speedSummary(_ port: PortInfo, _ link: LinkRate) -> some View {
        let limits = port.speedLimits, limiting = port.limitingIndex
        return HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(verbatim: LinkRate.gbps(link.total)).font(.system(size: 34, weight: .bold, design: .rounded))
                    Text(verbatim: "Gbps").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text("實際連線").font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize()
            Spacer(minLength: 6)
            ForEach(limits.indices, id: \.self) { index in
                VStack(spacing: 1) {
                    Text(verbatim: LinkRate.gbps(limits[index].gbps)).font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text(limits[index].name).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(width: 62)
                .padding(.vertical, 6)
                .background(index == limiting ? Color.blue.opacity(0.18) : Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .monospacedDigit()
    }

    private func verdictLine(_ verdict: PortVerdict, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: verdict.level.symbol).foregroundStyle(verdict.level.color).font(.caption)
            text.fixedSize(horizontal: false, vertical: true)
        }
    }

    private func explanation(_ text: Text) -> some View {
        text.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 外接設備

    /// 已經寫在連接埠卡片上的裝置（例如 Thunderbolt 螢幕）不重複列。
    @ViewBuilder
    private var devicesCard: some View {
        let devices = monitor.thunderboltDevices.filter { device in !monitor.portInfos.contains { $0.isConnected && $0.partner.hasSuffix(device.name) } }
        if !devices.isEmpty {
            WidgetCard {
                Text("外接設備").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(devices) { device in
                    HStack(spacing: 10) {
                        Text(verbatim: device.name).font(.callout).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(verbatim: device.speed).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}
