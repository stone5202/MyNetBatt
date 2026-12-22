import Foundation

// MARK: - 睡眠耗電紀錄（不碰系統介面，方便測試）

/// 一次使用電池的睡眠：期間與前後的電量。
nonisolated struct SleepRecord: Codable, Equatable, Identifiable {
    let start: Date
    let end: Date
    let fromLevel: Int
    let toLevel: Int

    var id: Date { start }
    var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
    var drop: Int { max(0, fromLevel - toLevel) }
    var dropPerHour: Double { Double(drop) / (end.timeIntervalSince(start) / 3600) }
    /// 掉了 3% 以上，而且平均每小時 2% 以上。
    var isHigh: Bool { drop >= 3 && dropPerHour >= 2 }
}

nonisolated enum SleepLog {
    static let limit = 60

    /// 睡眠前後有接電源時，電量變化不代表睡眠耗電；不到 10 分鐘的睡眠也看不出來，都不記錄。
    static func record(start: Date, fromLevel: Int, pluggedBefore: Bool, end: Date, toLevel: Int, pluggedAfter: Bool) -> SleepRecord? {
        guard !pluggedBefore, !pluggedAfter, end.timeIntervalSince(start) >= 600 else { return nil }
        return SleepRecord(start: start, end: end, fromLevel: fromLevel, toLevel: toLevel)
    }

    static func appending(_ record: SleepRecord, to log: [SleepRecord]) -> [SleepRecord] {
        Array((log + [record]).suffix(limit))
    }

    /// 全部紀錄合計的平均每小時耗電（長的睡眠佔的比重較大）。
    static func averagePerHour(_ log: [SleepRecord]) -> Double? {
        let hours = log.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 3600 }
        return hours > 0 ? Double(log.reduce(0) { $0 + $1.drop }) / hours : nil
    }
}
