import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

/// 屬性的預設值在 init 註冊 defaults 之前就會求值，因此直接讀取並自帶預設值。
nonisolated func storedSetting<T>(_ key: String, _ fallback: T) -> T {
    UserDefaults.standard.object(forKey: key) as? T ?? fallback
}

/// 使用 Observation：每個畫面只在它實際讀取的屬性改變時才重算，
/// 不會因為任何一個取樣結果更新就讓所有畫面（包括狀態列）一起重繪。
@MainActor
@Observable
final class SystemMonitor {
    @ObservationIgnored let layoutChanged = PassthroughSubject<Void, Never>()
    @ObservationIgnored var cancellables = Set<AnyCancellable>()

    var showNetChart: Bool { didSet { UserDefaults.standard.set(showNetChart, forKey: "showNetChart"); layoutChanged.send() } }
    var showNetSpeed: Bool { didSet { UserDefaults.standard.set(showNetSpeed, forKey: "showNetSpeed"); layoutChanged.send() } }
    var showBatIcon: Bool { didSet { UserDefaults.standard.set(showBatIcon, forKey: "showBatIcon"); layoutChanged.send() } }
    var showBatText: Bool { didSet { UserDefaults.standard.set(showBatText, forKey: "showBatText"); layoutChanged.send() } }
    
    var selectedColorIndex: Int {
        didSet { UserDefaults.standard.set(selectedColorIndex, forKey: "selectedColorIndex"); updateBatteryColor() }
    }

    var lowBatteryThreshold: Int = 20 {
        didSet { UserDefaults.standard.set(lowBatteryThreshold, forKey: "lowBatteryThreshold") }
    }

    // MARK: 選單列樣式
    /// NetSpeedLabel.styleNames 的索引
    /// 舊版的 6、7（網速＋CPU／記憶體）已改成合併項目，網速本身是樣式 0（見 BarLayout.stored）。
    var netSpeedStyle: Int = [0, 1, 2, 3, 4, 5].contains(storedSetting("netSpeedStyle", 0)) ? storedSetting("netSpeedStyle", 0) : 0 { didSet { UserDefaults.standard.set(netSpeedStyle, forKey: "netSpeedStyle"); layoutChanged.send() } }
    var showNetArrow: Bool = storedSetting("showNetArrow", true) { didSet { UserDefaults.standard.set(showNetArrow, forKey: "showNetArrow"); layoutChanged.send() } }
    var netBarCompact: Bool = storedSetting("netBarCompact", false) { didSet { UserDefaults.standard.set(netBarCompact, forKey: "netBarCompact"); layoutChanged.send() } }
    /// 選單列流量圖：0 = 重疊面積、1 = 上下鏡像、2 = 長條；加寬時顯示較長的時間。
    var netChartStyle: Int = storedSetting("netChartStyle", 0) { didSet { UserDefaults.standard.set(netChartStyle, forKey: "netChartStyle") } }
    var netChartWide: Bool = storedSetting("netChartWide", false) { didSet { UserDefaults.standard.set(netChartWide, forKey: "netChartWide"); layoutChanged.send() } }
    var netChartWidth: CGFloat { netChartWide ? 56 : 30 }
    var netChartPoints: Int { netChartWide ? 14 : 6 }
    static let metricColumnWidth: CGFloat = 30
    /// 直條樣式設定：支援全域與個別小工具／分組切換標準或直條。
    var barGaugeConfig = BarGaugeConfig(
        fallback: storedSetting("barGauge", false),
        overrides: BarGaugeConfig.overrides(from: storedSetting("barGaugeOverrides", [:]))
    ) {
        didSet {
            UserDefaults.standard.set(barGaugeConfig.fallback, forKey: "barGauge")
            UserDefaults.standard.set(barGaugeConfig.storedOverrides, forKey: "barGaugeOverrides")
            layoutChanged.send()
        }
    }
    /// 全域直條樣式（設定它會一次套用到所有支援直條的小工具並清除個別覆寫）。
    var barGauge: Bool {
        get { barGaugeConfig.fallback }
        set {
            var next = barGaugeConfig
            next.setAll(newValue)
            barGaugeConfig = next
        }
    }
    func isBarGauge(_ module: BarModule) -> Bool { barGaugeConfig.isGauge(module) }
    func setBarGauge(_ gauge: Bool, for module: BarModule) {
        var next = barGaugeConfig
        next.set(gauge, for: module)
        barGaugeConfig = next
    }
    func setBarGauge(_ gauge: Bool, for modules: [BarModule]) {
        var next = barGaugeConfig
        next.set(gauge, for: modules)
        barGaugeConfig = next
    }
    func barGaugeBinding(_ module: BarModule) -> Binding<Bool> {
        Binding(get: { self.isBarGauge(module) }, set: { self.setBarGauge($0, for: module) })
    }
    /// 目前顯示在選單列上的小工具（若全隱藏則以所有支援小工具為準）是否統一為標準或直條；混用時為 nil。
    var allBarGaugeState: Bool? {
        let visible = barLayout.groups.flatMap(\.modules).filter(\.supportsGauge)
        return barGaugeConfig.uniformState(for: visible.isEmpty ? BarModule.gaugeModules : visible)
    }
    /// 在網路小工具最前面顯示 Wi‑Fi 訊號，可以取代系統的 Wi‑Fi 圖示。
    var showWiFiSignal: Bool = storedSetting("showWiFiSignal", false) {
        didSet { UserDefaults.standard.set(showWiFiSignal, forKey: "showWiFiSignal"); layoutChanged.send(); if showWiFiSignal { fetchWiFiInfo() } }
    }
    /// 以系統電池圖示的尺寸自繪（約 27×12.5 pt）；關閉時使用較小的 SF Symbol。
    var batIconLarge: Bool = storedSetting("batIconLarge", true) { didSet { UserDefaults.standard.set(batIconLarge, forKey: "batIconLarge"); layoutChanged.send() } }

