import Network
import SwiftUI

// MARK: - 選單列的直條樣式與 Wi‑Fi 訊號

extension SystemMonitor {
    /// level：0 正常、1 偏高、2 很高。記憶體用掉六七成是常態，所以看記憶體壓力而不是百分比。
    func barMetric(_ module: BarModule) -> (symbol: String, label: String, value: Double, level: Int) {
        // 先四捨五入再判斷，變色的時機才會和顯示的數字一致。
        func level(_ value: Double, _ high: Double, _ critical: Double) -> Int {
            let shown = value.rounded()
            return shown >= critical ? 2 : (shown >= high ? 1 : 0)
        }
        switch module {
        case .memory: return ("memorychip", "MEM", ramUsagePct, memoryPressureLevel >= 4 ? 2 : (memoryPressureLevel >= 2 ? 1 : 0))
        case .disk: return ("internaldrive", "DISK", diskUsagePct, level(diskUsagePct, 85, 95))
        case .battery: return ("battery.100percent", "BAT", Double(batPct), isLowBatteryWarning ? 2 : 0)
        default: return ("cpu", "CPU", currentCpuUsage, level(currentCpuUsage, 60, 85))
        }
    }
}

/// 左邊一根直條是用量，右邊是名稱與百分比。平常數字是單色，偏高才變橘色或紅色。
struct GaugeBarView: View {
    @Bindable var monitor: SystemMonitor
    let module: BarModule
    @Environment(\.colorScheme) private var colorScheme

    /// 有用量可以畫成直條的小工具；網路與連接埠沒有。
    static let modules: Set<BarModule> = [.cpu, .memory, .disk, .battery]
    static let width: CGFloat = 38
    private static let barHeight: CGFloat = 16

    var body: some View {
        let info = monitor.barMetric(module), percent = max(0, min(100, Int(info.value.rounded())))
        let warning = Self.color(level: info.level, dark: colorScheme == .dark)
        HStack(spacing: 4) {
            Capsule().fill(Color.primary.opacity(0.2))
                .overlay(alignment: .bottom) {
                    // 最短也畫成一個圓點，用量很低時才看得到。
                    if percent > 0 { Capsule().fill(warning).frame(height: max(4, Self.barHeight * CGFloat(percent) / 100)) }
                }
                .frame(width: 4, height: Self.barHeight)
            VStack(alignment: .leading, spacing: -2) {
                HStack(spacing: 1) {
                    Text(verbatim: info.label).font(.system(size: 8, weight: .bold))
                    if module == .battery && monitor.isPluggedIn { Image(systemName: "bolt.fill").font(.system(size: 7)) }
                }
                .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 0.5) {
                    // 三位數時縮小一點，寬度才不會變。
                    Text(verbatim: "\(percent)").font(.system(size: percent == 100 ? 10 : 11, weight: .bold).monospacedDigit())
                    Text(verbatim: "%").font(.system(size: 8, weight: .semibold)).opacity(0.7)
                }
                .foregroundStyle(info.level > 0 ? warning : .primary)
            }
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.leading, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// 深色與淺色選單列分開配色，在兩種底色上都看得清楚。
    static func color(level: Int, dark: Bool) -> Color {
        switch level {
        case 0: return dark ? Color(red: 0.36, green: 0.86, blue: 0.70) : Color(red: 0, green: 0.52, blue: 0.40)
        case 1: return dark ? Color(red: 1, green: 0.72, blue: 0.25) : Color(red: 0.66, green: 0.32, blue: 0)
        default: return dark ? Color(red: 1, green: 0.45, blue: 0.40) : Color(red: 0.80, green: 0.10, blue: 0.10)
        }
    }
}

/// 直條樣式的兩行網速：箭頭、靠右對齊的數字、單位各占固定寬度，位數改變時不會左右晃。
struct GaugeSpeedLines: View {
    let monitor: SystemMonitor
    private static let arrowWidth: CGFloat = 9, numberWidth: CGFloat = 28

    static func width(narrow: Bool) -> CGFloat { arrowWidth + numberWidth + 2 + unitWidth(narrow: narrow) }
    private static func unitWidth(narrow: Bool) -> CGFloat { narrow ? 14 : 21 }

    var body: some View {
        VStack(alignment: .leading, spacing: -2) {
            line(monitor.upSpeedStr, arrow: "↑")
            line(monitor.downSpeedStr, arrow: "↓")
        }
    }

