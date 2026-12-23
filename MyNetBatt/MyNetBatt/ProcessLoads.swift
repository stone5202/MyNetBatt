import Foundation

// MARK: - 各 App 的 CPU 與記憶體用量（CPU、記憶體小視窗）

nonisolated struct AppLoad: Identifiable, Equatable, Sendable {
    let name: String
    var bundlePath: String? = nil
    /// CPU 為占整台 Mac 的百分比，記憶體為位元組。
    var value: Double
    var id: String { bundlePath ?? name }
}

nonisolated enum ProcessLoads {
    struct Entry: Equatable { let pid: Int; let cpu: Double; let path: String }

    /// 解析 `ps -Ao pid=,pcpu=,comm=`；comm 是完整路徑，可能含空白。
    static func parsePS(_ output: String) -> [Entry] {
        output.split(separator: "\n").compactMap { line in
            let cols = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard cols.count == 3, let pid = Int(cols[0]), let cpu = Double(cols[1]) else { return nil }
            return Entry(pid: pid, cpu: cpu, path: cols[2].trimmingCharacters(in: .whitespaces))
        }
    }

    /// 解析 `top -l 1 -stats pid,mem`（和「活動監視器」的「記憶體」欄相同）；數字後面可能有單位與增減記號，例如 394M、1200M+。
    static func parseTop(_ output: String) -> [Int: Double] {
        var result: [Int: Double] = [:]
        var inTable = false
        for line in output.split(separator: "\n") {
            let cols = line.split(separator: " ")
            guard inTable else { inTable = cols.first == "PID"; continue }
            guard cols.count >= 2, let pid = Int(cols[0].filter(\.isNumber)) else { continue }
            let text = cols[1].filter { $0.isNumber || $0.isLetter || $0 == "." }
            let unit: Double = switch text.last { case "K": 1024; case "M": 1_048_576; case "G": 1_073_741_824; default: 1 }
            guard let number = Double(text.filter { !$0.isLetter }) else { continue }
            result[pid] = number * unit
        }
        return result
    }

    /// 同一個 App 的多個程序加總，由大到小取前幾名；不屬於任何 App 的用執行檔名稱。
    static func top(_ values: [(pid: Int, path: String, value: Double)], limit: Int, owner: (Int, String) -> (name: String, bundlePath: String)?) -> [AppLoad] {
        var grouped: [String: AppLoad] = [:]
        for item in values where item.value > 0 {
            let process = (item.path as NSString).lastPathComponent
            let app = owner(item.pid, process)
            let load = AppLoad(name: app?.name ?? process, bundlePath: app?.bundlePath, value: item.value)
            grouped[load.id, default: AppLoad(name: load.name, bundlePath: load.bundlePath, value: 0)].value += item.value
        }
        return Array(grouped.values.sorted { ($0.value, $1.name) > ($1.value, $0.name) }.prefix(limit))
    }
}
