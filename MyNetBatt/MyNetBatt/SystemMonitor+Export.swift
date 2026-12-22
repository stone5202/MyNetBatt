import AppKit
import UniformTypeIdentifiers

// MARK: - 匯出紀錄與診斷報告
extension SystemMonitor {
    /// 有內容的紀錄各一個 CSV 檔。
    var csvFiles: [CSVFile] {
        [
            DataExport.battery(batteryHistory), DataExport.power(powerHistory),
            DataExport.health(batteryHealthLog), DataExport.sleep(sleepLog),
            DataExport.usage(name: String(localized: "App 每日用量"), period: String(localized: "日期"), totals: appUsageHistory, split: appUsageSplit),
            DataExport.usage(name: String(localized: "App 每月用量"), period: String(localized: "月份"), totals: appUsageMonthly, split: appUsageMonthlySplit)
        ].filter { !$0.rows.isEmpty }
    }

    /// 選一個位置，把各種紀錄存成一個資料夾裡的 CSV 檔。成功時在 Finder 顯示；失敗時回傳原因。
    func exportCSV() async -> String? {
        let files = csvFiles
        guard !files.isEmpty else { return String(localized: "目前沒有可以匯出的紀錄。") }
        let day = Self.dayKeyFormatter.string(from: Date())
        guard let folder = await Self.askExportLocation(name: String(localized: "MyNetBatt 紀錄 \(day)"), type: nil) else { return nil }
        return Self.finishExport(folder) {
            // 資料夾已經存在時只覆蓋同名的檔案，不刪除裡面其他的東西。
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for file in files {
                try Data(file.text.utf8).write(to: folder.appendingPathComponent(file.name + ".csv"), options: .atomic)
            }
        }
    }

    func exportDiagnosticReport() async -> String? {
        let day = Self.dayKeyFormatter.string(from: Date())
        guard let url = await Self.askExportLocation(name: String(localized: "MyNetBatt 診斷報告 \(day)"), type: .plainText) else { return nil }
        let report = diagnosticReport()
        return Self.finishExport(url) { try Data(report.utf8).write(to: url, options: .atomic) }
    }

