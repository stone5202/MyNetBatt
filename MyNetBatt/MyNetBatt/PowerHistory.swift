import Foundation

// MARK: - 充電功率紀錄（不碰系統介面，方便測試）

/// 接著電源時每分鐘一筆的功率。以整數陣列 [秒, 輸入, 電池]（0.1 W）儲存，24 小時約 30 KB。
nonisolated struct PowerSample: Codable, Equatable {
    let time: Date
    /// 充電器實際輸入的功率（瓦）；系統沒有回報時為 nil。
    let input: Double?
    /// 充進電池的功率（瓦）；接著充電器仍在放電時為負。
    let battery: Double

    init(time: Date, input: Double?, battery: Double) {
        self.time = time
        self.input = input
        self.battery = battery
    }

    init(from decoder: Decoder) throws {
        var values = try decoder.unkeyedContainer()
        time = Date(timeIntervalSince1970: TimeInterval(try values.decode(Int.self)))
        let rawInput = try values.decode(Int.self)
        input = rawInput < 0 ? nil : Double(rawInput) / 10
        battery = Double(try values.decode(Int.self)) / 10
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.unkeyedContainer()
        try values.encode(Int(time.timeIntervalSince1970))
        try values.encode(input.map { Int(($0 * 10).rounded()) } ?? -1)
        try values.encode(Int((battery * 10).rounded()))
    }
}

/// 圖上的一點；時間範圍較長時是好幾筆的平均。
nonisolated struct PowerPoint: Identifiable, Equatable {
    let time: Date
    let input: Double?
    let battery: Double
    /// 第幾段連續接著電源的期間；中間拔掉電源或睡眠時要斷開，不能連成一條線。
    let segment: Int
    /// 這一段只有這一點，畫線看不出來，要改畫圓點。
    var isAlone = false
    var id: Date { time }
}

nonisolated enum PowerHistory {
    static let interval: TimeInterval = 60
    static let span: TimeInterval = 24 * 3600

    /// 加入一筆並移除超過 24 小時的；距離上一筆不到一分鐘時回傳 nil（不用更新）。
    static func appending(_ sample: PowerSample, to history: [PowerSample]) -> [PowerSample]? {
        if let last = history.last {
            let gap = sample.time.timeIntervalSince(last.time)
            if gap >= 0, gap < interval { return nil }
        }
        // 系統時間被往回調時，移除「未來」的紀錄，圖上的時間才不會倒退。
        let kept = history.filter { $0.time < sample.time && sample.time.timeIntervalSince($0.time) <= span }
        return kept + [sample]
    }

    /// 最近幾小時的點，最多約 240 個；相隔超過 3 分鐘就分成新的一段。
    static func points(_ history: [PowerSample], hours: Double, now: Date) -> [PowerPoint] {
        let start = now.addingTimeInterval(-hours * 3600)
        let width = max(interval, hours * 3600 / 240)
        var result: [PowerPoint] = []
        var group: [PowerSample] = []
        var segment = 0

        func flush() {
            guard let first = group.first, let last = group.last else { return }
            let inputs = group.compactMap(\.input)
            result.append(PowerPoint(
                time: first.time.addingTimeInterval(last.time.timeIntervalSince(first.time) / 2),
                input: inputs.isEmpty ? nil : inputs.reduce(0, +) / Double(inputs.count),
                battery: group.map(\.battery).reduce(0, +) / Double(group.count), segment: segment))
            group = []
        }
        var previous: Date?
        for sample in history where sample.time >= start && sample.time <= now {
            if let previous, sample.time.timeIntervalSince(previous) > 180 {
                flush()
                segment += 1
            } else if let first = group.first, sample.time.timeIntervalSince(first.time) >= width {
                flush()
            }
            group.append(sample)
            previous = sample.time
        }
        flush()

        let counts = Dictionary(grouping: result, by: \.segment).mapValues(\.count)
        return result.map { point in
            var point = point
            point.isAlone = counts[point.segment] == 1
            return point
        }
    }

    /// 依剩餘分鐘數推算充滿的時刻，取最接近的 5 分鐘（估計值本來就會上下跳，不必精確到分）。
    static func fullTime(now: Date, minutes: Int) -> Date? {
        guard minutes > 0, minutes < 24 * 60 else { return nil }
        let target = now.timeIntervalSince1970 + Double(minutes) * 60
        let rounded = (target / 300).rounded() * 300
        return Date(timeIntervalSince1970: rounded > now.timeIntervalSince1970 ? rounded : rounded + 300)
    }
}
