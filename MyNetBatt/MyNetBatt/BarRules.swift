import Foundation

// MARK: - 選單列小工具什麼時候出現

/// 一個小工具的顯示時機。
nonisolated enum BarRule: String, Sendable {
    case always
    /// 只在使用電池時出現。
    case onBattery
    /// 有狀況才出現：沒有網路、CPU 或記憶體偏高、磁碟快滿、電量低、連接埠有警告。
    case attention
    /// 平常收起來，按選單列上的箭頭才展開。
    case collapsed
}

extension BarModule {
    /// 這個小工具可以選的顯示時機。
    nonisolated var rules: [BarRule] { self == .battery ? [.always, .onBattery, .attention, .collapsed] : [.always, .attention, .collapsed] }
    /// 支援「標準／直條」兩種選單列樣式的小工具（連接埠只有圖示與瓦數）。
    nonisolated var supportsGauge: Bool { self != .ports }
    nonisolated static let gaugeModules: [BarModule] = allCases.filter(\.supportsGauge)
}

/// 選單列的「標準／直條」樣式：支援全域預設加上各小工具／各組個別覆寫。
nonisolated struct BarGaugeConfig: Equatable, Sendable {
    var fallback: Bool = false
    var overrides: [BarModule: Bool] = [:]

    func isGauge(_ module: BarModule) -> Bool {
        guard module.supportsGauge else { return false }
        return overrides[module] ?? fallback
    }

    mutating func setAll(_ gauge: Bool) {
        fallback = gauge
        overrides.removeAll()
    }

    mutating func set(_ gauge: Bool, for module: BarModule) {
        guard module.supportsGauge else { return }
        overrides[module] = gauge
        normalizeIfUniform(gauge)
    }

    mutating func set(_ gauge: Bool, for modules: [BarModule]) {
        for module in modules where module.supportsGauge {
            overrides[module] = gauge
        }
        normalizeIfUniform(gauge)
    }

    private mutating func normalizeIfUniform(_ gauge: Bool) {
        if BarModule.gaugeModules.allSatisfy({ isGauge($0) == gauge }) {
            fallback = gauge
            overrides.removeAll()
        }
    }

    /// 整組（或一組小工具）的樣式狀態：全直條回傳 true、全標準回傳 false、混用或沒有支援項目回傳 nil。
    func uniformState(for modules: [BarModule]) -> Bool? {
        let supported = modules.filter(\.supportsGauge)
        guard let first = supported.first else { return nil }
        let state = isGauge(first)
        return supported.allSatisfy { isGauge($0) == state } ? state : nil
    }

    var storedOverrides: [String: Bool] {
        Dictionary(uniqueKeysWithValues: overrides.map { ($0.key.rawValue, $0.value) })
    }

    static func overrides(from stored: [String: Bool]) -> [BarModule: Bool] {
        stored.reduce(into: [:]) { result, entry in
            guard let module = BarModule(rawValue: entry.key), module.supportsGauge else { return }
            result[module] = entry.value
        }
    }

    static let stylePrefix = "barGauge."

    /// 寫進 barOtherStyle（[String: Int]）以支援依外接螢幕／電源自動切換兩組樣式。
    func writeStyle(into dict: inout [String: Int]) {
        dict["barGauge"] = fallback ? 1 : 0
        for module in BarModule.gaugeModules {
            let key = Self.stylePrefix + module.rawValue
            if let value = overrides[module] {
                dict[key] = value ? 1 : 0
            } else {
                dict.removeValue(forKey: key)
            }
        }
    }

    /// 從 barOtherStyle 還原；舊版沒有 barGauge.<module> 鍵時自動沿用 barGauge。
    mutating func readStyle(from dict: [String: Int]) {
        if let base = dict["barGauge"] { fallback = base != 0 }
        var restored: [BarModule: Bool] = [:]
        for module in BarModule.gaugeModules {
            if let value = dict[Self.stylePrefix + module.rawValue] {
                restored[module] = value != 0
            }
        }
        overrides = restored
    }
}

/// 狀況要持續一段時間才算數，數值在門檻附近跳動或網路瞬斷時，選單列才不會一直閃。
nonisolated struct BarGate: Equatable {
    private(set) var isOn = false
    /// 和目前狀態不同的情況從什麼時候開始。
    private var since: Date?

    init(isOn: Bool = false) { self.isOn = isOn }

    /// rise：成立多久才打開；fall：不成立多久才關閉。
    @discardableResult
    mutating func update(_ value: Bool, at now: Date, rise: TimeInterval, fall: TimeInterval) -> Bool {
        guard value != isOn else { since = nil; return isOn }
        // 系統時間往回調時重新起算。
        let start = since.map { min($0, now) } ?? now
        since = start
        if now.timeIntervalSince(start) >= (value ? rise : fall) { isOn = value; since = nil }
        return isOn
    }
}

/// 依外接螢幕或電源自動切換整組排列。
nonisolated enum BarProfileTrigger: Int, CaseIterable, Sendable {
    case none, externalDisplay, power
}

extension BarLayout {
    /// 換成另一組排列。排列相同時沿用目前的項目編號，選單列上的內容才不會對錯位置。
    nonisolated func switched(to other: BarLayout) -> BarLayout { other.arrangement == arrangement ? self : other }
}
