import Foundation

// MARK: - 線材規格與使用紀錄（不碰系統介面，方便測試）

/// 線材內 e‑marker 晶片回報的規格。
nonisolated struct CableInfo: Codable, Equatable {
    let vendor: String
    let isActive: Bool
    let speed: String
    /// e‑marker 的速度欄位（0＝USB 2.0 … 4＝USB4 Gen 4）。
    let speedIndex: Int
    let maxVolts: Int
    let amps: Int
    /// 線材額定可承載的功率：支援 EPR 的 5 A 線為 240 W，其餘為 20 V × 額定電流。
    let watts: Int
    /// 用晶片內容組成的識別碼。晶片沒有每條線各自的序號，所以同型號的線會得到相同的值。
    var fingerprint = ""

    var kindText: String { isActive ? String(localized: "主動式") : String(localized: "被動式") }
    var ratingText: String { String(localized: "\(maxVolts) V／\(amps) A (\(watts) W)") }

    /// 從識別碼還原的晶片內容：廠商代碼、認證編號（XID）、產品代碼與線材規格欄位。舊紀錄沒有識別碼時為 nil。
    var chip: (vendor: Int, certification: UInt32, product: Int, vdo: UInt32)? {
        let parts = fingerprint.split(separator: "-").compactMap { UInt32($0, radix: 16) }
        guard parts.count == 4 else { return nil }
        return (Int(parts[0]), parts[1], Int(parts[2] >> 16), parts[3])
    }

    /// 估計長度（公尺）：線材 VDO 的第 16–13 位元是訊號延遲，1＝10 ns 以內（約 1 公尺）、2＝10–20 ns（約 2 公尺），依此類推到 7。
    /// 沒有填寫，或超出這個範圍時為 nil。
    var estimatedMeters: Int? {
        guard let chip else { return nil }
        let latency = Int(chip.vdo >> 13 & 0xF)
        return (1...7).contains(latency) ? latency : nil
    }

    /// 由 Discover Identity 回應的 4 個 VDO 組成：廠商代碼、認證編號、產品與版本、線材規格。
    /// 第一個 VDO 只取廠商代碼，其餘位元會隨 PD 版本改變。
    static func fingerprint(vdos: [UInt32]) -> String {
        guard vdos.count >= 4 else { return "" }
        return String(format: "%04X-%08X-%08X-%08X", vdos[0] & 0xFFFF, vdos[1], vdos[2], vdos[3])
    }
}

/// 接過這台 Mac 的一條線材：使用者取的名字、規格與使用時間。
nonisolated struct CableRecord: Codable, Equatable, Identifiable {
    /// CableInfo.fingerprint。
    let id: String
    var name = ""
    var info: CableInfo
    let firstSeen: Date
    var lastSeen: Date
    var connections = 1
    /// 最後一次接在哪個連接埠（連接埠的顯示名稱）。
    var lastPort: String
}

nonisolated enum CableLog {
    static let limit = 60
    static let nameLimit = 40
    /// 一直接著的線材，隔這麼久才更新一次「最後使用」，不必每次取樣都寫入。
    static let refreshInterval: TimeInterval = 600

    /// 一個連接埠目前的狀態；cable 在剛插上的幾秒內可能還讀不到。
    struct Port {
        let id: String
        let name: String
        let isConnected: Bool
        let cable: CableInfo?
    }

    /// 更新紀錄。
    /// - Parameters:
    ///   - attached: 上次每個連接埠接著哪條線（連接埠 id → 線材 id）；nil 代表 App 剛啟動，原本就接著的線不算新的一次。
    /// - Returns: 新的紀錄，以及這次每個連接埠接著哪條線。
    static func updating(_ log: [CableRecord], attached: [String: String]?, ports: [Port], now: Date) -> (log: [CableRecord], attached: [String: String]) {
        var log = log
        var next = attached ?? [:]
        for port in ports {
            guard port.isConnected else { next[port.id] = nil; continue }
            // 還接著但這次沒讀到晶片時保留上次的結果，讀回來才不會多算一次。
            guard let cable = port.cable, !cable.fingerprint.isEmpty else { continue }
            let isNewConnection = attached != nil && next[port.id] != cable.fingerprint
            next[port.id] = cable.fingerprint
            if let index = log.firstIndex(where: { $0.id == cable.fingerprint }) {
                if isNewConnection { log[index].connections += 1 }
                if isNewConnection || now.timeIntervalSince(log[index].lastSeen) >= refreshInterval || log[index].lastPort != port.name {
                    log[index].lastSeen = now
                    log[index].lastPort = port.name
                    log[index].info = cable
                }
            } else {
                log.append(CableRecord(id: cable.fingerprint, info: cable, firstSeen: now, lastSeen: now, lastPort: port.name))
            }
        }
        // 太多時先刪最久沒用、又沒取名字的；取過名字的一律保留。
        let inUse = Set(next.values)
        while log.count > limit,
              let oldest = log.filter({ $0.name.isEmpty && !inUse.contains($0.id) }).min(by: { $0.lastSeen < $1.lastSeen }) {
            log.removeAll { $0.id == oldest.id }
        }
        return (log, next)
    }

    /// 去掉前後空白並限制長度；空字串代表沒有名字。
    static func cleanName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(nameLimit))
    }
}