    // MARK: 選單列小工具（哪些顯示、怎麼分組，見 BarLayout.swift、BarModules.swift）
    var barLayout = BarLayout.stored() { didSet { saveBarLayout(); layoutChanged.send() } }
    /// 各小工具的顯示時機，沒列到的一律顯示（見 BarRules.swift、BarVisibility.swift）。
    var barRules = SystemMonitor.barRules(from: storedSetting("barRules", [:])) {
        didSet { UserDefaults.standard.set(Self.stored(barRules), forKey: "barRules"); layoutChanged.send() }
    }
    /// 因為狀況成立而出現的小工具。
    var barActive: Set<BarModule> = [] { didSet { layoutChanged.send() } }
    /// 小視窗開著時，那個項目裡的小工具先不收起來。
    var barPinned: Set<BarModule> = [] { didSet { if barPinned != oldValue { layoutChanged.send() } } }
    /// 按了選單列上的箭頭，收合的小工具展開中；每次啟動都從收合開始。
    var barExpanded = false { didSet { layoutChanged.send() } }
    @ObservationIgnored var barGates: [BarModule: BarGate] = [:]
    /// 依外接螢幕或電源切換：barLayout、barRules 與樣式設定是目前這一組，barOther 開頭的是另一組。
    var barProfileTrigger = BarProfileTrigger(rawValue: storedSetting("barProfileTrigger", 0)) ?? .none { didSet { UserDefaults.standard.set(barProfileTrigger.rawValue, forKey: "barProfileTrigger") } }
    var barOtherLayout = BarLayout(stored: storedSetting("barOtherGroups", []), slots: storedSetting("barOtherSlots", [])) { didSet { saveBarOtherLayout() } }
    var barOtherRules: [String: String] = storedSetting("barOtherRules", [:]) { didSet { UserDefaults.standard.set(barOtherRules, forKey: "barOtherRules") } }
    /// 樣式設定，key 見 BarVisibility.swift 的 barStyleBools、barStyleInts；開關存成 0 與 1。
    var barOtherStyle: [String: Int] = storedSetting("barOtherStyle", [:]) { didSet { UserDefaults.standard.set(barOtherStyle, forKey: "barOtherStyle") } }
    /// 目前這一組屬於哪個狀況：true 是接外接螢幕／接著電源。
    var barProfileSide: Bool = storedSetting("barProfileSide", false) { didSet { UserDefaults.standard.set(barProfileSide, forKey: "barProfileSide") } }
    /// 現在實際符合哪個狀況；設定頁在調整另一組時，會和 barProfileSide 不同。
    var barProfileGate = BarGate(isOn: storedSetting("barProfileSide", false))
    /// 設定頁指定要調整哪一組，選單列跟著換；nil 為依實際狀況。
    var barEditSide: Bool? { didSet { applyBarProfile() } }
    /// 打開排列畫面時，先讓順序跟上使用者在選單列上按住 ⌘ 拖過的位置。
    @ObservationIgnored let barOrderCheck = PassthroughSubject<Void, Never>()
    /// 小視窗最近看的是哪一個小工具；合併的項目據此決定顯示哪一頁。
    var popoverModule: BarModule = .network
    /// 選單列連接埠圖示的樣式（PortsBarView.symbols 的索引）。
    var portsIconStyle: Int = storedSetting("portsIconStyle", 1) { didSet { UserDefaults.standard.set(portsIconStyle, forKey: "portsIconStyle") } }
    /// 接上電源時在連接埠圖示旁顯示輸入功率。
    var showPortsWatts: Bool = storedSetting("showPortsWatts", false) { didSet { UserDefaults.standard.set(showPortsWatts, forKey: "showPortsWatts"); layoutChanged.send() } }
    /// 連接埠頁：隱藏沒有連線的連接埠、顯示技術細節（傳輸方式、插拔次數等）。
    var portsHideIdle: Bool = storedSetting("portsHideIdle", false) { didSet { UserDefaults.standard.set(portsHideIdle, forKey: "portsHideIdle") } }
    var portsShowTechDetails: Bool = storedSetting("portsShowTechDetails", false) { didSet { UserDefaults.standard.set(portsShowTechDetails, forKey: "portsShowTechDetails") } }

    // MARK: 小視窗內容
    var popNetShowTotals: Bool = storedSetting("popNetShowTotals", true) { didSet { UserDefaults.standard.set(popNetShowTotals, forKey: "popNetShowTotals") } }
    var popNetShowActive: Bool = storedSetting("popNetShowActive", true) { didSet { UserDefaults.standard.set(popNetShowActive, forKey: "popNetShowActive") } }
    var popNetShowAppUsage: Bool = storedSetting("popNetShowAppUsage", true) { didSet { UserDefaults.standard.set(popNetShowAppUsage, forKey: "popNetShowAppUsage") } }
    var popNetShowDisk: Bool = storedSetting("popNetShowDisk", true) { didSet { UserDefaults.standard.set(popNetShowDisk, forKey: "popNetShowDisk") } }
    var popNetShowCaptive: Bool = storedSetting("popNetShowCaptive", true) { didSet { UserDefaults.standard.set(popNetShowCaptive, forKey: "popNetShowCaptive") } }
    var popBatShowChart: Bool = storedSetting("popBatShowChart", true) { didSet { UserDefaults.standard.set(popBatShowChart, forKey: "popBatShowChart") } }
    var popBatShowDevices: Bool = storedSetting("popBatShowDevices", true) { didSet { UserDefaults.standard.set(popBatShowDevices, forKey: "popBatShowDevices") } }

    /// 暫停時仍顯示即時網速，但不再把用量累計進每日／每月紀錄。
    /// 數據用量的顯示方式：0 = 只列出 App，其餘程序合併成一列；1 = App 與程序都列出。
    var usageGrouping: Int = storedSetting("usageGrouping", 0) { didSet { UserDefaults.standard.set(usageGrouping, forKey: "usageGrouping") } }
    var usageTrackingPaused: Bool = storedSetting("usageTrackingPaused", false) { didSet { UserDefaults.standard.set(usageTrackingPaused, forKey: "usageTrackingPaused") } }

