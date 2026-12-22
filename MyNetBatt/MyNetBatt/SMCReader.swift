import Foundation
import IOKit

// MARK: - 風扇轉速（唯讀）

nonisolated struct FanReading: Equatable, Identifiable {
    let id: Int
    let rpm: Double
}

/// 從 AppleSMC 讀風扇轉速。只送出讀取命令，不控制風扇；沒有風扇或讀不到時為空陣列。
nonisolated enum SMCReader {
    /// AppleSMC 使用者端的參數結構，欄位順序與大小（80 位元組）固定。
    private struct Parameters {
        var key: UInt32 = 0
        var version: (UInt8, UInt8, UInt8, UInt8, UInt16) = (0, 0, 0, 0, 0)
        var powerLimit: (UInt16, UInt16, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0)
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var attributes: UInt8 = 0
        var padding: (UInt8, UInt8, UInt8) = (0, 0, 0)
        var result: UInt8 = 0
        var status: UInt8 = 0
        var command: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0)
    }

    private static let readBytes: UInt8 = 5
    private static let readKeyInfo: UInt8 = 9

    /// 連線只開一次，App 執行期間重複使用；開不了時為 0。
    private static let connection: io_connect_t = {
        guard MemoryLayout<Parameters>.size == 80 else { return 0 }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return 0 }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        return IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS ? connection : 0
    }()

    private static let fanCount = Int(read("FNum", type: "ui8 ", as: UInt8.self) ?? 0)

    static func fans() -> [FanReading] {
        (0..<min(fanCount, 8)).compactMap { index in
            guard let rpm = read("F\(index)Ac", type: "flt ", as: Float.self), rpm.isFinite, rpm >= 0 else { return nil }
            return FanReading(id: index, rpm: Double(rpm))
        }
    }

    private static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    private static func call(_ input: Parameters) -> Parameters? {
        var input = input, output = Parameters()
        var size = MemoryLayout<Parameters>.stride
        guard connection != 0,
              IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<Parameters>.stride, &output, &size) == KERN_SUCCESS,
              output.result == 0 else { return nil }
        return output
    }

    private static func read<T>(_ key: String, type: String, as: T.Type) -> T? {
        var request = Parameters()
        request.key = code(key)
        request.command = readKeyInfo
        guard let info = call(request), info.dataType == code(type), Int(info.dataSize) == MemoryLayout<T>.size else { return nil }
        request.dataSize = info.dataSize
        request.command = readBytes
        guard let output = call(request) else { return nil }
        return withUnsafeBytes(of: output.bytes) { $0.loadUnaligned(as: T.self) }
    }
}