    private static func askExportLocation(name: String, type: UTType?) async -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        if let type { panel.allowedContentTypes = [type] }
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        return await panel.begin() == .OK ? panel.url : nil
    }

    private static func finishExport(_ url: URL, _ write: () throws -> Void) -> String? {
        do {
            try write()
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return nil
        } catch {
            return String(localized: "匯出失敗：\(error.localizedDescription)")
        }
    }

    /// 回報問題用的純文字報告。只列硬體規格、目前讀數與設定；
    /// 不放 Wi‑Fi 名稱、IP、MAC 位址、序號、線材識別碼、周邊與磁碟名稱、App 名稱。
    func diagnosticReport() -> String {
        let helper = PrivilegedHelperManager.shared
        var lines: [String] = []
        func section(_ title: String) { lines += ["", "## \(title)"] }
        func row(_ title: String, _ value: String) { lines.append("\(title): \(value)") }

        let build = AppInfo.build, now = Date().formatted(.iso8601)
        lines.append(String(localized: "MyNetBatt 診斷報告"))
        row(String(localized: "版本"), "\(AppInfo.version) (\(build))")
        row(String(localized: "時間"), now)
        row("macOS", ProcessInfo.processInfo.operatingSystemVersionString)
        row(String(localized: "Mac 型號"), macModelStr)
        row(String(localized: "處理器 (CPU)"), cpuModelStr)
        row(String(localized: "實體記憶體"), ramUsageStr)
        row(String(localized: "語言"), Bundle.main.preferredLocalizations.first ?? "--")

        section(String(localized: "電池"))
        row(String(localized: "電量（%）"), "\(batPct)")
        row(String(localized: "供電來源"), "\(batSourceType) · \(batteryPowerSource)")
        row(batteryTimeCaption, batTimeRemain)
        row(String(localized: "健康度"), batHealth)
        row(String(localized: "循環次數"), batCycle)
        row(String(localized: "電池溫度"), batTempDisplay)
        row(batteryPowerTitle, batWatts)
        row("Helper", helper.registrationState.rawValue + (helper.lastError.map { " · \($0)" } ?? ""))

        if isPluggedIn {
            section(String(localized: "充電器"))
            row(String(localized: "充電器"), "\(adapterRating) \(adapterDetailText)")
            row(String(localized: "輸入功率"), powerInText)
            row(String(localized: "系統耗電"), systemLoadText)
            if let contract = activeSupply?.contract { row(String(localized: "目前協商"), contract.text) }
            if let supply = activeSupply { row(String(localized: "充電器檔位"), supply.pdos.map { "\($0.voltageText) \($0.limitText)" }.joined(separator: ", ")) }
            if let verdict = chargingVerdict { lines.append(verdict.text) }
        }

        section(String(localized: "連接埠"))
        for port in portInfos {
            lines.append("- \(port.name): " + (port.isConnected ? String(localized: "已連接") : String(localized: "未連接")))
            func detail(_ title: String, _ value: String) { lines.append("  \(title): \(value)") }
            if !port.partner.isEmpty { detail(String(localized: "裝置"), port.partner) }
            if !port.transports.isEmpty { detail(String(localized: "作用中"), port.transports.joined(separator: ", ")) }
            if let link = port.link { detail(String(localized: "連線速度"), link.laneText) }
            if let verdict = port.verdict { detail(String(localized: "判斷"), verdict.title) }
            if let cable = port.cable { detail(String(localized: "線材"), "\(cable.kindText) · \(cable.speed) · \(cable.ratingText)") }
            for display in port.displays {
                detail(String(localized: "顯示器"), "\(display.name) · \(display.rate) × \(display.lanes)" + (display.diagnosis.map { " · \($0.title)" } ?? ""))
            }
            if let wet = port.liquidDetected { detail(String(localized: "液體偵測"), wet ? String(localized: "偵測到液體") : String(localized: "沒有液體")) }
            if let tech = port.tech {
                let counts = [tech.plugEvents, tech.connections, tech.overcurrent].map { $0.map(String.init) ?? "--" }.joined(separator: " / ")
                detail(String(localized: "插拔／連線／過電流次數"), counts)
            }
            if let health = port.power?.health {
                detail("PD", "hard reset \(health.hardResets), short \(health.shortDetects), comm \(health.commErrors), role swap \(health.roleSwapFailures)")
            }
        }

        section(String(localized: "外接設備"))
        lines += thunderboltDevices.map { "- \($0.name) · \($0.vendor) · \($0.connection)" }
        row(String(localized: "周邊裝置"), "\(peripherals.count)")
        if !fans.isEmpty { row(String(localized: "風扇轉速"), fanSpeedText) }

        section(String(localized: "網路"))
        row(String(localized: "狀態"), networkDetailStatus)
        row(String(localized: "介面"), networkInterfaceName)
        if let wifi = wifiInfo { row("Wi‑Fi", "\(wifi.channel) · \(wifi.rssiText) · \(wifi.transmitRateText) · \(wifi.security)") }

        section(String(localized: "紀錄筆數"))
        row(String(localized: "電量"), "\(batteryHistory.count)")
        row(String(localized: "充電功率"), "\(powerHistory.count)")
        row(String(localized: "電池健康"), "\(batteryHealthLog.count)")
        row(String(localized: "睡眠耗電"), "\(sleepLog.count)")
        row(String(localized: "App 每日用量"), "\(appUsageHistory.count)")

        // 錯誤訊息可能帶有使用者資料夾的路徑。
        return lines.joined(separator: "\n").replacingOccurrences(of: NSHomeDirectory(), with: "~") + "\n"
    }
}
