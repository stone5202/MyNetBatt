import AppKit
import Foundation
import UserNotifications

// MARK: - 電池通知
final class BatteryNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = BatteryNotifier()

    /// 尚未詢問過時會跳出系統的通知權限提示。
    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// 可選的提示音（系統音效名稱）；空字串為系統預設的通知音。
    static let soundChoices = ["", "Glass", "Ping", "Pop", "Purr", "Hero", "Funk", "Submarine", "Tink", "Blow", "Bottle", "Frog", "Morse", "Sosumi", "Basso"]

    func post(id: String, title: String, body: String, sound: Bool, userInfo: [String: Any] = [:]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = userInfo
        // 通知只能播放 App 內附或 ~/Library/Sounds 的音效；選了系統音效時改由 App 自己播放。
        let soundName = UserDefaults.standard.string(forKey: "notificationSoundName") ?? ""
        if sound {
            if soundName.isEmpty {
                content.sound = .default
            } else {
                DispatchQueue.main.async { NSSound(named: NSSound.Name(soundName))?.play() }
            }
        }
        // 相同 id 的通知會互相取代，通知中心不會堆疊多則同類提醒。
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    // 監控中心視窗在最前面時也要顯示橫幅。
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    // Wi‑Fi 自動登入的通知：點了打開登入頁。
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let open = response.notification.request.content.userInfo["openCaptivePortal"] as? Bool ?? false
        if open { await MainActor.run { CaptivePortalWindow.show(learn: false) } }
    }
}

