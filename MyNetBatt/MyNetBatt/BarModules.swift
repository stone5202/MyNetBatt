import SwiftUI

// MARK: - 選單列小工具：名稱、外觀與開關

extension BarModule {
    var title: String {
        switch self {
        case .network: return String(localized: "網路")
        case .cpu: return "CPU"
        case .memory: return String(localized: "記憶體")
        case .disk: return String(localized: "儲存空間")
        case .battery: return String(localized: "電池")
        case .ports: return String(localized: "連接埠")
        }
    }

    var symbol: String {
        switch self {
        case .network: return "network"
        case .cpu: return "cpu.fill"
        case .memory: return "memorychip.fill"
        case .disk: return "internaldrive.fill"
        case .battery: return "battery.100percent.bolt"
        case .ports: return "cable.connector.horizontal"
        }
    }

    var color: Color {
        switch self {
        case .network: return .teal
        case .cpu: return .purple
        case .memory: return .orange
        case .disk: return .indigo
        case .battery: return .green
        case .ports: return .blue
        }
    }

    /// 監控中心裡對應的分頁。
    var tab: MainTab {
        switch self {
        case .network: return .network
        case .cpu, .memory: return .system
        case .disk: return .storage
        case .battery: return .battery
        case .ports: return .ports
        }
    }
}

extension BarLayout {
    /// 讀取存檔；從 5.0 以前升級時，由當時各項目的開關換成一個小工具一個項目。
    static func stored() -> BarLayout {
        if let groups = UserDefaults.standard.array(forKey: "barGroups") as? [[String]] {
            return BarLayout(stored: groups, slots: UserDefaults.standard.array(forKey: "barSlots") as? [Int] ?? [])
        }
        // 前兩個沿用舊版網路與電池的位置，其餘依舊版建立的先後。
        let legacy: [(BarModule, String, Bool)] = [
            (.network, "showNetModule", true), (.battery, "showBatModule", true), (.disk, "showDiskItem", false),
            (.memory, "showMemItem", false), (.cpu, "showCpuItem", false), (.ports, "showPortsItem", false)
        ]
        let on = legacy.enumerated().filter { storedSetting($0.element.1, $0.element.2) }
        var layout = BarLayout(stored: on.map { [$0.element.0.rawValue] }, slots: on.map(\.offset))
        // 舊版的「網速＋CPU」「網速＋記憶體」樣式換成同樣外觀的合併項目。
        let style = storedSetting("netSpeedStyle", 0)
        if style >= 6, storedSetting("showNetSpeed", true), let network = layout.groupIndex(of: .network) {
            layout.move(style == 6 ? .cpu : .memory, to: .group(network, at: 1))
        }
        return layout
    }
}

extension SystemMonitor {
    /// 同一個項目裡相鄰兩個小工具的間隔。
    static let barSpacing: CGFloat = 4

    func isBarModuleOn(_ module: BarModule) -> Bool { barLayout.groupIndex(of: module) != nil }

    /// 第一次使用導覽的開關；打開時自成一個項目，放在最左邊（系統放新項目的位置）。
    func barEnabledBinding(_ module: BarModule) -> Binding<Bool> {
        Binding(get: { self.isBarModuleOn(module) }, set: { on in
            guard on != self.isBarModuleOn(module) else { return }
            self.barLayout.move(module, to: on ? .newGroup(at: 0) : .hidden)
        })
    }

