import Foundation

// MARK: - 提醒規則（不碰系統介面，方便測試）
nonisolated enum AlertPolicy {
    /// 低電量的多段提醒。回傳新的「已提醒門檻」與是否要送出通知。
    /// 通知關閉時不記錄已提醒，之後打開通知仍會在下一次取樣提醒。
    static func lowBattery(level: Int, plugged: Bool, alertLevels: Set<Int>, notified: Set<Int>, enabled: Bool) -> (notified: Set<Int>, notify: Bool) {
        guard !plugged, level > 0 else { return ([], false) }
        // 電量回升到門檻以上（例如充過電又拔掉）時，那個門檻重新計算。
        let still = notified.filter { level <= $0 }
        let crossed = alertLevels.filter { level <= $0 && !still.contains($0) }
        guard !crossed.isEmpty, enabled else { return (still, false) }
        // 一次經過好幾個門檻（例如啟動時就已經很低）只通知一次。
        return (still.union(crossed), true)
    }

    /// 周邊裝置：低於等於 10% 通知一次，回到 20% 以上才重新計算。回傳新的「已提醒裝置」與要通知的裝置名稱。
    static func peripherals(_ devices: [(name: String, level: Int?)], notified: Set<String>, enabled: Bool) -> (notified: Set<String>, notify: [String]) {
        var result = notified
        var notify: [String] = []
        for device in devices {
            guard let level = device.level else { continue }
            if level >= 20 { result.remove(device.name); continue }
            guard level <= 10, !result.contains(device.name), enabled else { continue }
            result.insert(device.name)
            notify.append(device.name)
        }
        return (result, notify)
    }

    /// 高溫：到門檻通知一次，降到門檻以下 3°C 才重新計算，溫度在門檻附近來回時不會重複通知。
    /// 通知關閉時不記錄已通知，之後打開通知時溫度仍偏高就會提醒。
    static func highTemperature(celsius: Double, threshold: Double, notified: Bool, enabled: Bool) -> (notified: Bool, notify: Bool) {
        if celsius < threshold - 3 { return (false, false) }
        guard celsius >= threshold, !notified, enabled else { return (notified, false) }
        return (true, true)
    }

    /// 耗電暴增：短暫的尖峰不算，放電功率要持續超過門檻一分鐘才通知；降到門檻的七成以下才重新計算。
    static func powerSurge(watts: Double, threshold: Double, start: Date?, notified: Bool, now: Date, enabled: Bool) -> (start: Date?, notified: Bool, notify: Bool) {
        guard watts >= threshold else { return (nil, watts < threshold * 0.7 ? false : notified, false) }
        guard let start else { return (now, notified, false) }
        guard now.timeIntervalSince(start) >= 60, !notified, enabled else { return (start, notified, false) }
        return (start, true, true)
    }

    /// 健康度下降通知的比較基準：這顆電池曾經見過的最低健康度。
    /// 循環次數變少代表換了電池或換了 Mac，舊電池的最低值不能再拿來比。
    /// `storedCycles` 是上次檢查時的循環次數；舊版沒有存，改從每日紀錄找最後一次循環次數變少的地方。
    static func healthBaseline(stored: Int?, storedCycles: Int?, health: Int, cycles: Int, log: [(health: Int, cycles: Int)]) -> Int {
        if let stored, let storedCycles { return cycles < storedCycles ? health : stored }
        let readings = log + [(health, cycles)]
        let replacedAt = readings.indices.dropFirst().last { readings[$0].cycles < readings[$0 - 1].cycles }
        if replacedAt == nil, let stored { return stored }
        // 不含這次的讀數，才比得出這次有沒有下降。
        return log[(replacedAt ?? 0)...].map(\.health).min() ?? health
    }

    /// 液體：每個連接埠偵測到時通知一次，乾了之後才重新計算。
    static func liquid(wet: Set<String>, notified: Set<String>, enabled: Bool) -> (notified: Set<String>, notify: Set<String>) {
        let still = notified.intersection(wet)
        return enabled ? (wet, wet.subtracting(still)) : (still, [])
    }
}
