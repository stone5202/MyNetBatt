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
    /// 選單列上的項目，以編號（BarGroup.slot）對應；第一次用到才建立，最多和小工具一樣多。
    private var barItems: [Int: NSStatusItem] = [:]
    private var barPopovers: [Int: NSPopover] = [:]
    /// 展開／收合的箭頭；有小工具選「收進箭頭」才建立。
    private var barToggle: NSStatusItem?
    /// 各項目在選單列上由左到右的順序（包含目前隱藏的）。
    private var barOrder: [Int] = []
    /// 已經和選單列對齊過的排列；不同時才需要重新分配內容。
    private var arrangedLayout: [[BarModule]]?
    private var needsBarRealignment = false
    /// 目前開著的小視窗各顯示哪個小工具，用來決定哪些取樣要加快。
    private var openModules: [Int: BarModule] = [:] { didSet { updatePopoverSampling() } }
    /// 小視窗關閉後要接著打開的那一頁（點了合併項目的另一格）。
    private var reopenModules: [Int: BarModule] = [:]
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

        monitor.layoutChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.syncBarItems() }
            .store(in: &cancellables)
        monitor.barOrderCheck
            .sink { [weak self] in self?.adoptBarOrder() }
            .store(in: &cancellables)
        
        NotificationCenter.default.addObserver(self, selector: #selector(openSettingsWindow), name: NSNotification.Name("OpenSettings"), object: nil)

        UNUserNotificationCenter.current().delegate = BatteryNotifier.shared

        // Wi‑Fi 自動登入（核心與獨立 App 共用，見 CaptivePortalIntegration.swift）
        CaptivePortalIntegration.start()
        CaptiveEngine.shared.$status
            .map { status -> CaptiveConnectivityState in
                switch status {
                case .captive, .attention: return .needsLogin
                case .offline: return .offline
                default: return .normal
                }
            }
            .removeDuplicates()
            .sink { [weak self] state in
                guard let self else { return }
                self.monitor.captiveConnectivity = state
                self.monitor.captiveProblem = state != .normal
                self.monitor.updateNetworkConnectionStatus()
            }
            .store(in: &cancellables)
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
            default: if let module = action.module { self.togglePopover(module) }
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
        
        syncBarItems()
        trackBarAccessibility()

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
        monitor.speedTest.cancel()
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
        for popover in barPopovers.values { popover.appearance = appearance }
        CaptivePortalWindow.appearance = appearance
        settingsWindow?.appearance = appearance
        if let settingsWindow { applyGlass(to: settingsWindow) }
        floatWindow.update(appearance: appearance)
    }

    @objc func openSettingsWindow() {
        if settingsWindow == nil { setupSettingsWindow() }
        if pendingPopover != nil { pendingPopover = nil }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: 選單列小工具

    /// 讓選單列上的項目和設定一致。隱藏的項目只留位置、不留畫面，不會在背景跟著取樣結果重繪。
    @objc func syncBarItems() {
        let sameLayout = arrangedLayout == monitor.barLayout.arrangement
        alignBarContent()
        for slot in BarModule.allCases.indices {
            let modules = monitor.visibleBarModules(in: slot)
            guard !modules.isEmpty else {
                guard let item = barItems[slot], item.isVisible else { continue }
                barPopovers[slot]?.close()
                item.isVisible = false
                item.button?.subviews.forEach { $0.removeFromSuperview() }
                continue
            }
            if sameLayout, barItems[slot]?.isVisible != true { needsBarRealignment = true }
            let item = barItems[slot] ?? makeBarItem(slot)
            let width = monitor.barWidth(of: modules)
            if item.length != width { item.length = width }
            if !item.isVisible { item.isVisible = true }
            guard let button = item.button else { continue }
            button.setAccessibilityLabel(modules.map(\.title).joined(separator: String(localized: "、")))
            if button.subviews.isEmpty { button.addSubview(NSHostingView(rootView: BarSlotView(monitor: monitor, slot: slot).allowsHitTesting(false))) }
            // 按鈕目前就是 22 點高；高度不同時仍保持垂直置中。
            button.subviews.first?.frame = NSRect(x: 0, y: (button.bounds.height - 22) / 2, width: width, height: 22)
            button.subviews.first?.autoresizingMask = [.minYMargin, .maxYMargin]
            // 項目裡少了一個小工具時，開著的小視窗可能換了一頁。
            if openModules[slot] != nil { openModules[slot] = BarPopoverView.current(monitor, slot) }
        }
        // 系統重新顯示隱藏項目時，可能把它放到最左邊。等位置穩定再依設定分配內容，
        // 避開開著的小視窗，否則會把使用中的頁面換掉。
        if needsBarRealignment, pendingPopover == nil, openModules.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, needsBarRealignment, pendingPopover == nil, openModules.isEmpty else { return }
                needsBarRealignment = false
                readBarOrder()
                assignBarSlots()
            }
        }
        syncBarToggle()
        updateBarAccessibility()
    }

    /// 有小工具選「收進箭頭」時，選單列上多一個箭頭。
    private func syncBarToggle() {
        let shows = monitor.usesBarToggle
        guard shows || barToggle != nil else { return }
        let item = barToggle ?? NSStatusBar.system.statusItem(withLength: 20)
        if barToggle == nil {
            item.autosaveName = "MyNetBatt-toggle"
            item.button?.target = self
            item.button?.action = #selector(barToggleClicked)
            barToggle = item
        }
        if item.isVisible != shows { item.isVisible = shows }
        let title = monitor.barExpanded ? String(localized: "收起 MyNetBatt 小工具") : String(localized: "展開 MyNetBatt 小工具")
        item.button?.image = NSImage(systemSymbolName: monitor.barExpanded ? "chevron.right" : "chevron.left", accessibilityDescription: title)
        item.button?.toolTip = title
    }

    @objc private func barToggleClicked() {
        if pendingPopover != nil { pendingPopover = nil }
        monitor.barExpanded.toggle()
    }

    /// 選單列可能只顯示圖示，讓 VoiceOver 也讀得到電量、供電狀態與 Wi‑Fi 訊號。
    private func updateBarAccessibility() {
        let separator = String(localized: "、")
        for (slot, item) in barItems {
            let values = monitor.visibleBarModules(in: slot).compactMap { module -> String? in
                switch module {
                case .battery: return "\(monitor.batPct)%\(separator)\(monitor.batteryPowerSource)"
                case .network: return monitor.showWiFiSignal ? monitor.barWiFi.title : nil
                default: return nil
                }
            }
            item.button?.setAccessibilityValue(values.isEmpty ? nil : values.joined(separator: separator))
        }
    }

    /// 電量、供電狀態或 Wi‑Fi 訊號改變時更新一次，再等下一次改變。
    private func trackBarAccessibility() {
        withObservationTracking {
            _ = (monitor.batPct, monitor.batteryPowerSource, monitor.barWiFi)
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                self?.updateBarAccessibility()
                self?.trackBarAccessibility()
            }
        }
    }

    /// 設定頁改了排列時，把各項目的內容換到對應的左右位置。App 不能指定項目在選單列上的位置，
    /// 但新項目一定出現在最左邊，所以可以先推算；等系統排好後再用實際位置核對一次。
    private func alignBarContent() {
        let layout = monitor.barLayout
        guard layout.arrangement != arrangedLayout else { return }
        needsBarRealignment = false
        let isFirst = arrangedLayout == nil
        arrangedLayout = layout.arrangement
        for slot in layout.groups.map(\.slot).sorted() where !barOrder.contains(slot) { barOrder.insert(slot, at: 0) }
        if !isFirst { assignBarSlots() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, layout.arrangement == arrangedLayout else { return }
            // 剛啟動時內容照上次的項目擺，只讓設定頁的順序跟上；之後以設定頁的順序為準。
            if isFirst { adoptBarOrder() } else { readBarOrder(); assignBarSlots() }
        }
    }

    private func assignBarSlots() {
        var layout = monitor.barLayout
        layout.assignSlots(leftToRight: barOrder)
        if layout != monitor.barLayout { monitor.barLayout = layout }
    }

    /// 使用者按住 ⌘ 在選單列上拖過項目後，讓設定頁的順序跟著實際位置；選單列本身不會變。
    private func adoptBarOrder() {
        guard !needsBarRealignment else { return }
        readBarOrder()
        var layout = monitor.barLayout
        layout.adoptOrder(slotsLeftToRight: barOrder)
        guard layout != monitor.barLayout else { return }
        arrangedLayout = layout.arrangement
        monitor.barLayout = layout
    }

    /// 讀取顯示中的項目實際的左右順序；位置還沒排好（重疊、讀不到，或接了外接螢幕、選單列正在換螢幕，
    /// 項目分散在兩個螢幕上）時維持原本的順序。
    private func readBarOrder() {
        let visible = barOrder.filter { barItems[$0]?.isVisible == true }
        let positions = visible.compactMap { slot in
            barItems[slot]?.button?.window.flatMap { window in window.frame.isEmpty ? nil : window.screen.map { (slot: slot, x: window.frame.minX, screen: $0.frame) } }
        }
        guard positions.count == visible.count, Set(positions.map(\.x)).count == visible.count,
              positions.allSatisfy({ $0.screen == positions.first?.screen }) else { return }
        var sorted = positions.sorted { $0.x < $1.x }.map(\.slot)[...]
        barOrder = barOrder.map { visible.contains($0) ? sorted.removeFirst() : $0 }
    }

    private func makeBarItem(_ slot: Int) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: 1)
        // 系統用這個名稱記住位置與顯示狀態。前兩個沿用舊版網路與電池自動取的名稱，升級後位置不變。
        item.autosaveName = slot < 2 ? "Item-\(slot)" : "MyNetBatt-\(slot)"
        item.button?.target = self
        item.button?.action = #selector(barItemClicked)
        barItems[slot] = item
        return item
    }

    @objc private func barItemClicked(_ sender: NSStatusBarButton) {
        if pendingPopover != nil { pendingPopover = nil }
        guard let slot = barItems.first(where: { $0.value.button === sender })?.key, let module = clickedModule(slot, sender) else { return }
        // 以 openModules 判斷而不是 isShown：小視窗開始關閉後 isShown 就是 false，但要等 didClose 才算關完，
        // 這之前再打開會被接著來的 didClose 清掉。
        guard let current = openModules[slot] else { return open(slot, module) }
        if current == module { barPopovers[slot]?.performClose(sender) } else { select(module, in: slot); reopen(slot, module) }
    }

    /// 等小視窗關完再打開指定的那一頁；沒有真的關閉時一秒後作廢。
    private func reopen(_ slot: Int, _ module: BarModule) {
        reopenModules[slot] = module
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.reopenModules[slot] = nil }
    }

    /// 合併項目依點擊的位置決定打開哪一個小工具；用鍵盤或輔助使用按下時沒有位置，打開上次看的那一頁。
    private func clickedModule(_ slot: Int, _ button: NSStatusBarButton) -> BarModule? {
        guard let x = clickPoint(in: button)?.x else { return BarPopoverView.current(monitor, slot) }
        return module(in: slot, at: x)
    }

    private func module(in slot: Int, at x: CGFloat) -> BarModule? {
        BarLayout.module(at: x, widths: monitor.barWidths(monitor.visibleBarModules(in: slot)), spacing: SystemMonitor.barSpacing)
    }

    /// 目前這次滑鼠點擊在按鈕座標裡的位置；不是滑鼠點擊時為 nil。
    /// 選單列項目收到的點擊事件，位置一律是整個項目的正中央，所以要看滑鼠實際在哪裡。
    private func clickPoint(in button: NSStatusBarButton) -> NSPoint? {
        guard let event = NSApp.currentEvent, [.leftMouseDown, .leftMouseUp].contains(event.type), let window = button.window else { return nil }
        return button.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    }

    private func makePopover(_ slot: Int) -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: Self.popoverWidth, height: 560)
        popover.appearance = selectedAppearance
        // 小視窗開著時點選單列，系統只會關閉小視窗、不會通知按鈕；點的是合併項目的另一格時，關完就接著打開那一頁。
        NotificationCenter.default.publisher(for: NSPopover.willCloseNotification, object: popover)
            .sink { [weak self] _ in
                guard let self, let button = barItems[slot]?.button, NSApp.currentEvent?.window === button.window, let point = clickPoint(in: button),
                      let clicked = module(in: slot, at: point.x), let current = openModules[slot], clicked != current else { return }
                reopen(slot, clicked)
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSPopover.didCloseNotification, object: popover)
            .sink { [weak self, weak popover] _ in
                // 小視窗的畫面只在顯示時存在：關閉後仍保留的話，會隨每次資料更新在背景重算
                // （電池小視窗含 2880 根長條的 48 小時圖），因此每次打開才建立、關閉後釋放。
                popover?.contentViewController = nil
                self?.openModules[slot] = nil
                if let module = self?.reopenModules.removeValue(forKey: slot) {
                    DispatchQueue.main.async { self?.open(slot, module) }
                } else {
                    self?.pinOpenModules()
                }
            }
            .store(in: &cancellables)
        barPopovers[slot] = popover
        return popover
    }

    private func select(_ module: BarModule, in slot: Int) {
        monitor.popoverModule = module
        openModules[slot] = module
    }

    /// 小視窗開著的項目維持原樣，不會因為狀況解除或收合而突然消失；關閉後才恢復。
    private func pinOpenModules() {
        monitor.barPinned = Set(openModules.keys.flatMap(monitor.visibleBarModules) + openModules.values + [pendingPopover?.module].compactMap { $0 })
    }
    /// 快捷鍵要打開的小工具剛顯示出來，還在等系統排好位置。
    private var pendingPopover: (module: BarModule, id: UUID)? { didSet { pinOpenModules() } }

    /// 用快捷鍵打開或關閉小視窗；目前沒出現的小工具會先顯示出來。
    private func togglePopover(_ module: BarModule) {
        // 再按同一鍵取消，改按其他鍵則由新請求接手。即使按 A、B、A，第一個 A 也不能提前開啟。
        if let pending = pendingPopover {
            pendingPopover = nil
            if pending.module == module { return }
        }
        guard let slot = monitor.barLayout.groups.first(where: { $0.modules.contains(module) })?.slot else {
            return openDashboard(module.tab, section: .ports)
        }
        if let current = openModules[slot] {
            if current == module { barPopovers[slot]?.performClose(nil) } else { select(module, in: slot); pinOpenModules() }
            return
        }
        for popover in barPopovers.values where popover.isShown { popover.performClose(nil) }
        guard !monitor.isBarModuleShown(module) else { return open(slot, module) }
        let id = UUID()
        pendingPopover = (module, id)
        // 等系統把剛出現的項目排好位置，小視窗才會對準它。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, pendingPopover?.id == id else { return }
            if openModules[slot] == nil, monitor.barLayout.modules(in: slot).contains(module) { open(slot, module) }
            pendingPopover = nil
        }
    }

    private func open(_ slot: Int, _ module: BarModule) {
        adoptBarOrder()
        // 選單列空間不足或切換螢幕時，系統可能給出高度為零的視窗，無法定位小視窗。
        guard let button = barItems[slot]?.button, let window = button.window, !window.frame.isEmpty else {
            pinOpenModules()
            return openDashboard(module.tab, section: .ports)
        }
        let popover = barPopovers[slot] ?? makePopover(slot)
        select(module, in: slot)
        pinOpenModules()
        let maxHeight = Self.maxPopoverHeight(on: window.screen)
        if popover.contentViewController == nil {
            popover.contentViewController = NSHostingController(rootView: BarPopoverView(
                monitor: monitor, slot: slot, maxHeight: maxHeight,
                select: { [weak self] in self?.select($0, in: slot) },
                openDashboard: { [weak self, weak popover] tab, section in
                    popover?.performClose(nil)
                    self?.openDashboard(tab, section: section)
                },
                onContentHeight: { [weak popover] in
                    // 標題、底列與邊距約 92 pt（卡片區上下各有 14 pt 疊在標題與分隔線下）；超過上限就捲動。
                    let height = min(max($0 + 92, 240), maxHeight).rounded()
                    guard let popover, abs(popover.contentSize.height - height) > 1 else { return }
                    popover.contentSize = NSSize(width: Self.popoverWidth, height: height)
                }))
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // 若系統沒有顯示小視窗，就不會收到 didClose；立即還原取樣與暫時顯示的項目。
        guard popover.isShown else {
            popover.contentViewController = nil
            openModules[slot] = nil
            pinOpenModules()
            return openDashboard(module.tab, section: .ports)
        }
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

    /// 小視窗打開期間加快它用得到的取樣，關閉或換頁後恢復。
    private func updatePopoverSampling() {
        let open = Set(openModules.values)
        monitor.setPerAppUsageVisible(open.contains(.network), source: "popover")
        monitor.setBatteryDetailVisible(open.contains(.battery), source: "popover")
        monitor.setProcessListVisible(open.intersection([.cpu, .memory]))
        if open.contains(.ports), !portsPopoverOpen { monitor.fetchPortInfo() }
        portsPopoverOpen = open.contains(.ports)
    }
    private var portsPopoverOpen = false

    private static let popoverWidth: CGFloat = 380

    /// 以選單列項目所在的螢幕計算：最高 940 pt，螢幕較矮時縮到放得下為止。
    private static func maxPopoverHeight(on screen: NSScreen?) -> CGFloat {
        min(940, ((screen ?? NSScreen.main)?.visibleFrame.height ?? 844) - 24)
    }

    /// 從小視窗打開監控中心的指定分頁。
    private func openDashboard(_ tab: MainTab, section: PortsSection) {
        monitor.portsSection = section
        monitor.mainWindowTab = tab.rawValue
        openSettingsWindow()
    }

    /// 監控中心視窗只在開啟時建立、關閉時釋放：隱藏的 SwiftUI 視窗仍會隨每次資料更新重算
    /// （包含最多 2880 點的電量圖），常駐會讓 App 持續吃掉兩成以上 CPU。
    private func setupSettingsWindow() {
        let hostingController = NSHostingController(rootView: MainWindowView(monitor: monitor))
        // 先建立視窗再放內容，SwiftUI 才會加上系統工具列與收合側邊欄的按鈕；
        // 用 NSWindow(contentViewController:) 建立的視窗不會有。
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.contentViewController = hostingController
        window.title = String(localized: "MyNetBatt 監控中心")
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
                // 視窗直接關閉時，各頁的 onDisappear 不一定會被呼叫；漏清會一直維持高頻取樣。
                for source in ["mainWindow", "overview", "devices"] {
                    self.monitor.setBatteryDetailVisible(false, source: source)
                }
                self.monitor.setPerAppUsageVisible(false, source: "mainWindow")
                self.monitor.portsSection = .ports
                // 調整另一組排列時直接關掉視窗，選單列也要恢復。
                self.monitor.barEditSide = nil
            }
        }
        settingsWindow = window
    }
}
