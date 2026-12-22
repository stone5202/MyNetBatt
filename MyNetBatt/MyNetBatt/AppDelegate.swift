import AppIntents
import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin
import UserNotifications
import WidgetKit

// MARK: - 系統控制核心
class AppDelegate: NSObject, NSApplicationDelegate {
    var netItem: NSStatusItem!
    var batItem: NSStatusItem!
    /// 只在設定打開時才建立，關閉時移除，隱藏的項目不會在背景跟著取樣結果重繪。
    private var metricItems: [MetricBarView.Metric: NSStatusItem] = [:]
    var netPopover: NSPopover!
    var batPopover: NSPopover!
    var portsPopover: NSPopover!
    private var portsItem: NSStatusItem?
    var settingsWindow: NSWindow?
    private var settingsWindowCloseObserver: NSObjectProtocol?
    
    let monitor = SystemMonitor()
    private var cancellables = Set<AnyCancellable>()
    private lazy var floatWindow = FloatWindowController(monitor: monitor)

    /// 這個程序是否為重複啟動、即將自行結束的實例。
    private var isDuplicateInstance = false

    /// 「捷徑」動作可能在 App 啟動途中就執行，要先準備好它們用的資料來源。
    func applicationWillFinishLaunching(_ notification: Notification) {
        let monitor = monitor
        AppDependencyManager.shared.add(dependency: monitor)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 已有另一個 MyNetBatt 在執行時直接結束，避免選單列出現兩組圖示、兩邊同時取樣與寫入資料。
        if Self.hasEarlierRunningInstance() {
            isDuplicateInstance = true
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        // 舊版每次啟動都會記下 build；有這筆紀錄代表是從舊版升級，而不是全新安裝。
        let isExistingUser = UserDefaults.standard.string(forKey: "lastLaunchedBuild") != nil
        restartWidgetAfterUpdate()

        setupPopovers()
        setupStatusBar()
        
        monitor.layoutChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.updateStatusBarWidths() }
            .store(in: &cancellables)
        
        NotificationCenter.default.addObserver(self, selector: #selector(openSettingsWindow), name: NSNotification.Name("OpenSettings"), object: nil)

        UNUserNotificationCenter.current().delegate = BatteryNotifier.shared

        // Wi‑Fi 自動登入（核心與獨立 App 共用，見 CaptivePortalIntegration.swift）
        CaptivePortalIntegration.start()
        #if DEBUG
        // 截圖用：-debugTab network 讓監控中心直接開在指定分頁（不必用 CGEvent 點側邊欄）
        if let tab = UserDefaults.standard.string(forKey: "debugTab") { monitor.mainWindowTab = tab }
        #endif

        // 主題與懸浮視窗的設定改變時重新套用。
        monitor.appearanceChanged
            .merge(with: monitor.floatWindowChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.applyAppearance() }
            .store(in: &cancellables)
        applyAppearance()

        HotKeyManager.shared.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleFloatWindow: self.monitor.showFloatWindow.toggle()
            case .openMainWindow: self.openSettingsWindow()
            }
        }
        HotKeyManager.shared.registerAll()

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        // 掛載、卸除或重新命名磁碟時立即更新儲存空間清單。
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            workspaceCenter.addObserver(self, selector: #selector(volumesDidChange), name: name, object: nil)
        }
        
        updateStatusBarWidths()

