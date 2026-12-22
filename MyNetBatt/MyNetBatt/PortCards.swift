import SwiftUI

// MARK: - 連接埠卡片的共用元件（監控中心與選單列小視窗）

/// 一行一項：圖示、名稱、說明，右側放數值或狀態；有動作時整列可以點，並顯示箭頭。
struct PortItemRow<Trailing: View>: View {
    let symbol: String
    var color: Color = .secondary
    let title: Text
    var detail: Text?
    var help: LocalizedStringKey?
    var action: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing
    @State private var hovering = false

    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .help(help ?? "")
        } else {
            content
        }
    }

    private var content: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                title.font(.callout.weight(.medium)).lineLimit(1)
                if let detail { detail.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            trailing()
            if action != nil {
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
        }
        .monospacedDigit()
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(hovering ? Color.secondary.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .padding(.horizontal, -6)
        .contentShape(Rectangle())
    }
}

extension PortItemRow where Trailing == EmptyView {
    init(symbol: String, color: Color = .secondary, title: Text, detail: Text? = nil, help: LocalizedStringKey? = nil, action: (() -> Void)? = nil) {
        self.init(symbol: symbol, color: color, title: title, detail: detail, help: help, action: action) { EmptyView() }
    }
}

/// 使用中的連接埠底下的各項：供電、線材、螢幕。點線材或螢幕會打開對應的次頁。
struct PortItemRows: View {
    let port: PortInfo
    let cableName: String?
    let openSection: (PortsSection) -> Void

    var body: some View {
        if let contract = port.power?.contract {
            PortItemRow(symbol: "bolt.fill", color: .green, title: Text("供電")) {
                Text(verbatim: contract.text).font(.callout)
            }
        }
        if let cable = port.cable {
            let spec = "\(cable.speed) · \(cable.watts) W · \(cable.kindText)"
            if cable.fingerprint.isEmpty {
                PortItemRow(symbol: "cable.connector", color: .orange, title: Text("線材"), detail: Text(verbatim: spec))
            } else {
                PortItemRow(symbol: "cable.connector", color: .orange, title: cableName.map { Text(verbatim: $0) } ?? Text("線材"), detail: Text(verbatim: spec),
                            help: "查看線材紀錄", action: { openSection(.cables) }) {
                    if cableName == nil { Text("取名字").font(.caption).foregroundStyle(.secondary) }
                }
            }
        } else if !port.isMagSafe && !port.id.hasPrefix("HDMI@") {
            PortItemRow(symbol: "cable.connector", title: Text("線材"), detail: Text("沒有 e‑marker 晶片或目前讀不到（基本線材最高 3 A／60 W）"))
        }
        ForEach(port.displays) { display in
            PortItemRow(symbol: "display", color: .indigo, title: Text(verbatim: display.name),
                        detail: display.currentMode.isEmpty ? nil : Text(verbatim: display.currentMode),
                        help: "查看螢幕詳細資訊", action: { openSection(.displays) }) {
                if let diagnosis = display.diagnosis {
                    HStack(spacing: 5) {
                        // 正常時只留綠色勾，需要注意的才寫出來。
                        if diagnosis.level != .good {
                            Text(verbatim: diagnosis.title).font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing).lineLimit(2)
                        }
                        Image(systemName: diagnosis.level.symbol).foregroundStyle(diagnosis.level.color)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: diagnosis.title))
                }
            }
        }
    }
}

extension PortInfo {
    var symbol: String { isMagSafe ? "magsafe.batterypack.fill" : (id.hasPrefix("HDMI@") ? "tv.fill" : "cable.connector") }

    /// 連線速度由哪幾段組成：Mac 的連接埠、線材、對端裝置各自的上限（Gb/s）；讀不到的不列。
    /// 只有 Thunderbolt／USB4 連線才有實際速度可以比較。
    var speedLimits: [(name: LocalizedStringKey, gbps: Double)] {
        guard link != nil else { return [] }
        let parts: [(LocalizedStringKey, Double?)] = [("Mac 連接埠", macMaxGbps), ("線材", cableGbps), ("裝置端", deviceMaxGbps)]
        return parts.compactMap { part in part.1.map { (part.0, $0) } }
    }

    /// 決定目前速度的那一段：上限最低、而且已經跑滿的只有一段時才指出來。
    var limitingIndex: Int? {
        guard let link, let lowest = speedLimits.map(\.gbps).min(), link.total + 0.01 >= lowest else { return nil }
        let indices = speedLimits.indices.filter { speedLimits[$0].gbps == lowest }
        return indices.count == 1 && speedLimits.count > 1 ? indices[0] : nil
    }
}

