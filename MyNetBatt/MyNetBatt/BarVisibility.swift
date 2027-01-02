import AppKit
import SwiftUI

// MARK: - 依顯示時機、收合與排列切換，決定選單列上現在有什麼

extension SystemMonitor {
    static func barRules(from stored: [String: String]) -> [BarModule: BarRule] {
        stored.reduce(into: [:]) { rules, entry in
            guard let module = BarModule(rawValue: entry.key), let rule = BarRule(rawValue: entry.value), module.rules.contains(rule) else { return }
            rules[module] = rule
        }
    }

    static func stored(_ rules: [BarModule: BarRule]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: rules.map { ($0.key.rawValue, $0.value.rawValue) })
    }

    func barRule(_ module: BarModule) -> BarRule { barRules[module] ?? .always }

    func barRuleBinding(_ module: BarModule) -> Binding<BarRule> {
        Binding(get: { self.barRule(module) }, set: { rule in
            guard rule != self.barRule(module) else { return }
            self.barGates[module] = nil
            self.barActive.remove(module)
            self.barRules[module] = rule == .always ? nil : rule
            self.updateBarVisibility()
        })
    }

    /// 選單列上要不要有展開／收合的箭頭。
    var usesBarToggle: Bool { barLayout.groups.contains { $0.modules.contains { barRule($0) == .collapsed } } }

    func isBarModuleShown(_ module: BarModule) -> Bool {
        barRule(module) == .always || barActive.contains(module) || barPinned.contains(module) || (barExpanded && usesBarToggle)
    }

    /// 一個選單列項目裡現在看得到的小工具。
    func visibleBarModules(in slot: Int) -> [BarModule] { barLayout.modules(in: slot).filter(isBarModuleShown) }

    /// 跟著系統資訊每 2 秒檢查一次，插拔電源時立刻檢查；沒有改變時不會動到選單列。
    func updateBarVisibility(at now: Date = Date()) {
        updateBarProfile(at: now)
        var active = Set<BarModule>()
        for (module, rule) in barRules {
            let value: Bool, rise: TimeInterval, fall: TimeInterval
            switch rule {
            case .always, .collapsed: continue
            // batPct 是 0 代表還沒讀到電池資料。
            case .onBattery: (value, rise, fall) = (batPct > 0 && !isPluggedIn, 0, 0)
            case .attention: (value, rise, fall) = (needsAttention(module), 6, 20)
            }
            if barGates[module, default: BarGate()].update(value, at: now, rise: rise, fall: fall) { active.insert(module) }
        }
        assignIfChanged(\.barActive, active)
    }

    /// 和小工具變色的時機一致，不用另外設門檻。
    private func needsAttention(_ module: BarModule) -> Bool {
        switch module {
        case .network: return captiveProblem || networkLink?.satisfied == false
        case .cpu, .memory, .disk: return barMetric(module).level > 0
        case .battery: return isLowBatteryWarning
        case .ports: return portInfos.contains { $0.liquidDetected == true || $0.verdict?.level == .warning }
        }
    }

    // MARK: 排列切換

    /// 目前符合哪一組；還不知道時為 nil（電池還沒讀到，或螢幕正在切換、一個都沒有）。
    private var barProfileCondition: Bool? {
        switch barProfileTrigger {
        case .none: return nil
        case .power: return batPct > 0 ? isPluggedIn : nil
        case .externalDisplay:
            let ids = NSScreen.screens.compactMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
            return ids.isEmpty ? nil : ids.contains { CGDisplayIsBuiltin($0) == 0 }
        }
    }

    private func updateBarProfile(at now: Date) {
        guard let condition = barProfileCondition else { return }
        // 接上螢幕或插拔電源時可能連續變動幾次，穩定後才換。
        var gate = barProfileGate
        gate.update(condition, at: now, rise: 3, fall: 3)
        assignIfChanged(\.barProfileGate, gate)
        applyBarProfile()
    }

    /// 換成該用的那一組；設定頁正在調整時以設定頁選的為準。
    func applyBarProfile() {
        guard barProfileTrigger != .none, (barEditSide ?? barProfileGate.isOn) != barProfileSide else { return }
        let layout = barLayout, rules = barRules, style = barStyle
        // 另一組還沒存過樣式時，沿用目前的樣式與顯示時機。
        let newRules = barOtherStyle.isEmpty ? rules : Self.barRules(from: barOtherRules)
        barProfileSide.toggle()
        // 顯示時機不同的小工具重新判斷。
        for module in BarModule.allCases where rules[module] != newRules[module] { barGates[module] = nil; barActive.remove(module) }
        barStyle = barOtherStyle
        barRules = newRules
        barLayout = layout.switched(to: barOtherLayout)
        (barOtherLayout, barOtherRules, barOtherStyle) = (layout, Self.stored(rules), style)
    }

    func setBarProfileTrigger(_ trigger: BarProfileTrigger) {
        guard trigger != barProfileTrigger else { return }
        barEditSide = nil
        barProfileTrigger = trigger
        guard trigger != .none else { return }
        // 目前的樣子算在現在的狀況；另一組第一次使用時從同樣的樣子開始改。
        if let condition = barProfileCondition { barProfileSide = condition }
        barProfileGate = BarGate(isOn: barProfileSide)
        if barOtherStyle.isEmpty { (barOtherLayout, barOtherRules, barOtherStyle) = (barLayout, Self.stored(barRules), barStyle) }
    }

    /// 「選單列」設定頁裡的樣式；圖示顏色與變紅的電量別的畫面也在用，不分組。
    private static let barStyleBools: [(key: String, path: ReferenceWritableKeyPath<SystemMonitor, Bool>)] = [
        ("showWiFiSignal", \.showWiFiSignal), ("showNetChart", \.showNetChart), ("netChartWide", \.netChartWide),
        ("showNetSpeed", \.showNetSpeed), ("netBarCompact", \.netBarCompact), ("showNetArrow", \.showNetArrow),
        ("showBatIcon", \.showBatIcon), ("showBatText", \.showBatText), ("batIconLarge", \.batIconLarge), ("showPortsWatts", \.showPortsWatts)
    ]
    private static let barStyleInts: [(key: String, path: ReferenceWritableKeyPath<SystemMonitor, Int>)] = [
        ("netChartStyle", \.netChartStyle), ("netSpeedStyle", \.netSpeedStyle), ("portsIconStyle", \.portsIconStyle)
    ]

    /// 目前的樣式設定；套用時沒列到的維持原樣。
    private var barStyle: [String: Int] {
        get {
            let bools = Self.barStyleBools.map { ($0.key, self[keyPath: $0.path] ? 1 : 0) }
            let ints = Self.barStyleInts.map { ($0.key, self[keyPath: $0.path]) }
            var result = Dictionary(uniqueKeysWithValues: bools + ints)
            barGaugeConfig.writeStyle(into: &result)
            return result
        }
        set {
            var nextGauge = barGaugeConfig
            nextGauge.readStyle(from: newValue)
            barGaugeConfig = nextGauge
            for (key, path) in Self.barStyleBools { if let value = newValue[key], (value != 0) != self[keyPath: path] { self[keyPath: path] = value != 0 } }
            for (key, path) in Self.barStyleInts { if let value = newValue[key], value != self[keyPath: path] { self[keyPath: path] = value } }
        }
    }

    func saveBarOtherLayout() {
        UserDefaults.standard.set(barOtherLayout.storedGroups, forKey: "barOtherGroups")
        UserDefaults.standard.set(barOtherLayout.storedSlots, forKey: "barOtherSlots")
    }
}

// MARK: 設定頁的文字

extension BarModule {
    func title(of rule: BarRule) -> String {
        switch (rule, self) {
        case (.always, _): return String(localized: "一律")
        case (.collapsed, _): return String(localized: "收進箭頭")
        case (.onBattery, _): return String(localized: "用電池時")
        case (.attention, .network): return String(localized: "沒有網路時")
        case (.attention, .cpu), (.attention, .memory): return String(localized: "偏高時")
        case (.attention, .disk): return String(localized: "快滿時")
        case (.attention, .battery): return String(localized: "電量低時")
        case (.attention, .ports): return String(localized: "有警告時")
        }
    }
}

extension BarProfileTrigger {
    var title: String {
        switch self {
        case .none: return String(localized: "不切換")
        case .externalDisplay: return String(localized: "外接螢幕")
        case .power: return String(localized: "電源")
        }
    }

    /// 兩組排列各自的名稱。
    func title(side: Bool) -> String {
        if self == .power { return side ? String(localized: "接著電源") : String(localized: "使用電池") }
        return side ? String(localized: "接外接螢幕") : String(localized: "只有內建螢幕")
    }
}