    /// 監控中心目前選取的分頁；選單列項目與齒輪按鈕可指定要打開的分頁。
    var mainWindowTab: String = "overview"

    // MARK: 外觀
    @ObservationIgnored let appearanceChanged = PassthroughSubject<Void, Never>()
    /// 0 = 自動、1 = 淺色、2 = 深色
    var appearanceMode: Int = storedSetting("appearanceMode", 0) { didSet { UserDefaults.standard.set(appearanceMode, forKey: "appearanceMode"); appearanceChanged.send() } }
    /// 小視窗、懸浮視窗與監控中心改用系統的玻璃材質（Liquid Glass），會透出後方的內容。
    var glassStyle: Bool = storedSetting("glassStyle", false) { didSet { UserDefaults.standard.set(glassStyle, forKey: "glassStyle"); appearanceChanged.send() } }
    /// 玻璃質感的霧化程度：0 最通透、1 最霧（接近不透明）。只改變壓在模糊材質上的底色濃度，後方內容始終是模糊的。
    var glassFrost: Double = storedSetting("glassFrost", 0.6) { didSet { UserDefaults.standard.set(glassFrost, forKey: "glassFrost") } }
    var accentColorIndex: Int = storedSetting("accentColorIndex", 0) { didSet { UserDefaults.standard.set(accentColorIndex, forKey: "accentColorIndex") } }
    /// 介面語言：0 = 跟隨系統、1 = 繁體中文、2 = English。App 下次啟動時生效。
    var appLanguage: Int = storedSetting("appLanguage", 0) { didSet { applyLanguagePreference() } }
    /// 這次啟動實際使用的語言設定；和 appLanguage 不同時提示重新啟動。
    @ObservationIgnored let launchLanguage: Int = storedSetting("appLanguage", 0)

    // MARK: 懸浮視窗
    /// 視窗層級的設定（顯示、不透明度、陰影）改變時通知 AppDelegate；內容樣式由 SwiftUI 直接觀察。
    @ObservationIgnored let floatWindowChanged = PassthroughSubject<Void, Never>()
    var showFloatWindow: Bool = storedSetting("showFloatWindow", false) { didSet { UserDefaults.standard.set(showFloatWindow, forKey: "showFloatWindow"); floatWindowChanged.send() } }
    /// 樣式，見 FloatStyle。
    var floatStyle: Int = storedSetting("floatStyle", 0) { didSet { UserDefaults.standard.set(floatStyle, forKey: "floatStyle") } }
    /// 0 = 小、1 = 中、2 = 大
    var floatSize: Int = storedSetting("floatSize", 1) { didSet { UserDefaults.standard.set(floatSize, forKey: "floatSize") } }
    var floatOpacity: Double = storedSetting("floatOpacity", 1.0) { didSet { UserDefaults.standard.set(floatOpacity, forKey: "floatOpacity"); floatWindowChanged.send() } }
    var floatBlur: Bool = storedSetting("floatBlur", true) { didSet { UserDefaults.standard.set(floatBlur, forKey: "floatBlur") } }
    var floatShadow: Bool = storedSetting("floatShadow", true) { didSet { UserDefaults.standard.set(floatShadow, forKey: "floatShadow"); floatWindowChanged.send() } }
    var floatBorder: Bool = storedSetting("floatBorder", true) { didSet { UserDefaults.standard.set(floatBorder, forKey: "floatBorder") } }
    var floatShowNet: Bool = storedSetting("floatShowNet", true) { didSet { UserDefaults.standard.set(floatShowNet, forKey: "floatShowNet") } }
    var floatShowBattery: Bool = storedSetting("floatShowBattery", true) { didSet { UserDefaults.standard.set(floatShowBattery, forKey: "floatShowBattery") } }
    /// 5.0.1 以前三項共用 floatShowSystem 一個開關，沒有各自的設定時沿用它。
    var floatShowCpu: Bool = storedSetting("floatShowCpu", storedSetting("floatShowSystem", false)) { didSet { UserDefaults.standard.set(floatShowCpu, forKey: "floatShowCpu") } }
    var floatShowGpu: Bool = storedSetting("floatShowGpu", storedSetting("floatShowSystem", false)) { didSet { UserDefaults.standard.set(floatShowGpu, forKey: "floatShowGpu") } }
    var floatShowMemory: Bool = storedSetting("floatShowMemory", storedSetting("floatShowSystem", false)) { didSet { UserDefaults.standard.set(floatShowMemory, forKey: "floatShowMemory") } }