// MARK: - 監控中心

/// 使用中的一個連接埠：結論、速度比較，以及供電、線材與螢幕。
struct PortCard: View {
    let port: PortInfo
    let showsTech: Bool
    let cableName: String?
    let openSection: (PortsSection) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                IconChip(symbol: port.symbol, color: port.isConnected ? .blue : .gray, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: port.name).font(.headline)
                    Text(verbatim: port.isConnected ? (port.partner.isEmpty ? String(localized: "已連接") : port.partner) : String(localized: "未連接"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if port.isConnected { TransportTags(names: port.transportNames) }
            }
            if port.liquidDetected == true { LiquidBanner() }
            if port.isConnected {
                if let verdict = port.verdict {
                    StatusBanner(symbol: verdict.level.symbol, color: verdict.level.color, title: verdict.title, detail: verdict.detail)
                }
                if let link = port.link, !port.speedLimits.isEmpty { speedComparison(link) }
                VStack(spacing: 2) { PortItemRows(port: port, cableName: cableName, openSection: openSection) }
            }
            if showsTech, let tech = port.tech { PortTechView(port: port, tech: tech) }
        }
        .padding(Metrics.panelPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: Metrics.panelRadius)
    }

    /// 每一段的上限和實際速度畫成同一個比例的長條，看得出是誰決定了速度。
    private func speedComparison(_ link: LinkRate) -> some View {
        let limits = port.speedLimits, limiting = port.limitingIndex
        let top = max(limits.map(\.gbps).max() ?? 0, link.total)
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            ForEach(limits.indices, id: \.self) { index in
                bar(Text(limits[index].name), limits[index].gbps, top: top, color: .gray,
                    note: index == limiting ? Text("速度上限") : nil)
            }
            bar(Text("實際連線").fontWeight(.semibold), link.total, top: top, color: .blue, note: Text(verbatim: link.laneText))
        }
        .font(.callout)
        .monospacedDigit()
    }

    private func bar(_ title: Text, _ gbps: Double, top: Double, color: Color, note: Text?) -> some View {
        GridRow {
            title
            MeterBar(value: gbps, total: top, color: color, height: 8).accessibilityHidden(true)
            Text(verbatim: "\(LinkRate.gbps(gbps)) Gbps").gridColumnAlignment(.trailing)
            (note ?? Text(verbatim: "")).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 傳輸方式的標籤。
struct TransportTags: View {
    let names: [String]

    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 4) {
            ForEach(names, id: \.self) { name in
                Text(verbatim: name)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.14), in: Capsule())
            }
        }
    }
}

struct LiquidBanner: View {
    var body: some View {
        StatusBanner(symbol: "drop.triangle.fill", color: .red, title: String(localized: "偵測到液體"), detail: PortInfo.liquidAdvice)
    }
}

/// 接著電源時：有沒有在充電、為什麼，以及充電器與線材的搭配。
struct PortsPowerCard: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        if let state = monitor.chargeState {
            Panel(title: "充電", symbol: "bolt.fill", color: .green, accessory: {
                if monitor.chargerMaxWatts > 0 {
                    Text("\(monitor.chargerMaxWatts) W 充電器").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }) {
                ChargeStateBanner(state: state, chargerWatts: monitor.chargerMaxWatts)
                if let verdict = monitor.chargingVerdict {
                    Label {
                        Text(verbatim: verdict.text).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: verdict.limited ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(verdict.limited ? Color.orange : Color.green)
                    }
                    .font(.callout)
                }
            }
        }
    }
}

/// 沒有在用的連接埠收成一行。
struct IdlePortsCard: View {
    let ports: [PortInfo]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("未使用").font(.callout).foregroundStyle(.secondary)
            FlowLayout(spacing: 16, lineSpacing: 6) {
                ForEach(ports) { port in
                    Label { Text(verbatim: port.name) } icon: { Image(systemName: port.symbol).foregroundStyle(.secondary) }
                        .font(.callout).fixedSize()
                }
            }
        }
        .padding(.horizontal, Metrics.panelPadding)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: Metrics.panelRadius)
    }
}

