import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

extension SystemMonitor {
    func fetchSystemInfo() {
        runExclusive("systemInfo") {
            var cpuModel = SystemReaders.cpuBrand
            if cpuModel.isEmpty { cpuModel = "Apple Silicon Processor" }

            let macModel = SystemReaders.hardwareModel

            let gpuModel = cpuModel.contains("Apple")
                ? "\(cpuModel) GPU"
                : String(localized: "內建顯示晶片")

            let totalRamGb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
            let memoryParts = SystemReaders.memoryParts() ?? MemoryParts()
            let usedRamGb = memoryParts.used / 1_073_741_824.0
            let ramStr = String(format: "%.1f GB / %.1f GB", usedRamGb, totalRamGb)
            let rPct = totalRamGb > 0 ? max(0, min(100, (usedRamGb / totalRamGb) * 100.0)) : 0

            func formatStorageBytes(_ bytes: Double) -> String {
                if bytes >= 1024 * 1024 * 1024 {
                    return String(format: "%.2f GB", bytes / (1024 * 1024 * 1024))
                } else if bytes >= 1024 * 1024 {
                    return String(format: "%.1f MB", bytes / (1024 * 1024))
                } else if bytes >= 1024 {
                    return String(format: "%.1f KB", bytes / 1024)
                } else {
                    return String(format: "%.0f B", bytes)
                }
            }

            let pressure = SystemReaders.memoryPressure()

            let swap = SystemReaders.swapUsage()
            let swapUsedBytes = swap?.usedBytes ?? 0
            let swapTotalBytes = swap?.totalBytes ?? 0

            let swapStr = "\(formatStorageBytes(swapUsedBytes)) / \(formatStorageBytes(swapTotalBytes))"
            let sPct = swapTotalBytes > 0 ? max(0, min(100, (swapUsedBytes / swapTotalBytes) * 100)) : 0

            // 只有 Mach API 取樣失敗時才退回 top（top -l 2 本身就要 1 秒以上）。
            var cUsage = 0.0
            if let sampled = self.sampleSystemCPUUsage() {
                cUsage = sampled
            } else {
                let topOut = self.runCommand("/usr/bin/top", ["-l", "2", "-n", "0"])
                for line in topOut.components(separatedBy: .newlines).reversed() where line.contains("CPU usage:") {
                    if let idleStr = self.extract(pattern: "([0-9.]+)%\\s*idle", from: line),
                       let idle = Double(idleStr) {
                        cUsage = max(0, min(100, 100.0 - idle))
                        break
                    }
                }
            }

            let gpuUsage = SystemReaders.gpuUtilization() ?? 0.0

            let fCpu = cpuModel
            let fMac = macModel
            let fGpu = gpuModel
            let fRam = ramStr
            let fSwap = swapStr
            let fCpuUsage = cUsage
            let fGpuUsage = gpuUsage
            let fRamPct = rPct
            let fSwapPct = sPct

            await MainActor.run {
                self.assignIfChanged(\.cpuModelStr, fCpu)
                self.assignIfChanged(\.macModelStr, fMac)
                self.assignIfChanged(\.gpuModelStr, fGpu)
                self.assignIfChanged(\.ramUsageStr, fRam)
                self.assignIfChanged(\.ramUsagePct, fRamPct)
                self.assignIfChanged(\.memoryParts, memoryParts)
                if let pressure {
                    self.assignIfChanged(\.memoryPressurePct, pressure.percent)
                    self.assignIfChanged(\.memoryPressureLevel, pressure.level)
                }
                self.assignIfChanged(\.swapUsageStr, fSwap)
                self.assignIfChanged(\.swapUsagePct, fSwapPct)
                self.assignIfChanged(\.currentCpuUsage, fCpuUsage)
                self.assignIfChanged(\.currentGpuUsage, fGpuUsage)
                self.assignIfChanged(\.thermalLevel, ThermalLevel(ProcessInfo.processInfo.thermalState))

                self.cpuHistory.append(SimpleData(time: Date(), value: fCpuUsage))
                if self.cpuHistory.count > 60 { self.cpuHistory.removeFirst() }

                self.gpuHistory.append(SimpleData(time: Date(), value: fGpuUsage))
                if self.gpuHistory.count > 60 { self.gpuHistory.removeFirst() }

                self.ramHistory.append(SimpleData(time: Date(), value: fRamPct))
                if self.ramHistory.count > 60 { self.ramHistory.removeFirst() }
            }
        }
    }


    /// 風扇轉速變化快又只有系統效能頁與 CPU 小視窗會顯示，所以由它們開著時定時呼叫。
    func fetchFans() {
        runExclusive("fans") {
            let fans = SMCReader.fans()
            await MainActor.run { self.assignIfChanged(\.fans, fans) }
        }
    }

    /// 例如「2310 / 2450 RPM」；全部沒在轉時為「停止中」。
    var fanSpeedText: String {
        let speeds = fans.map { Int($0.rpm.rounded()) }
        guard speeds.contains(where: { $0 > 0 }) else { return String(localized: "停止中") }
        return speeds.map(String.init).joined(separator: " / ") + " RPM"
    }

