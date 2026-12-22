import AppIntents
import Foundation

// MARK: - 「捷徑」App 的動作

/// 捷徑動作讀不到資料時的說明。
nonisolated enum ShortcutActionError: Error, CustomLocalizedStringResourceConvertible {
    case noBattery

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noBattery: "讀不到電池資料，請稍後再試。"
        }
    }
}

struct BatteryStatusEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "電池狀態")

    @Property(title: "電量（%）") var level: Int
    @Property(title: "接著電源") var isPluggedIn: Bool
    @Property(title: "狀態") var status: String
    @Property(title: "健康度（%）") var health: Int?
    @Property(title: "循環次數") var cycles: Int?
    @Property(title: "電池溫度（°C）") var temperature: Double
    @Property(title: "充進電池（W）") var batteryWatts: Double
    @Property(title: "充電器輸入（W）") var inputWatts: Double

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(level)% · \(status)") }

    init() {}
}

struct GetBatteryStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "取得電池狀態"
    static let description = IntentDescription("取得電量、健康度、循環次數、溫度與充電功率。")

    @Dependency var monitor: SystemMonitor

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<BatteryStatusEntity> {
        // App 剛被捷徑叫起來時，第一次取樣還沒完成，最多等 5 秒。
        for _ in 0..<50 where monitor.batPct == 0 { try await Task.sleep(for: .milliseconds(100)) }
        guard monitor.batPct > 0 else { throw ShortcutActionError.noBattery }
        let entity = BatteryStatusEntity()
        entity.level = monitor.batPct
        entity.isPluggedIn = monitor.isPluggedIn
        entity.status = monitor.batteryPowerSource
        entity.health = monitor.batteryHealthLog.last?.health
        entity.cycles = monitor.batteryHealthLog.last?.cycles
        entity.temperature = (monitor.batTempDouble * 10).rounded() / 10
        entity.batteryWatts = (monitor.batterySignedWatts * 10).rounded() / 10
        entity.inputWatts = (monitor.powerInWatts * 10).rounded() / 10
        return .result(value: entity)
    }
}

struct DataUsageEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "今日數據用量")

    @Property(title: "上傳（MB）") var upload: Double
    @Property(title: "下載（MB）") var download: Double
    @Property(title: "合計（MB）") var total: Double

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "↑ \(upload, specifier: "%.1f") MB · ↓ \(download, specifier: "%.1f") MB") }

    init() {}
}

struct GetTodayDataUsageIntent: AppIntent {
    static let title: LocalizedStringResource = "取得今日數據用量"
    static let description = IntentDescription("取得今天這台 Mac 上傳與下載的總量。")

    @Dependency var monitor: SystemMonitor

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<DataUsageEntity> {
        let traffic = monitor.hourlyTraffic
        // 剛過午夜、還沒結算換日時，紀錄仍是昨天的。
        let isToday = traffic.day == SystemMonitor.dayKeyFormatter.string(from: Date())
        func megabytes(_ bytes: [UInt64]) -> Double { isToday ? (Double(bytes.reduce(0, +)) / 100_000).rounded() / 10 : 0 }
        let entity = DataUsageEntity()
        entity.upload = megabytes(traffic.upload)
        entity.download = megabytes(traffic.download)
        entity.total = megabytes(traffic.upload + traffic.download)
        return .result(value: entity)
    }
}

nonisolated extension MainTab: AppEnum {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "分頁")
    static let caseDisplayRepresentations: [MainTab: DisplayRepresentation] = [
        .overview: "總覽", .battery: "電池", .network: "網路", .system: "系統效能", .storage: "儲存空間",
        .devices: "周邊裝置", .ports: "連接埠", .settings: "設定", .about: "關於"
    ]
}

struct OpenDashboardIntent: AppIntent {
    static let title: LocalizedStringResource = "打開監控中心"
    static let description = IntentDescription("打開監控中心並切換到指定的分頁。")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "分頁", default: .overview)
    var tab: MainTab

    @Dependency var monitor: SystemMonitor

    static var parameterSummary: some ParameterSummary { Summary("打開監控中心的\(\.$tab)分頁") }

    @MainActor
    func perform() async throws -> some IntentResult {
        monitor.mainWindowTab = tab.rawValue
        HotKeyManager.shared.onAction?(.openMainWindow)
        return .result()
    }
}

enum FloatWindowChange: String, AppEnum {
    case show, hide, toggle

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "動作")
    static let caseDisplayRepresentations: [FloatWindowChange: DisplayRepresentation] = [
        .show: "顯示", .hide: "隱藏", .toggle: "切換"
    ]
}

struct SetFloatWindowIntent: AppIntent {
    static let title: LocalizedStringResource = "顯示或隱藏懸浮視窗"
    static let description = IntentDescription("顯示、隱藏或切換懸浮視窗。")

    @Parameter(title: "動作", default: .toggle)
    var change: FloatWindowChange

    @Dependency var monitor: SystemMonitor

    static var parameterSummary: some ParameterSummary { Summary("\(\.$change)懸浮視窗") }

    @MainActor
    func perform() async throws -> some IntentResult {
        switch change {
        case .show: monitor.showFloatWindow = true
        case .hide: monitor.showFloatWindow = false
        case .toggle: monitor.showFloatWindow.toggle()
        }
        return .result()
    }
}
