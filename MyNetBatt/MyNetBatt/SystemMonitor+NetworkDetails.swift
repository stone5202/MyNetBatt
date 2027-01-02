import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

extension SystemMonitor {
    func fetchNetworkDetails(forcePublicIP: Bool = false) {
        fetchWiFiInfo()
        runExclusive("networkDetails") {
            var interface = "--"
            var gateway = "--"
            var localIP = "--"

            let route = self.runCommand("/sbin/route", ["-n", "get", "default"])
            if let value = self.extract(pattern: #"(?m)^\s*interface:\s*([^\s]+)"#, from: route), !value.isEmpty {
                interface = value
            }
            if let value = self.extract(pattern: #"(?m)^\s*gateway:\s*([^\s]+)"#, from: route), !value.isEmpty {
                gateway = value
            }

            if interface == "--" || gateway == "--" {
                let routingTable = self.runCommand("/usr/sbin/netstat", ["-rn", "-f", "inet"])
                for line in routingTable.components(separatedBy: .newlines) {
                    let cols = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    guard cols.count >= 4, cols.first == "default" else { continue }
                    if gateway == "--", cols.count > 1 { gateway = cols[1] }
                    if interface == "--", let candidate = cols.last, candidate.hasPrefix("en") || candidate.hasPrefix("bridge") || candidate.hasPrefix("utun") {
                        interface = candidate
                    }
                    break
                }
            }

            let allInterfaces = self.runCommand("/sbin/ifconfig", ["-l"])
                .split(whereSeparator: { $0.isWhitespace })
                .map(String.init)
            var candidates: [String] = []
            if interface != "--" { candidates.append(interface) }
            candidates.append(contentsOf: allInterfaces.filter { !candidates.contains($0) && $0 != "lo0" })

            for candidate in candidates {
                let ip = self.runCommand("/usr/sbin/ipconfig", ["getifaddr", candidate])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !ip.isEmpty, ip != "127.0.0.1" {
                    localIP = ip
                    if interface == "--" { interface = candidate }
                    break
                }
            }

            if localIP == "--", interface != "--" {
                let ifconfig = self.runCommand("/sbin/ifconfig", [interface])
                if let ip = self.extract(pattern: #"(?m)^\s*inet\s+(\d+\.\d+\.\d+\.\d+)"#, from: ifconfig), ip != "127.0.0.1" {
                    localIP = ip
                }
            }

            if gateway == "--" {
                let routingTable = self.runCommand("/usr/sbin/netstat", ["-rn", "-f", "inet"])
                for line in routingTable.components(separatedBy: .newlines) {
                    let cols = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    if cols.count > 1, cols.first == "default" {
                        gateway = cols[1]
                        break
                    }
                }
            }

            let dnsOutput = self.runCommand("/usr/sbin/scutil", ["--dns"])
            var dnsServers: [String] = []
            if let regex = try? NSRegularExpression(pattern: #"nameserver\[[0-9]+\]\s*:\s*([^\s]+)"#, options: []) {
                let ns = dnsOutput as NSString
                for match in regex.matches(in: dnsOutput, range: NSRange(location: 0, length: ns.length)) {
                    if match.numberOfRanges > 1 {
                        let value = ns.substring(with: match.range(at: 1))
                        if !dnsServers.contains(value) { dnsServers.append(value) }
                        if dnsServers.count >= 3 { break }
                    }
                }
            }
            let dns = dnsServers.isEmpty ? "--" : dnsServers.joined(separator: ", ")

            // 公網 IP 需要對外連線，只在網路環境改變、手動刷新或快取過期時才重新查詢
            // （成功的結果保留 10 分鐘，失敗則 2 分鐘後重試）。
            let networkKey = [interface, localIP, gateway].joined(separator: "|")
            let (cachedPublicIP, shouldQueryPublicIP) = await MainActor.run { () -> (String, Bool) in
                let cached = self.networkPublicIP
                let hasValidCache = cached != "--" && cached != String(localized: "無法取得")
                let maxAge: TimeInterval = hasValidCache ? 600 : 120
                let expired = self.lastPublicIPCheck.map { Date().timeIntervalSince($0) >= maxAge } ?? true
                return (cached, forcePublicIP || networkKey != self.lastPublicIPNetworkKey || expired)
            }

            var publicIP = String(localized: "無法取得")
            if localIP != "--" {
                if shouldQueryPublicIP {
                    let publicIPRaw = self.runCommand("/usr/bin/curl", ["-fsS", "--max-time", "2", "https://api.ipify.org"])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !publicIPRaw.isEmpty { publicIP = publicIPRaw }
                    await MainActor.run {
                        self.lastPublicIPCheck = Date()
                        self.lastPublicIPNetworkKey = networkKey
                    }
                } else {
                    publicIP = cachedPublicIP
                }
            }

            let fInterface = interface
            let fGateway = gateway
            let fLocalIP = localIP
            let fDNS = dns
            let fPublicIP = publicIP
            await MainActor.run {
                self.assignIfChanged(\.networkInterfaceName, fInterface)
                #if DEBUG
                // 截圖模式（只有 Debug 版）：README 截圖用示範位址，不露出真實的網路資訊。
                let demo = ScreenshotMode.isOn
                self.assignIfChanged(\.networkGateway, demo ? "192.168.1.1" : fGateway)
                self.assignIfChanged(\.networkLocalIP, demo ? "192.168.1.20" : fLocalIP)
                self.assignIfChanged(\.networkDNS, demo ? "192.168.1.1" : fDNS)
                self.assignIfChanged(\.networkPublicIP, demo ? "203.0.113.24" : fPublicIP)
                #else
                self.assignIfChanged(\.networkGateway, fGateway)
                self.assignIfChanged(\.networkLocalIP, fLocalIP)
                self.assignIfChanged(\.networkDNS, fDNS)
                self.assignIfChanged(\.networkPublicIP, fPublicIP)
                #endif
                self.updateNetworkConnectionStatus()
            }
        }
    }

    /// 整合本機 IP、NWPath 與 Captive 狀態，即時更新網路副標文案。
    func updateNetworkConnectionStatus() {
        let hasLocalIP = networkLocalIP != "--" && !networkLocalIP.isEmpty
        let status = NetworkConnectionStatus.resolve(
            hasLocalIP: hasLocalIP,
            link: networkLink,
            wifiPoweredOn: wifiPoweredOn,
            captive: captiveConnectivity
        )
        assignIfChanged(\.networkConnectionStatus, status)
        assignIfChanged(\.networkDetailStatus, status.title)
    }

}