    // MARK: 電池通知
    var notifyLowBattery: Bool = storedSetting("notifyLowBattery", false) {
        didSet { UserDefaults.standard.set(notifyLowBattery, forKey: "notifyLowBattery"); if notifyLowBattery { ensureNotificationPermission() } }
    }
    var notifyFullyCharged: Bool = storedSetting("notifyFullyCharged", false) {
        didSet { UserDefaults.standard.set(notifyFullyCharged, forKey: "notifyFullyCharged"); if notifyFullyCharged { ensureNotificationPermission() } }
    }
    var notifyHighTemperature: Bool = storedSetting("notifyHighTemperature", false) {
        didSet { UserDefaults.standard.set(notifyHighTemperature, forKey: "notifyHighTemperature"); if notifyHighTemperature { ensureNotificationPermission() } }
    }
    var notifyHealthDrop: Bool = storedSetting("notifyHealthDrop", false) {
        didSet { UserDefaults.standard.set(notifyHealthDrop, forKey: "notifyHealthDrop"); if notifyHealthDrop { ensureNotificationPermission() } }
    }
    var notifyPowerSurge: Bool = storedSetting("notifyPowerSurge", false) {
        didSet { UserDefaults.standard.set(notifyPowerSurge, forKey: "notifyPowerSurge"); if notifyPowerSurge { ensureNotificationPermission() } }
    }
    /// 耗電暴增通知的放電功率門檻（瓦）。各機型滿載功率差很多（14 吋 M1 Pro 的 CPU 全核心負載約 20 W），所以讓使用者自己調。
    var powerSurgeThreshold: Int = storedSetting("powerSurgeThreshold", 15) { didSet { UserDefaults.standard.set(powerSurgeThreshold, forKey: "powerSurgeThreshold") } }
    var notifySleepDrain: Bool = storedSetting("notifySleepDrain", false) {
        didSet { UserDefaults.standard.set(notifySleepDrain, forKey: "notifySleepDrain"); if notifySleepDrain { ensureNotificationPermission() } }
    }
    var notificationSound: Bool = storedSetting("notificationSound", true) { didSet { UserDefaults.standard.set(notificationSound, forKey: "notificationSound") } }
    /// 提示音：空字串為系統預設，其餘為 /System/Library/Sounds 的音效名稱（BatteryNotifier.soundChoices）。
    var notificationSoundName: String = storedSetting("notificationSoundName", "") { didSet { UserDefaults.standard.set(notificationSoundName, forKey: "notificationSoundName") } }
    /// 低電量的提醒時機（百分比）；放電經過每一個門檻時各提醒一次。預設沿用舊版的單一門檻。
    var lowBatteryAlertLevels: Set<Int> = Set(storedSetting("lowBatteryAlertLevels", [storedSetting("lowBatteryThreshold", 20)])) {
        didSet { UserDefaults.standard.set(lowBatteryAlertLevels.sorted(by: >), forKey: "lowBatteryAlertLevels") }
    }
    static let lowBatteryAlertChoices = [50, 40, 30, 20, 15, 10, 5]
    @ObservationIgnored var lowBatteryNotifiedLevels = Set<Int>()
    /// 周邊裝置（鍵盤、滑鼠、耳機）電量降到 10% 時通知。
    var notifyPeripheralLow: Bool = storedSetting("notifyPeripheralLow", false) {
        didSet { UserDefaults.standard.set(notifyPeripheralLow, forKey: "notifyPeripheralLow"); if notifyPeripheralLow { ensureNotificationPermission() } }
    }
    @ObservationIgnored var peripheralLowNotified = Set<String>()
    /// 連接埠接上或拔除時通知（例如換了一條線、接上充電器）。
    var notifyPortChanges: Bool = storedSetting("notifyPortChanges", false) {
        didSet {
            UserDefaults.standard.set(notifyPortChanges, forKey: "notifyPortChanges")
            if notifyPortChanges {
                ensureNotificationPermission()
            } else {
                // 關閉後，還在等待中的連接通知全部取消。
                portNotifyTasks.values.forEach { $0.cancel() }
                portNotifyTasks = [:]
                portNotifyPlan.reset()
            }
        }
    }
    /// 連接埠偵測到液體時通知。預設開啟：會損壞硬體，等使用者想到要打開就太晚了。
    var notifyLiquid: Bool = storedSetting("notifyLiquid", true) {
        didSet { UserDefaults.standard.set(notifyLiquid, forKey: "notifyLiquid"); if notifyLiquid { ensureNotificationPermission() } }
    }
    @ObservationIgnored var liquidNotified = Set<String>()
    /// 上一次電池取樣時各連接埠的液體感測結果，用來發現變化。
    @ObservationIgnored var lastLiquidSensors: [String: Bool]? = nil
    @ObservationIgnored var portNotifyPlan = PortNotifyPlan()
    @ObservationIgnored var portNotifyTasks: [String: Task<Void, Never>] = [:]
    /// 上一次看到有連線的連接埠；第一次讀取只記錄，不通知。
    @ObservationIgnored var portNotifyBaseline: Set<String>?
    /// 使用者在系統設定拒絕通知時為 true，設定頁據此顯示提示。
    var notificationPermissionDenied = false
    @ObservationIgnored var fullChargeNotified = false
    @ObservationIgnored var hasBatteryNotificationBaseline = false
    @ObservationIgnored var highTemperatureNotified = false
    /// 放電功率開始超過門檻的時間；降回門檻以下時清除。
    @ObservationIgnored var powerSurgeStart: Date?
    @ObservationIgnored var powerSurgeNotified = false

    // MARK: 低耗電模式自動化
    /// 使用電池且電量降到門檻時自動開啟低耗電模式，接上電源後再關閉（只關閉由這個功能開啟的）。
    var autoLowPowerMode: Bool = storedSetting("autoLowPowerMode", false) { didSet { UserDefaults.standard.set(autoLowPowerMode, forKey: "autoLowPowerMode") } }
    var autoLowPowerThreshold: Int = storedSetting("autoLowPowerThreshold", 20) { didSet { UserDefaults.standard.set(autoLowPowerThreshold, forKey: "autoLowPowerThreshold") } }
    /// 低耗電模式目前是由自動化開啟的；App 重新啟動後仍要記得，接上電源時才會關閉。
    @ObservationIgnored var autoLowPowerEngaged: Bool = storedSetting("autoLowPowerEngaged", false) { didSet { UserDefaults.standard.set(autoLowPowerEngaged, forKey: "autoLowPowerEngaged") } }
    /// 這次降到門檻以下已經處理過；使用者之後手動關閉時不再重新開啟。
    @ObservationIgnored var autoLowPowerHandled = false