    /// 小工具在選單列上的寬度；選單列項目的長度、畫面與點擊位置的判斷都用這個值。
    func barWidth(_ module: BarModule, compact: Bool) -> CGFloat {
        if isBarGauge(module), GaugeBarView.modules.contains(module) { return GaugeBarView.width }
        switch module {
        case .network:
            let wifi = showWiFiSignal ? WiFiSignalIcon.width : 0
            guard showNetChart || showNetSpeed else { return showWiFiSignal ? wifi + 6 : 24 }
            var width: CGFloat = 6 + (showWiFiSignal ? wifi + 4 : 0)
            if showNetChart { width += netChartWidth + 2 }
            if showNetSpeed { width += netSpeedTextWidth(style: netSpeedStyle, compact: compact) }
            if showNetChart && showNetSpeed { width += 4 }
            return width
        case .battery:
            // 留一點餘裕給「100%」，避免被截斷成「…」。
            var width: CGFloat = 8
            if showBatText { width += compact ? 39 : 42 }
            if showBatIcon || !showBatText { width += batIconLarge ? (compact ? 24 : 28) : 22 }
            if showBatText && showBatIcon { width += 4 }
            return width
        case .cpu, .memory, .disk:
            return compact ? Self.metricColumnWidth : MetricBarView.width
        case .ports:
            return PortsBarView.showsWatts(self) ? PortsBarView.widthWithWatts : PortsBarView.width
        }
    }

    /// 一個項目裡各小工具的寬度；和別人排在一起時改用合併的樣式，字級一致。
    func barWidths(_ modules: [BarModule]) -> [(module: BarModule, width: Double)] {
        modules.map { ($0, barWidth($0, compact: modules.count > 1)) }
    }

    func barWidth(of modules: [BarModule]) -> CGFloat {
        barWidths(modules).reduce(0) { $0 + $1.width } + Self.barSpacing * CGFloat(max(0, modules.count - 1))
    }

    func saveBarLayout() {
        UserDefaults.standard.set(barLayout.storedGroups, forKey: "barGroups")
        UserDefaults.standard.set(barLayout.storedSlots, forKey: "barSlots")
    }

    /// CPU 或記憶體小視窗開著時，每 3 秒讀一次各 App 的用量；關閉後停止。
    func setProcessListVisible(_ modules: Set<BarModule>) {
        guard modules != processListModules else { return }
        processListModules = modules
        processListTask?.cancel()
        processListTask = nil
        guard !modules.isEmpty else { return }
        processListTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.fetchProcessLoads(cpu: modules.contains(.cpu), memory: modules.contains(.memory))
                if modules.contains(.cpu) { self?.fetchFans() }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func fetchProcessLoads(cpu: Bool, memory: Bool) {
        runExclusive("processLoads") {
            // ps 與 top 是系統內建、可讀取所有程序的工具；一般權限的 App 自己讀不到系統程序的用量。
            let entries = ProcessLoads.parsePS(self.runCommand("/bin/ps", ["-Ao", "pid=,pcpu=,comm="]))
            guard !entries.isEmpty else { return }
            let owner = { (pid: Int, process: String) in
                Self.processOwners.owner(pid: pid, processName: process).map { ($0.name, $0.bundlePath) }
            }
            Self.processOwners.retain(pids: Set(entries.map(\.pid)))
            let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
            let cpuLoads = cpu ? ProcessLoads.top(entries.map { ($0.pid, $0.path, $0.cpu / cores) }, limit: 5, owner: owner) : []
            var memoryLoads: [AppLoad] = []
            if memory {
                let sizes = ProcessLoads.parseTop(self.runCommand("/usr/bin/top", ["-l", "1", "-stats", "pid,mem"]))
                memoryLoads = ProcessLoads.top(entries.map { ($0.pid, $0.path, sizes[$0.pid] ?? 0) }, limit: 5, owner: owner)
            }
            let fCpu = cpuLoads, fMemory = memoryLoads
            await MainActor.run {
                if cpu { self.assignIfChanged(\.topCpuApps, fCpu) }
                if memory, !fMemory.isEmpty { self.assignIfChanged(\.topMemoryApps, fMemory) }
            }
        }
    }

    /// 和網路用量的快取分開：兩邊回報的程序名稱長度不同，共用會互相蓋掉。
    nonisolated private static let processOwners = AppOwnerResolver()
}
