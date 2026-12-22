import Foundation

// MARK: - 匯出成 CSV（不碰系統介面，方便測試）

/// 一個 CSV 檔：UTF‑8 加 BOM、CRLF 換行，Excel 直接打開中文不會變成亂碼。
nonisolated struct CSVFile {
    let name: String
    let header: [String]
    let rows: [[String]]

    var text: String {
        "\u{FEFF}" + ([header] + rows).map { $0.map(Self.field).joined(separator: ",") + "\r\n" }.joined()
    }

    private static func field(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// 來自外部的名稱（例如程序名稱）以 = + - @ 開頭時，試算表會當成公式執行；前面加單引號。
    static func plainText(_ value: String) -> String {
        guard let first = value.first, "=+-@\t".contains(first) else { return value }
        return "'" + value
    }
}

enum DataExport {
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private static func watts(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "" }

    static func battery(_ history: [BatteryData]) -> CSVFile {
        CSVFile(name: String(localized: "電量"),
                header: [String(localized: "時間"), String(localized: "電量（%）"), String(localized: "接著電源")],
                rows: history.map { [timeFormatter.string(from: $0.time), "\($0.level)", $0.plugged.map { $0 ? "1" : "0" } ?? ""] })
    }

    static func power(_ history: [PowerSample]) -> CSVFile {
        CSVFile(name: String(localized: "充電功率"),
                header: [String(localized: "時間"), String(localized: "充電器輸入（W）"), String(localized: "充進電池（W）")],
                rows: history.map { [timeFormatter.string(from: $0.time), watts($0.input), watts($0.battery)] })
    }

    static func health(_ log: [BatteryHealthEntry]) -> CSVFile {
        CSVFile(name: String(localized: "電池健康"),
                header: [String(localized: "日期"), String(localized: "健康度（%）"), String(localized: "循環次數")],
                rows: log.map { [$0.day, "\($0.health)", "\($0.cycles)"] })
    }

    static func sleep(_ log: [SleepRecord]) -> CSVFile {
        CSVFile(name: String(localized: "睡眠耗電"),
                header: [String(localized: "開始"), String(localized: "喚醒"), String(localized: "睡前電量（%）"), String(localized: "喚醒電量（%）"), String(localized: "每小時耗電（%）")],
                rows: log.map { [timeFormatter.string(from: $0.start), timeFormatter.string(from: $0.end), "\($0.fromLevel)", "\($0.toLevel)", String(format: "%.2f", $0.dropPerHour)] })
    }

    /// 每日或每月的 App 用量；舊紀錄沒有區分方向時，上傳與下載相加會小於合計。
    static func usage(name: String, period: String, totals: [String: [String: UInt64]], split: [String: [String: [UInt64]]]) -> CSVFile {
        let rows = totals.keys.sorted().flatMap { key in
            (totals[key] ?? [:]).sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { app, bytes in
                let pair = split[key]?[app] ?? []
                return [key, CSVFile.plainText(app), pair.count == 2 ? "\(pair[0])" : "", pair.count == 2 ? "\(pair[1])" : "", "\(bytes)"]
            }
        }
        return CSVFile(name: name, header: [period, String(localized: "App 或程序"), String(localized: "上傳（位元組）"), String(localized: "下載（位元組）"), String(localized: "合計（位元組）")], rows: rows)
    }
}