        IntroWindowController.shared.onOpenMainWindow = { [weak self] in self?.openSettingsWindow() }
        NotificationCenter.default.addObserver(forName: .showWhatsNew, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { IntroWindowController.shared.showWhatsNew(monitor: self.monitor) } }
        }
        NotificationCenter.default.addObserver(forName: .showOnboarding, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { IntroWindowController.shared.showOnboarding(monitor: self.monitor) } }
        }
        // 等選單列項目出現、第一輪取樣完成後再顯示導覽或新功能。
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self else { return }
            IntroWindowController.shared.showIfNeeded(monitor: self.monitor, isExistingUser: isExistingUser)
        }
    }

    /// App 更新後，舊版的小工具程序可能還在執行；系統會因為版本與磁碟上的 App 不符而拒絕更新小工具，
    /// 小工具就會一片空白。版本改變後第一次啟動時結束舊程序，系統會改用新版重新載入。
    private func restartWidgetAfterUpdate() {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        guard !build.isEmpty, UserDefaults.standard.string(forKey: "lastLaunchedBuild") != build else { return }
        UserDefaults.standard.set(build, forKey: "lastLaunchedBuild")
        Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            process.arguments = ["-x", "MyNetBattWidget"]
            try? process.run()
            process.waitUntilExit()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// 只保留最早啟動的實例；同時啟動時以 PID 決定，確保恰好留下一個。
    private static func hasEarlierRunningInstance() -> Bool {
        let current = NSRunningApplication.current
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let currentKey = (current.launchDate ?? .distantFuture, current.processIdentifier)
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains { other in
            guard other.processIdentifier != current.processIdentifier, !other.isTerminated else { return false }
            return (other.launchDate ?? .distantFuture, other.processIdentifier) < currentKey
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 重複的實例沒有最新資料，不要覆寫正在執行那一份的紀錄。
        guard !isDuplicateInstance else { return }
        CaptivePortalIntegration.stop()
        monitor.saveAppUsageHistory(force: true)
        monitor.saveBatteryHistory(force: true)
        monitor.saveHourlyTraffic(force: true)
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.removeObserver(self)
    }

    @objc private func volumesDidChange() {
        monitor.fetchStorageInfo()
    }

    @objc private func systemWillSleep() {
        monitor.handleSystemWillSleep()
    }

    @objc private func systemDidWake() {
        monitor.handleSystemWake()
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettingsWindow()
        return true
    }
    
    /// 只套用在自己的視窗上，不動 NSApp.appearance，選單列項目維持跟隨系統選單列的深淺。
    private var selectedAppearance: NSAppearance? {
        switch monitor.appearanceMode {
        case 1: return NSAppearance(named: .aqua)
        case 2: return NSAppearance(named: .darkAqua)
        default: return nil
        }
    }

    /// 玻璃質感時視窗本身要透明，內容區的材質才透得出後方的畫面。
    private func applyGlass(to window: NSWindow) {
        window.isOpaque = !monitor.glassStyle
        window.backgroundColor = monitor.glassStyle ? .clear : .windowBackgroundColor
        window.titlebarAppearsTransparent = monitor.glassStyle
        window.invalidateShadow()
    }

    private func applyAppearance() {
        let appearance = selectedAppearance
        netPopover.appearance = appearance
        batPopover.appearance = appearance
        portsPopover.appearance = appearance
        CaptivePortalWindow.appearance = appearance
        settingsWindow?.appearance = appearance
        if let settingsWindow { applyGlass(to: settingsWindow) }
        floatWindow.update(appearance: appearance)
    }

    @objc func openSettingsWindow() {
        if settingsWindow == nil { setupSettingsWindow() }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupPopovers() {
        netPopover = NSPopover()
        netPopover.behavior = .transient
        netPopover.contentSize = NSSize(width: Self.popoverWidth, height: 690)
        // 網路小視窗打開期間加快各 App 用量取樣。
        NotificationCenter.default.publisher(for: NSPopover.willShowNotification, object: netPopover)
            .sink { [weak self] _ in self?.monitor.setPerAppUsageVisible(true, source: "popover") }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSPopover.didCloseNotification, object: netPopover)
            .sink { [weak self] _ in
                self?.monitor.setPerAppUsageVisible(false, source: "popover")
                self?.netPopover.contentViewController = nil
            }
            .store(in: &cancellables)

        batPopover = NSPopover()
        batPopover.behavior = .transient
        batPopover.contentSize = NSSize(width: Self.popoverWidth, height: 690)
        // 電池小視窗打開期間加快電池取樣。
        NotificationCenter.default.publisher(for: NSPopover.willShowNotification, object: batPopover)
            .sink { [weak self] _ in self?.monitor.setBatteryDetailVisible(true, source: "popover") }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSPopover.didCloseNotification, object: batPopover)
            .sink { [weak self] _ in
                self?.monitor.setBatteryDetailVisible(false, source: "popover")
                self?.batPopover.contentViewController = nil
            }
            .store(in: &cancellables)

        portsPopover = NSPopover()
        portsPopover.behavior = .transient
        portsPopover.contentSize = NSSize(width: Self.popoverWidth, height: 420)
        NotificationCenter.default.publisher(for: NSPopover.didCloseNotification, object: portsPopover)
            .sink { [weak self] _ in self?.portsPopover.contentViewController = nil }
            .store(in: &cancellables)
    }

    /// 小視窗的 SwiftUI 畫面只在顯示時存在：關閉後仍保留的話，會隨每次資料更新在背景重算
    /// （電池小視窗含 2880 根長條的 48 小時圖），因此每次打開才建立、關閉後釋放。
    private func show(_ popover: NSPopover, from item: NSStatusItem, content: () -> NSViewController) {
        guard let button = item.button else { return }
        if popover.contentViewController == nil { popover.contentViewController = content() }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // 小視窗不是作用中的視窗時，開關與進度條會以灰色的非作用中外觀顯示，要點一下才上色。
        // 啟用 App 是非同步的，要等它成為作用中的 App 之後，小視窗才能成為主要視窗。
        NSApp.activate(ignoringOtherApps: true)
        for delay in [0.0, 0.15, 0.4] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak popover] in
                guard let popover, popover.isShown, let window = popover.contentViewController?.view.window, !window.isKeyWindow else { return }
                window.makeKey()
            }
        }
    }
    
    private func setupStatusBar() {
        netItem = NSStatusBar.system.statusItem(withLength: 1)
        if let button = netItem.button {
            let host = NSHostingView(rootView: NetworkBarView(monitor: monitor).allowsHitTesting(false))
            host.layer?.backgroundColor = NSColor.clear.cgColor
            button.addSubview(host)
            button.action = #selector(toggleNetPopover)
        }

        batItem = NSStatusBar.system.statusItem(withLength: 1)
        if let button = batItem.button {
            let host = NSHostingView(rootView: BatteryBarView(monitor: monitor).allowsHitTesting(false))
            host.layer?.backgroundColor = NSColor.clear.cgColor
            button.addSubview(host)
            button.action = #selector(toggleBatPopover)
        }
    }
    
    private func syncMetricItem(_ metric: MetricBarView.Metric, visible: Bool) {
        if visible, metricItems[metric] == nil {
            let width = MetricBarView.width
            let item = NSStatusBar.system.statusItem(withLength: width)
            if let button = item.button {
                let host = NSHostingView(rootView: MetricBarView(monitor: monitor, metric: metric).allowsHitTesting(false))
                host.frame = NSRect(x: 0, y: 0, width: width, height: 22)
                button.addSubview(host)
                button.target = self
                button.action = #selector(openSystemTab)
            }
            metricItems[metric] = item
        } else if !visible, let item = metricItems.removeValue(forKey: metric) {
            NSStatusBar.system.removeStatusItem(item)
        }
    }

    /// 連接埠圖示：設定裡打開才加到選單列。
    private func syncPortsItem() {
        if monitor.showPortsItem, portsItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: PortsBarView.width)
            if let button = item.button {
                let host = NSHostingView(rootView: PortsBarView(monitor: monitor).allowsHitTesting(false))
                host.frame = NSRect(x: 0, y: 0, width: PortsBarView.width, height: 22)
                button.addSubview(host)
                button.target = self
                button.action = #selector(togglePortsPopover)
                button.setAccessibilityLabel(String(localized: "連接埠"))
            }
            portsItem = item
        }
        if let item = portsItem {
            let width = PortsBarView.showsWatts(monitor) ? PortsBarView.widthWithWatts : PortsBarView.width
            if item.length != width {
                item.length = width
                item.button?.subviews.first?.frame = NSRect(x: 0, y: 0, width: width, height: 22)
            }
        }
        if !monitor.showPortsItem, let item = portsItem {
            if portsPopover.isShown { portsPopover.performClose(nil) }
            NSStatusBar.system.removeStatusItem(item)
            portsItem = nil
        }
    }

    @objc func togglePortsPopover(_ sender: AnyObject?) {
        guard let item = portsItem else { return }
        if portsPopover.isShown { portsPopover.performClose(sender) }
        else {
            monitor.fetchPortInfo()
            show(portsPopover, from: item) {
                NSHostingController(rootView: PortsPopoverView(monitor: monitor, openDashboard: { [weak self] section in
                    self?.monitor.portsSection = section
                    self?.openDashboard(.ports, closing: self?.portsPopover)
                }, onContentHeight: { [weak self] in self?.fit(self?.portsPopover, contentHeight: $0) }))
            }
        }
    }

    private static let popoverWidth: CGFloat = 380

    /// 小視窗的高度跟著卡片區伸縮：標題、底列與邊距約 92 pt（卡片區上下各有 14 pt 疊在標題與分隔線下），
    /// 最高 940 pt，螢幕較矮時再縮小；超過就捲動。
    private func fit(_ popover: NSPopover?, contentHeight: CGFloat) {
        guard let popover else { return }
        let screen = popover.contentViewController?.view.window?.screen ?? NSScreen.main
        let limit = min(940, (screen?.visibleFrame.height ?? 844) - 24)
        let height = min(max(contentHeight + 92, 240), limit).rounded()
        guard abs(popover.contentSize.height - height) > 1 else { return }
        popover.contentSize = NSSize(width: Self.popoverWidth, height: height)
    }

    /// 從小視窗打開監控中心的指定分頁。
    private func openDashboard(_ tab: MainTab, closing popover: NSPopover?) {
        popover?.performClose(nil)
        monitor.mainWindowTab = tab.rawValue
        openSettingsWindow()
    }

    @objc private func openSystemTab() {
        monitor.mainWindowTab = "system"
        openSettingsWindow()
    }

    @objc func updateStatusBarWidths() {
        syncMetricItem(.disk, visible: monitor.showDiskItem)
        syncMetricItem(.memory, visible: monitor.showMemItem)
        syncMetricItem(.cpu, visible: monitor.showCpuItem)
        syncPortsItem()

        if let btn = netItem.button {
            var nW: CGFloat = 6
            if monitor.showNetChart { nW += monitor.netChartWidth + 2 }
            if monitor.showNetSpeed { nW += monitor.netSpeedTextWidth }
            if monitor.showNetChart && monitor.showNetSpeed { nW += 4 }
            let finalNetWidth = max(nW, 1)
            netItem.length = finalNetWidth
            btn.subviews.first?.frame = NSRect(x: 0, y: 0, width: finalNetWidth, height: 22)
        }
        
        if let btn = batItem.button {
            var bW: CGFloat = 8
            // 稍微增加寬度以完美容納 "100%"，避免被截斷成 ...
            if monitor.showBatText { bW += 42 }
            if monitor.showBatIcon { bW += monitor.batIconLarge ? 28 : 22 }
            if monitor.showBatText && monitor.showBatIcon { bW += 4 }
            let finalBatWidth = max(bW, 1)
            batItem.length = finalBatWidth
            btn.subviews.first?.frame = NSRect(x: 0, y: 0, width: finalBatWidth, height: 22)
        }
        
        netItem.isVisible = monitor.showNetModule
        batItem.isVisible = monitor.showBatModule
    }
    
    /// 監控中心視窗只在開啟時建立、關閉時釋放：隱藏的 SwiftUI 視窗仍會隨每次資料更新重算
    /// （包含最多 2880 點的電量圖），常駐會讓 App 持續吃掉兩成以上 CPU。
    private func setupSettingsWindow() {
        let hostingController = NSHostingController(rootView: MainWindowView(monitor: monitor))
        let window = NSWindow(contentViewController: hostingController)
        window.title = String(localized: "MyNetBatt 監控中心")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        // 視窗每次開啟都重新建立，一律置中；不記住上次的位置，以免被還原到螢幕邊緣或螢幕外。
        // 剛建立時 SwiftUI 內容還沒排版、視窗尺寸是 0，要先定出尺寸再置中，否則會以左上角對齊螢幕中心。
        window.setContentSize(hostingController.view.fittingSize)
        window.center()
        window.appearance = selectedAppearance
        applyGlass(to: window)
        settingsWindowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let observer = self.settingsWindowCloseObserver {
                    NotificationCenter.default.removeObserver(observer)
                }
                self.settingsWindowCloseObserver = nil
                self.settingsWindow = nil
                // 視窗直接關閉時，電池頁與連接埠頁的 onDisappear 不一定會被呼叫。
                self.monitor.setBatteryDetailVisible(false, source: "mainWindow")
                self.monitor.portsSection = .ports
            }
        }
        settingsWindow = window
    }

    @objc func toggleNetPopover(_ sender: AnyObject?) {
        if netPopover.isShown { netPopover.performClose(sender) }
        else {
            show(netPopover, from: netItem) {
                NSHostingController(rootView: NetworkPopoverView(
                    monitor: monitor, openDashboard: { [weak self] in self?.openDashboard($0, closing: self?.netPopover) },
                    onContentHeight: { [weak self] in self?.fit(self?.netPopover, contentHeight: $0) }))
            }
        }
    }

    @objc func toggleBatPopover(_ sender: AnyObject?) {
        if batPopover.isShown { batPopover.performClose(sender) }
        else {
            show(batPopover, from: batItem) {
                NSHostingController(rootView: BatteryPopoverView(
                    monitor: monitor, openDashboard: { [weak self] in self?.openDashboard($0, closing: self?.batPopover) },
                    onContentHeight: { [weak self] in self?.fit(self?.batPopover, contentHeight: $0) }))
            }
        }
    }
}