    /// speed 是「23.5 MB/s」這樣的文字（見 formatSpeed）。
    private func line(_ speed: String, arrow: String) -> some View {
        let parts = speed.split(separator: " ", maxSplits: 1).map(String.init)
        let unit = parts.count > 1 ? parts[1] : "", narrow = monitor.netBarCompact
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: arrow).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                .frame(width: Self.arrowWidth, alignment: .leading)
            FittedText(text: parts.first ?? "", width: Self.numberWidth, size: 10, weight: .bold)
                .frame(width: Self.numberWidth, alignment: .trailing)
            FittedText(text: narrow ? unit.replacingOccurrences(of: "/s", with: "") : unit, width: Self.unitWidth(narrow: narrow), size: 8, weight: .semibold)
                .foregroundStyle(.secondary)
                .frame(width: Self.unitWidth(narrow: narrow), alignment: .leading)
                .padding(.leading, 2)
        }
    }
}

// MARK: - Wi‑Fi 訊號

/// 對外連線的種類，由 NWPath 判斷。
nonisolated struct NetworkLink: Equatable, Sendable {
    var satisfied: Bool
    /// 個人熱點或行動網路。
    var expensive: Bool
    var wired: Bool

    init(satisfied: Bool, expensive: Bool, wired: Bool) {
        self.satisfied = satisfied
        self.expensive = expensive
        self.wired = wired
    }

    init(_ path: NWPath) {
        // 依優先順序排列；開著 VPN 時第一個會是通道，要看底下實際用的是有線還是 Wi‑Fi。
        let physical = path.availableInterfaces.first { $0.type == .wiredEthernet || $0.type == .wifi }
        self.init(satisfied: path.status == .satisfied, expensive: path.isExpensive, wired: physical?.type == .wiredEthernet)
    }
}

nonisolated enum BarWiFiState: Equatable {
    /// 訊號 1～3 格。
    case signal(Int)
    case hotspot, wired, problem, disconnected, off

    /// bars：SystemMonitor.signalBars 的 0～4；沒有連上 Wi‑Fi 時為 nil。
    static func resolve(link: NetworkLink?, poweredOn: Bool, bars: Int?, captiveProblem: Bool) -> BarWiFiState {
        if let link, link.satisfied, link.wired { return link.expensive ? .hotspot : .wired }
        guard poweredOn else { return .off }
        guard let bars else { return .disconnected }
        if captiveProblem || link?.satisfied == false { return .problem }
        if link?.expensive == true { return .hotspot }
        return .signal(max(1, min(3, bars)))
    }

    var symbol: String {
        switch self {
        case .signal, .disconnected: return "wifi"
        case .hotspot: return "personalhotspot"
        case .wired: return "network"
        case .problem: return "wifi.exclamationmark"
        case .off: return "wifi.slash"
        }
    }

    var title: String {
        switch self {
        case .signal(let bars): return String(localized: "Wi‑Fi 訊號 \(bars) 格，共 3 格")
        case .hotspot: return String(localized: "個人熱點")
        case .wired: return String(localized: "有線網路")
        case .problem: return String(localized: "Wi‑Fi 需要登入或沒有網路")
        case .disconnected: return String(localized: "沒有連上 Wi‑Fi")
        case .off: return String(localized: "Wi‑Fi 已關閉")
        }
    }
}

struct WiFiSignalIcon: View {
    let state: BarWiFiState
    @Environment(\.colorScheme) private var colorScheme
    static let width: CGFloat = 18

    var body: some View {
        // 三格各占三分之一，取中間值才不會落在分界上。
        let value: Double = if case .signal(let bars) = state { (Double(bars) - 0.5) / 3 } else { state == .disconnected ? 0 : 1 }
        Image(systemName: state.symbol, variableValue: value)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(state == .problem ? GaugeBarView.color(level: 1, dark: colorScheme == .dark) : .primary)
            .opacity(state == .off ? 0.6 : 1)
            .frame(width: Self.width)
    }
}

extension SystemMonitor {
    var barWiFi: BarWiFiState {
        .resolve(link: networkLink, poweredOn: wifiPoweredOn, bars: wifiInfo.map { Self.signalBars(rssi: $0.rssi) }, captiveProblem: captiveProblem)
    }

    /// 網路頁面已自行更新訊號，但「沒有網路時」即使沒開訊號圖示也需要確認連線恢復。
    func refreshWiFiSignalIfNeeded() {
        guard isBarModuleOn(.network), showWiFiSignal || barRule(.network) == .attention,
              Date().timeIntervalSince(lastWiFiSignalCheck) >= 10 else { return }
        lastWiFiSignalCheck = Date()
        if showWiFiSignal, perAppUsageViewers.isEmpty { fetchWiFiInfo() }
        // 沒有啟用的自動登入規則時，引擎不會定時檢查；有問題才再查，恢復後就停。
        if captiveProblem, !CaptiveStore.shared.rules.contains(where: \.enabled) { CaptiveEngine.shared.scheduleCheck(after: 0) }
    }
}
