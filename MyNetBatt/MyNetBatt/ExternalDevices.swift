import Foundation

// MARK: - 外接設備清單的解讀（system_profiler 的 JSON；不執行指令，方便測試）
nonisolated enum ExternalDevices {
    static let dataTypes = ["SPThunderboltDataType", "SPUSBHostDataType", "SPUSBDataType"]

    /// macOS 26 起 USB 裝置改列在 SPUSBHostDataType，舊的 SPUSBDataType 是空的；新的沒有資料時才看舊的。
    static func parse(_ data: Data) -> [ThunderboltDeviceInfo] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let thunderbolt = devices(in: root["SPThunderboltDataType"], connection: "Thunderbolt / USB4")
        let host = devices(in: root["SPUSBHostDataType"], connection: "USB-C / USB")
        let usb = host.isEmpty ? devices(in: root["SPUSBDataType"], connection: "USB-C / USB") : host

        var seen = Set<String>()
        return (thunderbolt + usb).filter { seen.insert($0.id).inserted }
    }

    private static func devices(in section: Any?, connection: String) -> [ThunderboltDeviceInfo] {
        var result: [ThunderboltDeviceInfo] = []

        func string(_ dict: [String: Any], _ keys: [String]) -> String {
            for key in keys {
                if let value = dict[key] as? String, !value.isEmpty, value != "Not Provided" { return value }
                if let value = dict[key] as? NSNumber { return value.stringValue }
            }
            return ""
        }

        /// USB 裝置直接回報速度；Thunderbolt 裝置看它往 Mac 那一端的連接埠。
        func speed(_ item: [String: Any]) -> String {
            let upstream = item.first { $0.key.hasPrefix("receptacle_upstream") }?.value as? [String: Any]
            let text = string(item, ["USBDeviceKeyLinkSpeed"]) + string(upstream ?? [:], ["current_speed_key"])
            guard let match = text.firstMatch(of: #/([0-9.]+) ?([MG])b/s/#) else { return "" }
            return "\(match.1) \(match.2)bps"
        }

        func collect(_ object: Any) {
            if let array = object as? [Any] { array.forEach(collect); return }
            guard let dict = object as? [String: Any] else { return }
            // 裝置後面接著它底下的裝置（集線器）。
            for case let item as [String: Any] in dict["_items"] as? [Any] ?? [] {
                let name = string(item, ["_name", "device_name_key", "device_name"])
                let vendor = string(item, ["USBDeviceKeyVendorName", "vendor_name_key", "vendor_name", "manufacturer", "manufacturer_name"])
                let uid = string(item, ["switch_uid_key", "uid", "device_uid", "USBDeviceKeySerialNumber", "serial_num", "serial_num_key"])
                let lower = name.lowercased()
                // 控制器、匯流排與 Mac 內建的裝置不算外接設備。
                let ignored = name.isEmpty || lower.contains("host controller") || lower.contains("usb3.1 bus") || lower.contains("usb 3.1 bus")
                    || lower.contains("appleusb") || item["USBKeyHardwareType"] as? String == "Built-in"
                if !ignored {
                    // 沒有序號時以插在哪裡區分，兩個同型號的裝置才不會被當成同一個。
                    let identity = uid.isEmpty ? string(item, ["USBKeyLocationID", "location_id"]) : uid
                    result.append(ThunderboltDeviceInfo(
                        id: [name, identity, vendor].joined(separator: "|"),
                        name: name, vendor: vendor.isEmpty ? String(localized: "未知廠商") : vendor, uid: uid,
                        firmware: string(item, ["switch_version_key", "firmware_version", "firmware_version_key"]), connection: connection,
                        speed: speed(item), power: string(item, ["USBDeviceKeyPowerAllocation"]).components(separatedBy: " (")[0]
                    ))
                }
                collect(item)
            }
            // 其他巢狀欄位依鍵名排序走訪，每次的順序才會相同。
            for key in dict.keys.sorted() where key != "_items" { collect(dict[key]!) }
        }
        if let section { collect(section) }
        return result
    }
}