/// 透過 Thunderbolt／USB‑C 接上的設備：右側是連線速度與 USB 配給的用電。
struct ExternalDevicesCard: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        Panel(title: "外接設備", symbol: "externaldrive.fill", color: .indigo, accessory: {
            Text(verbatim: monitor.thunderboltStatus).font(.caption).foregroundStyle(.secondary)
        }) {
            if monitor.thunderboltDevices.isEmpty {
                Text("沒有設備接入").foregroundStyle(.secondary)
            } else {
                VStack(spacing: 2) {
                    ForEach(monitor.thunderboltDevices) { device in
                        PortItemRow(symbol: device.symbol, color: .blue, title: Text(verbatim: device.name), detail: Text(verbatim: detail(device))) {
                            VStack(alignment: .trailing, spacing: 1) {
                                if !device.speed.isEmpty { Text(verbatim: device.speed).font(.callout.weight(.medium)) }
                                if !device.power.isEmpty { Text("最多 \(device.power)").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
        }
    }

    /// 序號與韌體只在打開技術細節時顯示。
    private func detail(_ device: ThunderboltDeviceInfo) -> String {
        var parts = [device.vendor, device.connection]
        if monitor.portsShowTechDetails {
            if !device.uid.isEmpty { parts.append("UID: \(device.uid)") }
            if !device.firmware.isEmpty { parts.append(String(localized: "韌體: \(device.firmware)")) }
        }
        return parts.joined(separator: " · ")
    }
}

extension ThunderboltDeviceInfo {
    var symbol: String { connection.hasPrefix("Thunderbolt") ? "bolt.horizontal.fill" : "externaldrive.connected.to.line.below" }
}

extension PortVerdict.Level {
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

/// 支援的傳輸方式、插拔次數、識別碼與供電檔位等技術細節。
struct PortTechView: View {
    let port: PortInfo
    let tech: PortTech

    var body: some View {
        let yes = String(localized: "是"), no = String(localized: "否")
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
            if !tech.supported.isEmpty {
                GridRow { Text("支援的傳輸方式").foregroundStyle(.secondary); Text(tech.supported.formatted(.list(type: .and))) }
            }
            if !port.transportNames.isEmpty {
                GridRow { Text("作用中").foregroundStyle(.secondary); Text(port.transportNames.formatted(.list(type: .and))) }
            }
            if let plug = tech.plugEvents {
                GridRow { Text("插拔次數").foregroundStyle(.secondary); Text("\(plug)") }
            }
            if let count = tech.connections {
                GridRow { Text("連線次數").foregroundStyle(.secondary); Text("\(count)") }
            }
            if let wet = port.liquidDetected {
                GridRow { Text("液體偵測").foregroundStyle(.secondary); Text(wet ? "偵測到液體" : "沒有液體").foregroundStyle(wet ? Color.red : Color.primary) }
            }
            if let over = tech.overcurrent {
                GridRow { Text("過電流次數").foregroundStyle(.secondary); Text("\(over)").foregroundStyle(over > 0 ? Color.orange : Color.primary) }
            }
            if port.isConnected, let active = tech.activeCable {
                GridRow { Text("主動式線材電子元件").foregroundStyle(.secondary); Text(active ? yes : no) }
            }
            if port.isConnected, let optical = tech.opticalCable {
                GridRow { Text("光纖線材").foregroundStyle(.secondary); Text(optical ? yes : no) }
            }
            if port.isConnected, let id = tech.partnerID {
                GridRow { Text("裝置識別碼").foregroundStyle(.secondary); Text(verbatim: id).textSelection(.enabled) }
            }
            if port.isConnected, let id = tech.cableID {
                GridRow { Text("線材識別碼").foregroundStyle(.secondary); Text(verbatim: id).textSelection(.enabled) }
            }
            if port.isConnected, let power = port.power, let contract = power.contract {
                GridRow {
                    Text("供電檔位").foregroundStyle(.secondary).gridCellAnchor(.topLeading)
                    Text(verbatim: power.pdos.map { "\($0.voltageText)  \($0.limitText)" }.joined(separator: "\n"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                GridRow { Text("目前協商").foregroundStyle(.secondary); Text(contract.text) }
            }
            if let health = port.power?.health {
                GridRow {
                    Text("PD 硬體重設").foregroundStyle(.secondary)
                    Text("\(health.hardResets)").foregroundStyle(health.hardResets > 0 ? Color.orange : Color.primary)
                }
                GridRow {
                    Text("短路偵測").foregroundStyle(.secondary)
                    Text("\(health.shortDetects)").foregroundStyle(health.shortDetects > 0 ? Color.orange : Color.primary)
                }
                GridRow { Text("控制器通訊錯誤").foregroundStyle(.secondary); Text("\(health.commErrors)") }
                GridRow { Text("角色切換失敗").foregroundStyle(.secondary); Text("\(health.roleSwapFailures)") }
            }
        }
        .font(.caption2.monospacedDigit())
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
