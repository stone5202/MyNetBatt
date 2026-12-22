import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

extension SystemMonitor {
    func fetchThunderboltDevices() {
        runExclusive("thunderboltDevices") {
            let snapshot = ExternalDevices.parse(self.runCommandData("/usr/sbin/system_profiler", ["-json"] + ExternalDevices.dataTypes))
            await MainActor.run {
                self.assignIfChanged(\.thunderboltDevices, snapshot)
                self.assignIfChanged(\.thunderboltStatus, snapshot.isEmpty
                    ? String(localized: "沒有外接 Thunderbolt / USB-C 設備")
                    : String(localized: "目前偵測到 \(snapshot.count) 個外接設備"))
            }
        }
    }
}
