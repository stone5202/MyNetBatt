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
