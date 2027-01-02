import Foundation
import Observation

// MARK: - 手動網路測速（呼叫 macOS 內建 /usr/bin/networkQuality）

nonisolated struct SpeedTestResult: Codable, Equatable, Sendable {
    /// 下載速度（Mbps）
    let downloadMbps: Double
    /// 上傳速度（Mbps）
    let uploadMbps: Double
    /// 網路反應力（RPM，每分鐘往返次數）；未回報時為 nil。
    let responsivenessRPM: Int?
    /// 基準延遲（毫秒）；未回報時為 nil。
    let baseRTTMs: Double?
    /// 測速當下使用的介面名稱（如 en0）。
    let interfaceName: String?
    /// 完成測速的時間。
    let testedAt: Date

    var downloadText: String { Self.formatMbps(downloadMbps) }
    var uploadText: String { Self.formatMbps(uploadMbps) }

    var latencyText: String? {
        guard let rtt = baseRTTMs, rtt.isFinite, rtt > 0 else { return nil }
        return rtt >= 100 ? String(format: "%.0f ms", rtt) : String(format: "%.1f ms", rtt)
    }

    /// 依 Apple networkQuality 分級：1000 以上為高、200 以上為中、低於 200 為低。
    var responsivenessText: String? {
        guard let rpm = responsivenessRPM, rpm > 0 else { return nil }
        let grade: String = if rpm >= 1000 {
            String(localized: "高")
        } else if rpm >= 200 {
            String(localized: "中")
        } else {
            String(localized: "低")
        }
        return String(localized: "\(rpm) RPM（\(grade)）")
    }

    static func formatMbps(_ mbps: Double) -> String {
        guard mbps.isFinite, mbps > 0 else { return "--" }
        if mbps >= 1000 { return String(format: "%.2f Gbps", mbps / 1000.0) }
        if mbps >= 100 { return String(format: "%.0f Mbps", mbps) }
        return String(format: "%.1f Mbps", mbps)
    }
}

nonisolated enum SpeedTestError: Error, Equatable, Sendable {
    case offline
    case failed(code: Int?)
    case invalidOutput

    var message: String {
        switch self {
        case .offline:
            return String(localized: "無法連上測速伺服器，請確認網路連線")
        case .failed(let code):
            if let code { return String(localized: "測速失敗（錯誤碼 \(code)）") }
            return String(localized: "測速未完成，請稍後再試")
        case .invalidOutput:
            return String(localized: "無法讀取測速結果")
        }
    }
}

nonisolated enum NetworkSpeedTestParser {
    private struct Payload: Decodable {
        let dl_throughput: Double?
        let ul_throughput: Double?
        let responsiveness: Double?
        let base_rtt: Double?
        let interface_name: String?
        let error_code: Int?
        let error_domain: String?
    }

    /// 解析 `networkQuality -c` 的 JSON 輸出；`dl_throughput` / `ul_throughput` 單位為 bits/s。
    static func parse(_ data: Data, now: Date = Date()) -> Result<SpeedTestResult, SpeedTestError> {
        guard !data.isEmpty else { return .failure(.invalidOutput) }
        // networkQuality 在少數情況下前面可能帶空白或換行；找不到 JSON 物件即判定失敗。
        let payloadData: Data
        if let start = data.firstIndex(of: UInt8(ascii: "{")), let end = data.lastIndex(of: UInt8(ascii: "}")), start <= end {
            payloadData = data[start...end]
        } else {
            return .failure(.invalidOutput)
        }
        guard let decoded = try? JSONDecoder().decode(Payload.self, from: payloadData) else {
            return .failure(.invalidOutput)
        }
        if let code = decoded.error_code, code != 0 {
            let offlineCodes: Set<Int> = [-1009, -1003, -1004, -1001, -1020]
            return .failure(offlineCodes.contains(code) ? .offline : .failed(code: code))
        }
        let dlMbps = (decoded.dl_throughput ?? 0) / 1_000_000.0
        let ulMbps = (decoded.ul_throughput ?? 0) / 1_000_000.0
        guard dlMbps > 0 || ulMbps > 0 else {
            return .failure(.invalidOutput)
        }
        let rpm = decoded.responsiveness.flatMap { $0.isFinite && $0 > 0 ? Int($0.rounded()) : nil }
        let rtt = decoded.base_rtt.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        return .success(SpeedTestResult(
            downloadMbps: max(0, dlMbps),
            uploadMbps: max(0, ulMbps),
            responsivenessRPM: rpm,
            baseRTTMs: rtt,
            interfaceName: decoded.interface_name,
            testedAt: now
        ))
    }
}

/// 手動觸發的網路測速控制器：絕不自動背景執行，結束 App 或按下停止時立刻終止子程序。
@MainActor
@Observable
final class NetworkSpeedTest {
    private static let defaultsKey = "networkSpeedTestLastResultV1"
    private static let maxRuntimeSeconds = 8

    var isRunning = false
    var lastResult: SpeedTestResult?
    var errorMessage: String?

    @ObservationIgnored private var activeProcess: Process?
    @ObservationIgnored private var activeRunID: UUID?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(SpeedTestResult.self, from: data) {
            lastResult = saved
        }
    }

    func start() {
        guard !isRunning else { return }
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/networkQuality") else {
            errorMessage = String(localized: "找不到系統測速工具 networkQuality")
            return
        }

        let runID = UUID()
        activeRunID = runID
        isRunning = true
        errorMessage = nil

        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        process.arguments = ["-c", "-M", "\(Self.maxRuntimeSeconds)"]
        process.standardOutput = stdout
        process.standardError = stderr
        activeProcess = process

        Task.detached(priority: .userInitiated) {
            do {
                try process.run()
            } catch {
                await MainActor.run {
                    self.finish(runID: runID, result: .failure(.failed(code: nil)))
                }
                return
            }
            // 先把兩個 pipe 讀完再 waitUntilExit，避免緩衝區滿造成 deadlock。
            let errReader = Task.detached(priority: .utility) { stderr.fileHandleForReading.readDataToEndOfFile() }
            let outData = stdout.fileHandleForReading.readDataToEndOfFile()
            _ = await errReader.value
            process.waitUntilExit()

            let parsed = NetworkSpeedTestParser.parse(outData)
            await MainActor.run {
                self.finish(runID: runID, result: parsed)
            }
        }
    }

    func cancel() {
        activeRunID = nil
        if let process = activeProcess, process.isRunning {
            process.terminate()
        }
        activeProcess = nil
        isRunning = false
    }

    private func finish(runID: UUID, result: Result<SpeedTestResult, SpeedTestError>) {
        // 已取消或已啟動新一輪時忽略過期回覆。
        guard activeRunID == runID else { return }
        activeRunID = nil
        activeProcess = nil
        isRunning = false
        switch result {
        case .success(let value):
            lastResult = value
            errorMessage = nil
            if let encoded = try? JSONEncoder().encode(value) {
                UserDefaults.standard.set(encoded, forKey: Self.defaultsKey)
            }
        case .failure(let error):
            errorMessage = error.message
        }
    }
}