    var isAutoStartEnabled: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            guard !isRevertingAutoStart else { return }
            do {
                if isAutoStartEnabled {
                    if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
                } else {
                    if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
                }
            } catch {
                print("Auto Start Error: \(error)")
                // 註冊／取消失敗時讓開關回到系統實際狀態；以旗標避免還原時再次觸發註冊。
                isRevertingAutoStart = true
                isAutoStartEnabled = SMAppService.mainApp.status == .enabled
                isRevertingAutoStart = false
            }
        }
    }
    @ObservationIgnored private var isRevertingAutoStart = false

    var upSpeedStr: String = "0 B/s"
    var downSpeedStr: String = "0 B/s"
    var totalUpStr: String = "0 MB"
    var totalDownStr: String = "0 MB"
    /// 累計量除以累計時間（自開機或上次重置起）的平均速度。
    var avgUpStr: String = "0 B/s"
    var avgDownStr: String = "0 B/s"
    var hourlyTraffic = HourlyTraffic(day: "")
    /// 過去每天經過網卡的 [上傳, 下載] 總量，key 為 "yyyy-MM-dd"；換日時由 hourlyTraffic 結算。
    @ObservationIgnored var dailyTraffic: [String: [UInt64]] = [:]
    /// 選單列樣式用：上傳加下載的即時速度，以及今天累計的上傳／下載量。
    var totalSpeedStr: String = "0 B/s"
    var todayUpStr: String = "0 B"
    var todayDownStr: String = "0 B"
    @ObservationIgnored var lastHourlyTrafficSave: Date?
    var trafficHistory: [TrafficData] = []
    
    var batPct: Int = 0
    var isCharging: Bool = false
    var isPluggedIn: Bool = false
    var tempDisplayInFahrenheit: Bool = UserDefaults.standard.bool(forKey: "tempDisplayInFahrenheit") {
        didSet { UserDefaults.standard.set(tempDisplayInFahrenheit, forKey: "tempDisplayInFahrenheit") }
    }
    var batteryColor: Color = .green
    var batteryPowerSource: String = String(localized: "讀取中...")
    var batHealth: String = "--"
    var batCycle: String = "--"
    var batTempDouble: Double = 0.0
    var batWatts: String = "--"
    var batSourceType: String = "--"
    var batTimeRemain: String = "--"
    /// 充電中預估充滿的時刻；沒在充電或還估不出來時為 nil。
    var chargeFullTime: Date? = nil

    // 接上電源時的供電細節：充電器額定瓦數、實際輸入功率、系統耗電，以及充電器名稱／電壓電流／轉換損耗。
    var adapterRating: String = "--"
    var powerInText: String = "--"
    /// 充電器實際輸入功率（瓦）；沒接電源時為 0。
    var powerInWatts: Double = 0
    var systemLoadText: String = "--"
    var adapterDetailText: String = ""
    /// 充電器宣告的各組檔位，以及各連接埠接了什麼裝置、什麼線材。
    var chargerProfiles: [ChargerProfile] = []
    /// 正在供電給 Mac 的 PD 控制器（完整檔位與協商結果）；沒有 USB‑PD 協商時為 nil。
    var activeSupply: PortPower? = nil
    /// 上一次電池取樣時各 PD 控制器的協商值；不拔線重新協商（多孔充電器重新分配、PPS 調整）時用來發現變化。
    @ObservationIgnored var lastContractFingerprint: [Int]? = nil
    /// 充電路徑電阻估算的樣本，以及要顯示的結果（沒接電源時為 nil）。
    @ObservationIgnored var resistanceSampler = ResistanceSampler()
    var chargePathResistance: ResistanceSampler.Status? = nil
    var portInfos: [PortInfo] = []
    /// 監控中心連接埠頁目前的次頁；小視窗可以直接指定要打開哪一個。
    var portsSection: PortsSection = .ports
    /// 接過這台 Mac、有 e‑marker 晶片的線材。
    var cableLog: [CableRecord] = [] {
        didSet { if let encoded = try? JSONEncoder().encode(cableLog) { UserDefaults.standard.set(encoded, forKey: "cableLogV1") } }
    }
    /// 每個連接埠目前接著哪條線；nil 代表啟動後還沒讀過。
    @ObservationIgnored var attachedCables: [String: String]?
    /// 接上電源時：正在充電、已充滿、暫停充電或電池仍在放電。
    var chargeState: ChargeState? = nil

    /// 充電中顯示本次充電的進度，結束後保留上一次充電的起訖電量與耗時。
    var chargeSessionText: String = storedSetting("lastChargeSummary", "")
    @ObservationIgnored var chargeSessionStart: Date?
    @ObservationIgnored var chargeSessionStartLevel = 0
    /// 電池端的即時功率（瓦）：放電為負、充電為正。
    @ObservationIgnored var batterySignedWatts = 0.0

    /// 每次使用電池睡眠的期間與電量變化，由舊到新，最多 60 筆。
    var sleepLog: [SleepRecord] = []
    @ObservationIgnored var sleepStart: (time: Date, level: Int, plugged: Bool)?
    /// 喚醒的時間；之後第一筆夠新的電池取樣用來結算睡眠期間的耗電。
    @ObservationIgnored var pendingWakeTime: Date?

    /// 每天一筆的健康度與循環次數，用來看電池長期衰退的趨勢；最多保留兩年。
    var batteryHealthLog: [BatteryHealthEntry] = []

    /// 「重置總數據量」時記下的網卡累計值；顯示的累計量為目前值減去這個基準。
    /// 網卡計數在重開機後歸零，因此基準只在同一次開機期間有效。
    @ObservationIgnored var trafficBaselineIn: UInt64 = 0
    @ObservationIgnored var trafficBaselineOut: UInt64 = 0
    /// 累計量的起算時間（開機時間或重置當下），用來算平均速度。
    @ObservationIgnored var trafficBaselineTime: TimeInterval = SystemReaders.bootTime

    /// 每分鐘新增一筆、最多 2880 筆；寫入由 saveBatteryHistory() 節流，不在每次變動時整包編碼。
    var batteryHistory: [BatteryData] = []
    /// 接著電源時每分鐘一筆的功率，保留 24 小時；和電量紀錄一起寫入。
    var powerHistory: [PowerSample] = []

    var cpuModelStr: String = String(localized: "讀取中...")
    var macModelStr: String = String(localized: "讀取中...")
    var gpuModelStr: String = String(localized: "讀取中...")
    var ramUsageStr: String = String(localized: "讀取中...")
    var ramUsagePct: Double = 0.0
    var memoryPressurePct: Double = 0.0
    /// 1 = 正常、2 = 警告、4 = 嚴重
    var memoryPressureLevel: Int = 1
    /// 已使用記憶體的組成；三項相加等於 ramUsagePct 的已使用量。
    var memoryParts = MemoryParts()
    var swapUsageStr: String = String(localized: "讀取中...")
    var swapUsagePct: Double = 0.0
    var diskUsedStr: String = "-- GB"
    var diskFreeStr: String = "-- GB"
    var diskTotalStr: String = "-- GB"
    var diskUsagePct: Double = 0.0
    var storageVolumes: [StorageVolumeInfo] = []
    var currentCpuUsage: Double = 0.0
    var cpuHistory: [SimpleData] = []
    var currentGpuUsage: Double = 0.0
    var gpuHistory: [SimpleData] = []
    var ramHistory: [SimpleData] = []
    /// 各風扇的轉速；沒有風扇的 Mac 為空陣列。只在系統效能頁或 CPU 小視窗開著時更新。
    var fans: [FanReading] = []
    /// 系統散熱分級（ProcessInfo.thermalState），無風扇機型也能讀取。
    var thermalLevel: ThermalLevel = ThermalLevel(ProcessInfo.processInfo.thermalState)
    /// 手動觸發的網路測速（不自動背景執行）。
    let speedTest = NetworkSpeedTest()
    /// 用量最高的 App；只在 CPU 或記憶體小視窗開著時更新。
    var topCpuApps: [AppLoad] = []
    var topMemoryApps: [AppLoad] = []
    @ObservationIgnored var processListModules = Set<BarModule>()
    @ObservationIgnored var processListTask: Task<Void, Never>?
    var appNetworkUsages: [AppNetworkUsage] = []
    var appNetworkStatus: String = String(localized: "建立程序流量基準中…")
    var appUsageHistory: [String: [String: UInt64]] = [:]
    /// 以 "yyyy-MM" 為 key 的每月用量，保留 12 個月；每日明細（appUsageHistory）只保留 31 天。
    var appUsageMonthly: [String: [String: UInt64]] = [:]
    /// 與上面兩份紀錄相同的 key，值為 [上傳, 下載]。加入這份紀錄之前的用量沒有區分方向，
    /// 合計與兩者相加的差額在畫面上顯示為「未分類」。
    var appUsageSplit: [String: [String: [UInt64]]] = [:]
    var appUsageMonthlySplit: [String: [String: [UInt64]]] = [:]
    /// 用量紀錄裡哪些名稱是 App，以及它的 .app 路徑；用來分辨 App 與程序，並讓沒在執行的 App 也有圖示。
    var appUsageBundlePaths: [String: String] = [:]
    static let otherProcessesName = String(localized: "其他程序")
    /// 未連上 Wi‑Fi 時為 nil。
    var wifiInfo: WiFiInfo?
    var wifiPoweredOn = true
    /// 目前對外連線用的是哪一種網路；nil 為還不知道。
    var networkLink: NetworkLink?
    /// Wi‑Fi 自動登入檢查到需要登入，或連上了但沒有網路。
    var captiveProblem = false
    /// Wi‑Fi 自動登入回報的細分連線狀態，用來區分「需要登入」與「無法連外網」。
    var captiveConnectivity: CaptiveConnectivityState = .normal
    var networkConnectionStatus: NetworkConnectionStatus = .connected
    @ObservationIgnored var lastWiFiSignalCheck = Date.distantPast
    @ObservationIgnored var wifiLocationAuthorizer: WiFiLocationAuthorizer?
    var networkInterfaceName: String = "--"
    var networkLocalIP: String = "--"
    var networkGateway: String = "--"
    var networkDNS: String = "--"
    var networkPublicIP: String = "--"
    var networkDetailStatus: String = String(localized: "讀取中…")
    var thunderboltDevices: [ThunderboltDeviceInfo] = []
    /// 已連線、會回報電量的藍牙周邊（妙控系列、AirPods、第三方滑鼠等）。
    var peripherals: [PeripheralDevice] = []
    @ObservationIgnored var peripheralProfilerCache: [PeripheralDevice] = []
    @ObservationIgnored var lastPeripheralProfilerTime: Date?
    var thunderboltStatus: String = String(localized: "讀取中…")

    @ObservationIgnored var lastInBytes: UInt64 = 0
    @ObservationIgnored var lastOutBytes: UInt64 = 0
    @ObservationIgnored var lastAppNetworkBytes: [String: (incoming: UInt64, outgoing: UInt64)] = [:]
    @ObservationIgnored var lastAppNetworkSampleTime: Date?
    @ObservationIgnored let appUsageHistoryDefaultsKey = "appUsageHistoryV2"
    @ObservationIgnored let appUsageMonthlyDefaultsKey = "appUsageMonthlyV1"
    @ObservationIgnored let appUsageSplitDefaultsKey = "appUsageSplitV1"
    @ObservationIgnored let appUsageMonthlySplitDefaultsKey = "appUsageMonthlySplitV1"

    /// 每日用量紀錄的 key 固定使用西曆與 POSIX locale，避免使用者切換曆法（如民國曆）後
    /// 舊 key 解析錯誤，導致過期清理誤刪或永遠保留紀錄。
    static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
    @ObservationIgnored private var wakeRefreshTask: Task<Void, Never>?
    /// 正在執行中的背景取樣；同一種取樣尚未完成時不再疊加新的一輪。
    @ObservationIgnored var inFlightFetches = Set<String>()
    @ObservationIgnored var lastAppUsageSave: Date?
    /// 目前正在顯示各 App 用量的畫面（網路小視窗、監控中心網路頁）；有任何一個時加快 nettop 取樣。
    @ObservationIgnored var perAppUsageViewers = Set<String>()
    @ObservationIgnored var lastPublicIPCheck: Date?
    @ObservationIgnored var lastPublicIPNetworkKey = ""
    @ObservationIgnored var deviceChangeObserver: DeviceChangeObserver?
    /// 接上或拔除顯示器（例如單純的 HDMI）不會觸發 USB／Thunderbolt 事件，改由螢幕設定改變來更新連接埠。
    @ObservationIgnored var screenChangeObserver: NSObjectProtocol?
    @ObservationIgnored var thermalStateObserver: NSObjectProtocol?
    @ObservationIgnored var powerSourceObserver: PowerSourceObserver?
    /// 目前正在顯示電池詳細數值的畫面（電池小視窗、監控中心電池頁）；有任何一個時加快電池取樣。
    @ObservationIgnored var batteryViewers = Set<String>()
    @ObservationIgnored var lastBatterySampleTime: Date?
    @ObservationIgnored var lastWidgetSnapshotKey = ""
    @ObservationIgnored var lastWidgetSnapshotTime: Date?
    @ObservationIgnored var deviceRefreshTask: Task<Void, Never>?
    @ObservationIgnored var networkPathMonitor: NWPathMonitor?
    @ObservationIgnored var networkRefreshTask: Task<Void, Never>?
    @ObservationIgnored var lastBatteryHistorySave: Date?
    /// 小工具：各種類上次寫入的內容摘要與上次要求重新載入的時間，以及 App 圖示的快取。
    @ObservationIgnored var widgetExtrasKeys: [String: String] = [:]
    @ObservationIgnored var widgetExtrasReloads: [String: Date] = [:]
    @ObservationIgnored var widgetIconCache: [String: Data] = [:]

    init() {
        UserDefaults.standard.register(defaults: [
            "showNetChart": true,
            "showNetSpeed": true, "showBatIcon": true, "showBatText": true,
            "selectedColorIndex": 4, "lowBatteryThreshold": 20
        ])
        showNetChart = UserDefaults.standard.bool(forKey: "showNetChart"); showNetSpeed = UserDefaults.standard.bool(forKey: "showNetSpeed")
        showBatIcon = UserDefaults.standard.bool(forKey: "showBatIcon"); showBatText = UserDefaults.standard.bool(forKey: "showBatText")
        selectedColorIndex = UserDefaults.standard.integer(forKey: "selectedColorIndex")
        lowBatteryThreshold = UserDefaults.standard.integer(forKey: "lowBatteryThreshold")
        // 升級後的第一次啟動：把換算好的排列與網速樣式（6、7 已改成合併項目）存下來。
        saveBarLayout()
        UserDefaults.standard.set(netSpeedStyle, forKey: "netSpeedStyle")
        // 低電量通知的提醒時機第一次沿用舊的門檻後就存下來，之後調整「圖示變紅的電量」不會再影響通知。
        if UserDefaults.standard.object(forKey: "lowBatteryAlertLevels") == nil {
            UserDefaults.standard.set(lowBatteryAlertLevels.sorted(by: >), forKey: "lowBatteryAlertLevels")
        }

        if let data = UserDefaults.standard.data(forKey: "batteryHistory"),
           let decoded = try? JSONDecoder().decode([BatteryData].self, from: data) {
            // Older builds stored transient read failures as 0%. Remove those
            // impossible samples when loading so they no longer distort charts.
            batteryHistory = decoded.filter { (1...100).contains($0.level) }
        }
        if let data = UserDefaults.standard.data(forKey: "powerHistoryV1"),
           let decoded = try? JSONDecoder().decode([PowerSample].self, from: data) {
            powerHistory = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "cableLogV1"),
           let decoded = try? JSONDecoder().decode([CableRecord].self, from: data) {
            cableLog = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "sleepLogV1"),
           let decoded = try? JSONDecoder().decode([SleepRecord].self, from: data) {
            sleepLog = decoded
        }
        if let data = UserDefaults.standard.data(forKey: appUsageHistoryDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: [String: UInt64]].self, from: data) {
            appUsageHistory = decoded
        }
        if let data = UserDefaults.standard.data(forKey: appUsageMonthlyDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: [String: UInt64]].self, from: data) {
            appUsageMonthly = decoded
        } else {
            // 第一次升級到有每月統計的版本：以既有的每日紀錄建立每月統計。
            for (dayKey, usage) in appUsageHistory {
                let monthKey = String(dayKey.prefix(7))
                for (name, bytes) in usage { appUsageMonthly[monthKey, default: [:]][name, default: 0] += bytes }
            }
        }

        if let data = UserDefaults.standard.data(forKey: appUsageSplitDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: [String: [UInt64]]].self, from: data) {
            appUsageSplit = decoded
        }
        if let data = UserDefaults.standard.data(forKey: appUsageMonthlySplitDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: [String: [UInt64]]].self, from: data) {
            appUsageMonthlySplit = decoded
        }

        appUsageBundlePaths = (UserDefaults.standard.dictionary(forKey: "appUsageBundlePathsV1") as? [String: String] ?? [:])
            .filter { AppOwnerResolver.isUserFacing($0.value) }

        if let data = UserDefaults.standard.data(forKey: "batteryHealthLogV1"),
           let decoded = try? JSONDecoder().decode([BatteryHealthEntry].self, from: data) {
            batteryHealthLog = decoded
        }
        // kern.boottime 會隨系統校時微幅變動，容許 5 分鐘的誤差。
        if abs(UserDefaults.standard.double(forKey: "trafficBaselineBoot") - SystemReaders.bootTime) < 300 {
            trafficBaselineIn = UInt64(max(0, UserDefaults.standard.double(forKey: "trafficBaselineIn")))
            trafficBaselineOut = UInt64(max(0, UserDefaults.standard.double(forKey: "trafficBaselineOut")))
            let resetTime = UserDefaults.standard.double(forKey: "trafficBaselineTime")
            if resetTime > SystemReaders.bootTime { trafficBaselineTime = resetTime }
        }
        if let data = UserDefaults.standard.data(forKey: "hourlyTrafficV1"),
           let decoded = try? JSONDecoder().decode(HourlyTraffic.self, from: data),
           decoded.upload.count == 24, decoded.download.count == 24 {
            hourlyTraffic = decoded
        }
        if let stored = UserDefaults.standard.dictionary(forKey: "dailyTrafficV1") as? [String: [NSNumber]] {
            dailyTraffic = stored.mapValues { $0.map(\.uint64Value) }.filter { $0.value.count == 2 }
        }

        updateBatteryColor()
        startNetworkSpeedMonitor()
        startPerAppNetworkMonitor()
        startNetworkDetailsMonitor()
        startDetailedBatteryMonitor()
        startBatteryHealthMonitor()
        startSystemInfoMonitor()
        startStorageMonitor()
        startThunderboltMonitor()
        startPeripheralMonitor()
        startWidgetExtrasPublisher()
        // 小工具在另一個程序，啟動時把目前的語言設定同步過去。
        let sharedDefaults = UserDefaults(suiteName: WidgetSnapshot.appGroup)
        if let code = Self.languageCodes[appLanguage] { sharedDefaults?.set(code, forKey: "appLanguage") } else { sharedDefaults?.removeObject(forKey: "appLanguage") }
        deviceChangeObserver = DeviceChangeObserver { [weak self] in self?.scheduleDeviceRefresh() }
        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleDeviceRefresh() }
        }
        thermalStateObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.assignIfChanged(\.thermalLevel, ThermalLevel(ProcessInfo.processInfo.thermalState))
            }
        }
    }

    var batteryTimeTitle: String {
        if isPluggedIn {
            return (batPct >= 100 || !isCharging) ? String(localized: "狀態") : String(localized: "預估充滿時間")
        }
        return String(localized: "預估剩餘時間")
    }

    /// 畫面上剩餘時間的說明：充電中估得出時刻時寫「約 14:35 充滿」，其餘和 batteryTimeTitle 相同。
    var batteryTimeCaption: String {
        guard let chargeFullTime else { return batteryTimeTitle }
        return String(localized: "約 \(Self.clockFormatter.string(from: chargeFullTime)) 充滿")
    }

    static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var batteryPowerTitle: String {
        isPluggedIn ? String(localized: "充電功率") : String(localized: "輸出功率")
    }

    var isLowBatteryWarning: Bool {
        batPct > 0 && batPct <= lowBatteryThreshold && !isPluggedIn
    }

    static let accentPalette: [(name: String, color: Color)] = [
        (String(localized: "藍色"), .blue), (String(localized: "紫色"), .purple), (String(localized: "粉紅色"), .pink), (String(localized: "紅色"), .red),
        (String(localized: "橘色"), .orange), (String(localized: "黃色"), .yellow), (String(localized: "綠色"), .green), (String(localized: "青色"), .cyan)
    ]

    var accentColor: Color {
        Self.accentPalette.indices.contains(accentColorIndex) ? Self.accentPalette[accentColorIndex].color : .blue
    }

    /// 疊在強調色上的文字顏色；黃色與青色偏亮，改用黑色才看得清楚。
    var accentContrastColor: Color {
        [5, 7].contains(accentColorIndex) ? .black : .white
    }

    /// 各種網速樣式（NetSpeedLabel.styleNames）的寬度；4、5 是兩欄並排。
    /// 狀態列項目的長度與畫面共用同一個值；compact：和其他小工具合併，兩行樣式的字級較大。
    func netSpeedTextWidth(style: Int, compact: Bool = false) -> CGFloat {
        if isBarGauge(.network) && style == 0 { return GaugeSpeedLines.width(narrow: netBarCompact) }
        let twoLine = style == 0 || style == 5
        var width: CGFloat = twoLine ? (netBarCompact ? 32 : 40) : (netBarCompact ? 42 : 56)
        if showsNetArrow { width += twoLine ? 8 : 10 }
        if compact && twoLine { width += 4 }
        return style >= 4 ? width * 2 + 6 : width
    }

    /// 直條樣式的網速是單色，要靠箭頭分辨上傳與下載。
    var showsNetArrow: Bool { showNetArrow || isBarGauge(.network) }

    /// 選單列顯示的網速文字；窄版省略空白與「/s」。
    func barSpeedText(upload: Bool) -> String {
        barText(upload ? upSpeedStr : downSpeedStr, arrow: upload ? "↑" : "↓")
    }

    func barText(_ speed: String, arrow: String) -> String {
        var text = speed
        if netBarCompact {
            text = text.replacingOccurrences(of: "/s", with: "").replacingOccurrences(of: " ", with: "")
        }
        return showsNetArrow ? "\(arrow) \(text)" : text
    }

    var displayedBatteryColor: Color {
        isLowBatteryWarning ? .red : batteryColor
    }

    var batTempDisplay: String {
        guard batTempDouble > 0 else { return tempDisplayInFahrenheit ? "--°F" : "--°C" }
        if tempDisplayInFahrenheit {
            let fahrenheit = batTempDouble * 9.0 / 5.0 + 32.0
            return String(format: "%.1f°F", fahrenheit)
        }
        return String(format: "%.1f°C", batTempDouble)
    }

    /// 溫度刻度條兩端的標示（25～45°C），跟著溫度單位換算。
    var tempScaleLabels: (low: String, high: String) {
        tempDisplayInFahrenheit ? ("77", "113°F") : ("25", "45°C")
    }

    /// 網卡、路由及部分 IOKit 資料會在睡眠期間失效；喚醒後清掉舊基準並分段重抓。
    func handleSystemWake() {
        if sleepStart != nil { pendingWakeTime = Date() }
        lastInBytes = 0
        lastOutBytes = 0
        lastAppNetworkBytes.removeAll()
        lastAppNetworkSampleTime = nil
        upSpeedStr = "0 B/s"
        downSpeedStr = "0 B/s"

        wakeRefreshTask?.cancel()
        wakeRefreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for delay in [0, 2, 8] {
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay))
                }
                guard !Task.isCancelled else { return }
                self.fetchNetworkTraffic()
                self.fetchNetworkDetails()
                self.fetchDynamicBatteryInfo()
                self.fetchSystemInfo()
            }
            self.fetchBatteryHealthInfo()
            self.fetchThunderboltDevices()
            self.fetchPortInfo()
        }
    }


    /// 只在值真的改變時才寫入。Observation 對每次賦值都會通知讀取該屬性的畫面，
    /// 取樣結果常常和上一輪相同（例如電量維持 100%），直接賦值會讓狀態列無謂重繪。
    func assignIfChanged<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<SystemMonitor, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