    /// 卸載並退出外接磁碟；失敗時回傳錯誤訊息（例如磁碟上還有檔案正在使用）。
    func ejectVolume(_ volume: StorageVolumeInfo) async -> String? {
        let path = volume.mountPath
        let message = await Task.detached { Self.eject(path) }.value
        fetchStorageInfo()
        return message
    }

    /// 回傳 nil 代表已退出。同一顆磁碟有好幾個分割區時，退出第一個會連其他的一起退出，
    /// 這時再退出其他分割區會得到錯誤，所以以磁碟實際上還在不在為準。
    nonisolated private static func eject(_ path: String) -> String? {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: URL(fileURLWithPath: path))
            return nil
        } catch {
            for _ in 0..<10 {
                let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? []
                if !mounted.contains(where: { $0.path == path }) { return nil }
                Thread.sleep(forTimeInterval: 0.1)
            }
            // 系統對「使用中」只給錯誤代碼（fBsyErr），換成看得懂的說明。
            return (error as NSError).code == -47 ? String(localized: "磁碟上還有檔案正在使用，關閉使用它的 App 後再試一次。") : error.localizedDescription
        }
    }

    /// 依序退出所有外接磁碟；回傳退出失敗的磁碟名稱與原因（全部成功時為空）。
    func ejectAllVolumes() async -> [(name: String, message: String)] {
        let targets = storageVolumes.filter(\.isEjectable)
        let failures = await Task.detached { () -> [(name: String, message: String)] in
            var failures: [(name: String, message: String)] = []
            for volume in targets {
                if let message = Self.eject(volume.mountPath) { failures.append((volume.name, message)) }
            }
            return failures
        }.value
        fetchStorageInfo()
        return failures
    }

    /// 磁碟容量與外接磁碟清單變化很慢：每 30 秒更新一次，掛載／卸除磁碟時由 AppDelegate 立即觸發。
    func fetchStorageInfo() {
        runExclusive("storage") {
            var dUsedStr = "-- GB"
            var dFreeStr = "-- GB"
            var dTotalStr = "-- GB"
            var dPct = 0.0

            let fileURL = URL(fileURLWithPath: "/")
            if let values = try? fileURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey]),
               let total = values.volumeTotalCapacity {
                let availableImportant = values.volumeAvailableCapacityForImportantUsage
                let availableNormal = values.volumeAvailableCapacity
                let available = Double(availableImportant ?? Int64(availableNormal ?? 0))
                let totalD = Double(total)
                let used = max(0, totalD - available)

                dUsedStr = String(format: "%.1f GB", used / 1_000_000_000.0)
                dFreeStr = String(format: "%.1f GB", available / 1_000_000_000.0)
                dTotalStr = String(format: "%.1f GB", totalD / 1_000_000_000.0)
                if totalD > 0 { dPct = max(0, min(100, used / totalD * 100)) }
            }

            let volumeKeys: Set<URLResourceKey> = [
                .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey,
                .volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsLocalKey
            ]
            var volumes: [StorageVolumeInfo] = []
            if let urls = FileManager.default.mountedVolumeURLs(
                includingResourceValuesForKeys: Array(volumeKeys),
                options: [.skipHiddenVolumes]
            ) {
                for url in urls {
                    guard let values = try? url.resourceValues(forKeys: volumeKeys),
                          values.volumeIsLocal == true,
                          let total = values.volumeTotalCapacity, total > 0 else { continue }
                    // ExFAT、FAT32 等格式的「重要用途可用空間」固定是 0，要改用一般的可用空間，否則會顯示成全滿。
                    let important = values.volumeAvailableCapacityForImportantUsage ?? 0
                    let available = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
                    let total64 = Int64(total)
                    let used = max(0, total64 - available)
                    let isInternal = values.volumeIsInternal ?? (url.path == "/")
                    if isInternal && url.path != "/" { continue }
                    let name = values.volumeName ?? (url.path == "/" ? "Macintosh HD" : url.lastPathComponent)
                    volumes.append(StorageVolumeInfo(
                        id: url.path, name: name, mountPath: url.path, usedBytes: used,
                        availableBytes: available, totalBytes: total64, isInternal: isInternal,
                        isEjectable: !isInternal && url.path != "/"
                    ))
                }
            }
            volumes.sort { lhs, rhs in
                if lhs.isInternal != rhs.isInternal { return lhs.isInternal && !rhs.isInternal }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }

            let fDiskUsed = dUsedStr
            let fDiskFree = dFreeStr
            let fDiskTotal = dTotalStr
            let fDiskPct = dPct
            let fVolumes = volumes

            await MainActor.run {
                self.assignIfChanged(\.diskUsedStr, fDiskUsed)
                self.assignIfChanged(\.diskFreeStr, fDiskFree)
                self.assignIfChanged(\.diskTotalStr, fDiskTotal)
                self.assignIfChanged(\.diskUsagePct, fDiskPct)
                self.assignIfChanged(\.storageVolumes, fVolumes)
            }
        }
    }
}
