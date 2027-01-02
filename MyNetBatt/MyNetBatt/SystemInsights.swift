import AppKit
import Foundation
import SwiftUI

// MARK: - 系統熱狀態、連線細分與排行 App 快捷操作

/// macOS 系統散熱分級（對應 ProcessInfo.ThermalState；無風扇機型也能讀取）。
nonisolated enum ThermalLevel: Int, Equatable, Sendable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .nominal
        }
    }

    var title: String {
        switch self {
        case .nominal: return String(localized: "正常")
        case .fair: return String(localized: "偏高")
        case .serious: return String(localized: "偏熱")
        case .critical: return String(localized: "過熱降頻")
        }
    }

    var detail: String {
        switch self {
        case .nominal: return String(localized: "系統散熱正常")
        case .fair: return String(localized: "溫度略升，效能不受影響")
        case .serious: return String(localized: "散熱吃緊，系統可能降低效能")
        case .critical: return String(localized: "過熱保護中，已降低效能")
        }
    }

    var symbol: String {
        switch self {
        case .nominal, .fair: return "thermometer.medium"
        case .serious: return "thermometer.high"
        case .critical: return "thermometer.sun.fill"
        }
    }

    var color: Color {
        switch self {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        }
    }
}

/// Captive 引擎回報的外網連通狀態（不依賴 CaptiveEngine 本身，方便單元測試）。
nonisolated enum CaptiveConnectivityState: Equatable, Sendable {
    case normal
    case needsLogin
    case offline
}

/// 網路連線狀態細分：區分「已連線」「需要登入」「已連線，但無法連外網」「未連線」。
nonisolated enum NetworkConnectionStatus: Equatable, Sendable {
    case connected
    case needsLogin
    case noInternet
    case disconnected

    static func resolve(
        hasLocalIP: Bool,
        link: NetworkLink?,
        wifiPoweredOn: Bool,
        captive: CaptiveConnectivityState
    ) -> NetworkConnectionStatus {
        let linkSatisfied = link?.satisfied == true
        if !wifiPoweredOn, link?.wired != true, !linkSatisfied { return .disconnected }
        guard hasLocalIP || linkSatisfied else { return .disconnected }
        switch captive {
        case .needsLogin: return .needsLogin
        case .offline: return .noInternet
        case .normal: break
        }
        if let link, !link.satisfied { return .noInternet }
        return .connected
    }

    var title: String {
        switch self {
        case .connected: return String(localized: "已連線")
        case .needsLogin: return String(localized: "需要登入")
        case .noInternet: return String(localized: "已連線，但無法連外網")
        case .disconnected: return String(localized: "未連線")
        }
    }

    var color: Color {
        switch self {
        case .connected: return .green
        case .needsLogin, .noInternet: return .orange
        case .disconnected: return .secondary
        }
    }
}

// MARK: - 排行 App 快捷操作與系統工具入口

enum AppActions {
    /// 只允許操作真實存在、屬於使用者可見 App 且不是 MyNetBatt 本身的項目。
    static func canControl(bundlePath: String?) -> Bool {
        guard let raw = bundlePath, !raw.isEmpty else { return false }
        let standardized = URL(fileURLWithPath: raw).standardizedFileURL.path
        let selfPath = Bundle.main.bundleURL.standardizedFileURL.path
        guard standardized != selfPath else { return false }
        guard AppOwnerResolver.isUserFacing(standardized) else { return false }
        return FileManager.default.fileExists(atPath: standardized)
    }

    static func runningApps(bundlePath: String) -> [NSRunningApplication] {
        let targetPath = URL(fileURLWithPath: bundlePath).standardizedFileURL.path
        let targetBundleID = Bundle(path: targetPath)?.bundleIdentifier
        let selfPID = NSRunningApplication.current.processIdentifier
        return NSWorkspace.shared.runningApplications.filter { app in
            guard app.processIdentifier != selfPID, !app.isTerminated else { return false }
            if let path = app.bundleURL?.standardizedFileURL.path, path == targetPath { return true }
            if let targetBundleID, app.bundleIdentifier == targetBundleID { return true }
            return false
        }
    }

    /// 切換到該 App；若目前沒在執行，改在 Finder 中顯示。
    static func activate(bundlePath: String) {
        guard canControl(bundlePath: bundlePath) else { return }
        if let app = runningApps(bundlePath: bundlePath).first {
            app.unhide()
            app.activate(options: [])
        } else {
            revealInFinder(bundlePath: bundlePath)
        }
    }

    static func revealInFinder(bundlePath: String) {
        guard FileManager.default.fileExists(atPath: bundlePath) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: bundlePath)])
    }

    /// 要求正常結束 App（相當於 Cmd+Q，不使用強制終止，讓 App 有機會存檔）。
    @discardableResult
    static func terminate(bundlePath: String) -> Bool {
        guard canControl(bundlePath: bundlePath) else { return false }
        let targets = runningApps(bundlePath: bundlePath)
        guard !targets.isEmpty else { return false }
        var requested = false
        for app in targets where app.terminate() { requested = true }
        return requested
    }

    /// 打開 macOS 內建「活動監視器」（不操作其他 App 視窗，不需要輔助使用權限）。
    static func openActivityMonitor() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    /// 打開「系統設定 › 儲存空間」。
    static func openStorageSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") else { return }
        NSWorkspace.shared.open(url)
    }
}

/// 排行 App 列共用的右鍵選單與操作按鈕（只對使用者可見 App 顯示，不誤關系統服務）。
struct AppRowActionsContent: View {
    let bundlePath: String

    var body: some View {
        Button("顯示 App") { AppActions.activate(bundlePath: bundlePath) }
        Button("在 Finder 中顯示") { AppActions.revealInFinder(bundlePath: bundlePath) }
        if !AppActions.runningApps(bundlePath: bundlePath).isEmpty {
            Divider()
            Button("結束 App", role: .destructive) { AppActions.terminate(bundlePath: bundlePath) }
        }
    }
}

struct AppRowActionButton: View {
    let bundlePath: String?
    var hovering: Bool

    var body: some View {
        if let bundlePath, AppActions.canControl(bundlePath: bundlePath) {
            Menu {
                AppRowActionsContent(bundlePath: bundlePath)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .opacity(hovering ? 1 : 0.28)
            .help("操作 App")
            .accessibilityLabel("操作 App")
        }
    }
}

extension View {
    @ViewBuilder
    func appRowContextMenu(bundlePath: String?) -> some View {
        if let bundlePath, AppActions.canControl(bundlePath: bundlePath) {
            self.contextMenu { AppRowActionsContent(bundlePath: bundlePath) }
        } else {
            self
        }
    }
}

/// 打開 macOS「活動監視器」的精簡按鈕。
struct ActivityMonitorButton: View {
    var compact = true

    var body: some View {
        Button {
            AppActions.openActivityMonitor()
        } label: {
            if compact {
                Image(systemName: "waveform.path.ecg.rectangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Label("打開活動監視器", systemImage: "waveform.path.ecg.rectangle")
            }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .help("打開活動監視器")
        .accessibilityLabel("打開活動監視器")
    }
}