extension SystemMonitor {
    /// 打開通知開關時確認權限；被拒絕時把開關關回去並讓設定頁顯示提示。
    func ensureNotificationPermission() {
        Task {
            let granted = await BatteryNotifier.shared.requestAuthorization()
            notificationPermissionDenied = !granted
            if !granted {
                notifyLowBattery = false
                notifyFullyCharged = false
                notifyHighTemperature = false
                notifyHealthDrop = false
                notifyPowerSurge = false
                notifySleepDrain = false
                notifyPeripheralLow = false
                notifyPortChanges = false
                // 液體警告不跟著關：之後在系統設定開放權限時，要能直接發揮作用。
            }
        }
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 每次電池取樣後呼叫；只在狀態轉變時通知一次。
    func evaluateBatteryNotifications() {
        defer { hasBatteryNotificationBaseline = true }

        // 低電量可設定多個提醒時機：每次放電經過一個門檻就提醒一次；接上電源或電量回升後重新計算。
        // 通知關閉時不算已提醒（AlertPolicy），之後打開通知仍會提醒。
        let low = AlertPolicy.lowBattery(
            level: batPct, plugged: isPluggedIn, alertLevels: lowBatteryAlertLevels,
            notified: lowBatteryNotifiedLevels, enabled: notifyLowBattery
        )
        lowBatteryNotifiedLevels = low.notified
        if low.notify {
            let critical = batPct <= 10
            BatteryNotifier.shared.post(
                id: "lowBattery", title: critical ? String(localized: "電量嚴重不足") : String(localized: "電量不足"),
                body: String(localized: "電量剩餘 \(batPct)%，請接上電源。"), sound: notificationSound
            )
        }

        // 充滿後電量可能在 99～100% 之間來回，降到 95% 以下或拔掉電源才重新計算。
        if !isPluggedIn || batPct < 95 { fullChargeNotified = false }
        if isPluggedIn, batPct >= 100, !fullChargeNotified {
            fullChargeNotified = true
            // 啟動時就已經充滿的情況不通知。
            if notifyFullyCharged, hasBatteryNotificationBaseline {
                BatteryNotifier.shared.post(
                    id: "fullyCharged", title: String(localized: "電量已充滿"),
                    body: String(localized: "電池已充電至 \(100)%。"), sound: notificationSound
                )
            }
        }

        let heat = AlertPolicy.highTemperature(
            celsius: batTempDouble, threshold: Self.highTemperatureCelsius,
            notified: highTemperatureNotified, enabled: notifyHighTemperature
        )
        highTemperatureNotified = heat.notified
        if heat.notify {
            BatteryNotifier.shared.post(
                id: "highTemperature", title: String(localized: "電池溫度偏高"),
                body: String(localized: "電池溫度已達 \(batTempDisplay)，建議降低負載或移到通風處。"), sound: notificationSound
            )
        }

        let dischargeWatts = isPluggedIn ? 0 : -batterySignedWatts
        let surge = AlertPolicy.powerSurge(
            watts: dischargeWatts, threshold: Double(powerSurgeThreshold), start: powerSurgeStart,
            notified: powerSurgeNotified, now: Date(), enabled: notifyPowerSurge
        )
        powerSurgeStart = surge.start
        powerSurgeNotified = surge.notified
        if surge.notify {
            let current = String(format: "%.1f", dischargeWatts)
            let body = String(localized: "電池放電功率已持續超過 \(powerSurgeThreshold) W（目前 \(current) W）。")
            let sound = notificationSound
            // 找出當下最吃 CPU 的 App 要執行 ps，放到背景做。
            Task.detached { [self] in
                let culprit = self.topCPUConsumer().map { String(localized: "CPU 用量最高的是「\($0.name)」（約 \($0.percent)%）。") }
                await BatteryNotifier.shared.post(
                    id: "powerSurge", title: String(localized: "耗電量偏高"),
                    body: body + (culprit ?? String(localized: "電量會消耗得比較快。")), sound: sound
                )
            }
        }
    }

    /// 連接埠偵測到液體時通知；每個連接埠一次，乾了之後才重新計算。
    func evaluateLiquidNotifications(_ ports: [PortInfo]) {
        let wet = Set(ports.filter { $0.liquidDetected == true }.map(\.id))
        let result = AlertPolicy.liquid(wet: wet, notified: liquidNotified, enabled: notifyLiquid)
        liquidNotified = result.notified
        guard !result.notify.isEmpty else { return }
        let names = ports.filter { result.notify.contains($0.id) }.map { ($0.id, $0.name) }
        let sound = notificationSound
        Task {
            // 這個通知預設開啟，第一次真的需要時才詢問權限。
            guard await BatteryNotifier.shared.requestAuthorization() else { return }
            for (id, name) in names {
                BatteryNotifier.shared.post(id: "liquid-\(id)", title: String(localized: "\(name) 偵測到液體"),
                                            body: PortInfo.liquidAdvice, sound: sound)
            }
        }
    }

    /// 目前 CPU 用量最高的 App（Helper 等附屬程序算在所屬的 App 上）；用量都很低時回傳 nil。
    /// 百分比以單一核心為 100%，多核心滿載時會超過 100。
    nonisolated func topCPUConsumer() -> (name: String, percent: Int)? {
        let output = runCommand("/bin/ps", ["-Aceo", "pid=,pcpu=,comm=", "-r"])
        var totals: [String: Double] = [:]
        for line in output.split(separator: "\n").prefix(30) {
            let fields = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard fields.count == 3, let pid = Int(fields[0]), let cpu = Double(fields[1]), cpu > 0 else { continue }
            let process = String(fields[2]).trimmingCharacters(in: .whitespaces)
            let name = AppOwnerResolver.shared.owner(pid: pid, processName: process)?.name ?? process
            totals[name, default: 0] += cpu
        }
        guard let top = totals.max(by: { $0.value < $1.value }), top.value >= 30 else { return nil }
        return (top.key, Int(top.value.rounded()))
    }

    static let highTemperatureCelsius = 40.0

    var highTemperatureLabel: String {
        tempDisplayInFahrenheit
            ? String(format: "%.0f°F", Self.highTemperatureCelsius * 9.0 / 5.0 + 32.0)
            : String(format: "%.0f°C", Self.highTemperatureCelsius)
    }

    /// macOS 顯示的健康度偶爾會回升 1% 再下降，所以只在低於曾經見過的最低值時通知。
    /// 循環次數一起存下來：變少代表換了電池或換了 Mac，要從目前的健康度重新算起。
    func notifyHealthDropIfNeeded(_ health: Int, cycles: Int) {
        let defaults = UserDefaults.standard
        let lowest = AlertPolicy.healthBaseline(
            stored: defaults.object(forKey: "lowestSeenBatteryHealth") as? Int,
            storedCycles: defaults.object(forKey: "lastSeenBatteryCycles") as? Int,
            health: health, cycles: cycles, log: batteryHealthLog.map { ($0.health, $0.cycles) }
        )
        defaults.set(min(lowest, health), forKey: "lowestSeenBatteryHealth")
        defaults.set(cycles, forKey: "lastSeenBatteryCycles")
        if health < lowest, notifyHealthDrop {
            BatteryNotifier.shared.post(
                id: "healthDrop", title: String(localized: "電池健康度下降"),
                body: String(localized: "電池最大容量由 \(lowest)% 降為 \(health)%。"), sound: notificationSound
            )
        }
    }

    // MARK: 低耗電模式自動化
    /// 每次電池取樣後呼叫。每次降到門檻以下只開啟一次；接上電源時只關閉由這裡開啟的低耗電模式。
    func evaluateAutoLowPowerMode() {
        let helper = PrivilegedHelperManager.shared
        if isPluggedIn || batPct > autoLowPowerThreshold { autoLowPowerHandled = false }

        if isPluggedIn {
            guard autoLowPowerEngaged, !helper.isBusy else { return }
            autoLowPowerEngaged = false
            if autoLowPowerMode, helper.isLowPowerModeEnabled { helper.setLowPowerMode(false) }
            return
        }

        guard autoLowPowerMode, batPct > 0, batPct <= autoLowPowerThreshold, !autoLowPowerHandled,
              helper.registrationState == .enabled, !helper.isBusy else { return }
        autoLowPowerHandled = true
        guard !helper.isLowPowerModeEnabled else { return }
        autoLowPowerEngaged = true
        helper.setLowPowerMode(true)
    }

    // MARK: 睡眠耗電
    func handleSystemWillSleep() {
        guard batPct > 0 else { return }
        sleepStart = (Date(), batPct, isPluggedIn)
        pendingWakeTime = nil
    }

    /// 喚醒後電量計要過幾秒才會更新，所以等喚醒 10 秒後的取樣再結算。
    func finishSleepRecordIfNeeded() {
        guard let wake = pendingWakeTime, let start = sleepStart, Date().timeIntervalSince(wake) >= 10 else { return }
        pendingWakeTime = nil
        sleepStart = nil

        guard let record = SleepLog.record(start: start.time, fromLevel: start.level, pluggedBefore: start.plugged,
                                           end: wake, toLevel: batPct, pluggedAfter: isPluggedIn) else { return }
        sleepLog = SleepLog.appending(record, to: sleepLog)
        saveSleepLog()

        if notifySleepDrain, record.isHigh {
            BatteryNotifier.shared.post(
                id: "sleepDrain", title: String(localized: "睡眠期間耗電偏高"),
                body: String(localized: "睡眠 \(Self.durationText(minutes: record.minutes))，電量由 \(record.fromLevel)% 降到 \(record.toLevel)%，可能有 App 或周邊裝置讓 Mac 無法進入深度睡眠。"),
                sound: notificationSound
            )
        }
    }

    func saveSleepLog() {
        if let encoded = try? JSONEncoder().encode(sleepLog) { UserDefaults.standard.set(encoded, forKey: "sleepLogV1") }
    }

    static func durationText(minutes: Int) -> String {
        minutes >= 60 ? String(localized: "\(minutes / 60) 小時 \(minutes % 60) 分") : String(localized: "\(minutes) 分")
    }
}
