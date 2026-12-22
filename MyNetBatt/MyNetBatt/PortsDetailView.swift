import SwiftUI

// MARK: - 連接埠頁

/// 連接埠頁上方的分段：每一段是一個次頁。
enum PortsSection: String, CaseIterable, Identifiable {
    case ports, displays, cables
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .ports: "連接埠"
        case .displays: "螢幕"
        case .cables: "我的線材"
        }
    }
}

/// 每個連接埠在傳什麼、誰在限速，以及外接的設備；螢幕細節與線材紀錄各有一個次頁。
struct PortsDetailView: View {
    @Bindable var monitor: SystemMonitor
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        let connected = monitor.portInfos.filter(\.isConnected).count
        let section = monitor.portsSection
        PageScroll {
            PageHeader(
                title: "連接埠",
                subtitle: connected == 0 ? String(localized: "連接埠、線材與 Thunderbolt 設備") : String(localized: "\(connected) 個連接埠使用中"),
                symbol: MainTab.ports.symbol, color: MainTab.ports.color
            ) {
                if section == .ports {
                    Toggle("技術細節", isOn: $monitor.portsShowTechDetails)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                Button {
                    monitor.fetchPortInfo()
                    monitor.fetchThunderboltDevices()
                } label: {
                    Label("重新整理", systemImage: "arrow.clockwise")
                }
            }

            Picker("分類", selection: $monitor.portsSection) {
                ForEach(PortsSection.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch section {
            case .ports:
                portsSection
                ExternalDevicesCard(monitor: monitor)
                Text("線材資訊來自線材內的 e‑marker 晶片；沒有晶片的基本線材、MagSafe 線讀不到規格。插拔後幾秒內會自動更新。")
                    .font(.caption).foregroundStyle(.secondary)
            case .displays:
                DisplaysSection(monitor: monitor)
            case .cables:
                CableLogCard(monitor: monitor)
            }
        }
        .scrollPosition($position)
        // 從列表下方點進次頁時，從頂端開始看。
        .onChange(of: section) { position.scrollTo(edge: .top) }
        .onAppear { monitor.fetchPortInfo() }
        // 離開後回到連接埠列表，下次進來從頭看起。
        .onDisappear { monitor.portsSection = .ports }
    }

    /// 充電狀態、使用中的連接埠各一張卡片，沒有在用的收成一行（打開技術細節時才逐一列出）。
    @ViewBuilder
    private var portsSection: some View {
        let active = monitor.portInfos.filter(\.needsAttentionOrConnected)
        let idle = monitor.portsHideIdle ? [] : monitor.portInfos.filter { !$0.needsAttentionOrConnected }
        PortsPowerCard(monitor: monitor)
        if active.isEmpty && idle.isEmpty {
            EmptyStateView(symbol: "cable.connector", title: monitor.portInfos.isEmpty ? "這台 Mac 沒有回報連接埠資訊" : "目前沒有連接埠在使用（已隱藏未使用的連接埠）")
                .cardSurface(cornerRadius: Metrics.panelRadius)
        }
        ForEach(monitor.portsShowTechDetails ? active + idle : active) { port in
            PortCard(port: port, showsTech: monitor.portsShowTechDetails, cableName: monitor.cableName(port.cable)) { monitor.portsSection = $0 }
        }
        if !idle.isEmpty && !monitor.portsShowTechDetails { IdlePortsCard(ports: idle) }
    }
}
