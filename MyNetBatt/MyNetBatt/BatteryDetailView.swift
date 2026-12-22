import SwiftUI
import Network
import Foundation
import Combine
import Charts
import ServiceManagement
import Darwin

// MARK: - 電池詳細視窗
struct BatteryDetailView: View {
    @Bindable var monitor: SystemMonitor
    @ObservedObject private var helper = PrivilegedHelperManager.shared

    var body: some View {
        PageScroll {
            PageHeader(title: "電池", subtitle: String(localized: "健康度 \(monitor.batHealth) · 循環 \(monitor.batCycle) 次"), symbol: MainTab.battery.symbol, color: MainTab.battery.color) {
                lowPowerControl
            }

            HStack(spacing: 20) {
                if monitor.isLowBatteryWarning {
                    Image(systemName: monitor.batteryIcon)
                        .resizable().scaledToFit().frame(height: 50)
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(.red)
                } else if monitor.isPluggedIn {
                    Image(systemName: monitor.batteryIcon)
                        .resizable().scaledToFit().frame(height: 50)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.primary, .primary, monitor.batteryColor)
                } else {
                    Image(systemName: monitor.batteryIcon)
                        .resizable().scaledToFit().frame(height: 50)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(monitor.batteryColor, .primary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(monitor.batPct)%")
                        .font(.system(size: 40, weight: .bold).monospacedDigit())
                        .foregroundStyle(monitor.isLowBatteryWarning ? Color.red : Color.primary)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: monitor.batPct)
                    Text(monitor.batteryPowerSource).font(.title3).foregroundColor(.secondary)
                }
                Spacer()
                lowBatteryWarningControl
            }
            .padding(18)
            .cardSurface(cornerRadius: Metrics.panelRadius)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                InfoBox(title: String(localized: "供電來源"), value: monitor.batSourceType, icon: "powerplug.fill", color: .green)
                InfoBox(title: monitor.batteryTimeCaption, value: monitor.batTimeRemain, icon: "hourglass", color: .blue)
                InfoBox(title: String(localized: "健康度"), value: monitor.batHealth, icon: "heart.fill", color: .red)
                InfoBox(title: String(localized: "循環次數"), value: monitor.batCycle, icon: "arrow.3.trianglepath", color: .purple)
                InfoBox(title: String(localized: "電池溫度"), value: monitor.batTempDisplay, icon: "thermometer.medium", color: .orange)
                InfoBox(title: monitor.batteryPowerTitle, value: monitor.batWatts, icon: "bolt.fill", color: .yellow)
                if monitor.isPluggedIn {
                    InfoBox(title: String(localized: "充電器"), value: monitor.adapterRating, icon: "powerplug.portrait.fill", color: .teal)
                    InfoBox(title: String(localized: "輸入功率"), value: monitor.powerInText, icon: "arrow.down.to.line", color: .mint)
                    InfoBox(title: String(localized: "系統耗電"), value: monitor.systemLoadText, icon: "cpu", color: .indigo)
                }
            }

            if monitor.isPluggedIn, !monitor.adapterDetailText.isEmpty {
                Label(monitor.adapterDetailText, systemImage: "powerplug")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            
            if monitor.isPluggedIn { ChargerCableCard(monitor: monitor) }

            if !monitor.chargeSessionText.isEmpty {
                Label(monitor.chargeSessionText, systemImage: "bolt.badge.clock")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if let error = helper.lastError, !error.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Spacer()
                    if helper.needsRepair {
                        Button("修復 Helper") {
                            helper.repairHelper()
                        }
                        .controlSize(.small)
                        .disabled(helper.isBusy)
                    }
                }
                .padding(10)
                .background(Color.orange.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            
            Panel(title: "電量變化趨勢", symbol: "chart.bar.fill", color: .green) {
                BatteryHistoryChart(history: monitor.batteryHistory, height: 150)
            }

            Panel(title: "充電功率走勢", symbol: "bolt.fill", color: .blue) {
                PowerHistoryChart(history: monitor.powerHistory)
            }

            Panel(title: "睡眠耗電", symbol: "moon.zzz.fill", color: .indigo) {
                SleepLogSection(log: monitor.sleepLog)
            }

            Panel(title: "電池健康紀錄", symbol: "heart.fill", color: .red) {
                BatteryHealthLogSection(monitor: monitor)
            }
        }
        .onAppear { monitor.setBatteryDetailVisible(true, source: "mainWindow") }
        .onDisappear { monitor.setBatteryDetailVisible(false, source: "mainWindow") }
        .task {
            helper.refreshRegistrationState()
            helper.refreshLowPowerMode()
        }
    }

    @ViewBuilder
    private var lowPowerControl: some View {
        HStack(spacing: 10) {
            Image(systemName: helper.isLowPowerModeEnabled ? "leaf.fill" : "leaf")
                .foregroundStyle(helper.isLowPowerModeEnabled ? Color.green : Color.secondary)

            VStack(alignment: .trailing, spacing: 1) {
                Text("低耗電模式")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(helper.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Toggle("低耗電模式", isOn: Binding(
                get: { helper.isLowPowerModeEnabled },
                set: { helper.setLowPowerMode($0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .tint(.green)
            .disabled(helper.isBusy)

            if helper.isBusy {
                ProgressView().controlSize(.small)
            }

            if helper.hasLegacyInstall {
                Button("更新 Helper") {
                    helper.registerHelper()
                }
                .controlSize(.small)
                .disabled(helper.isBusy)
                .help("移除舊版安裝方式並改由系統管理 Helper（需輸入一次管理員密碼）")
            } else if helper.registrationState == .notRegistered {
                Button("啟用 Helper") {
                    helper.registerHelper()
                }
                .controlSize(.small)
                .disabled(helper.isBusy)
            } else if helper.registrationState == .requiresApproval {
                Button("開啟系統設定") {
                    helper.openApprovalSettings()
                }
                .controlSize(.small)
            } else if helper.registrationState == .notFound || helper.needsRepair {
                Button("修復 Helper") {
                    helper.repairHelper()
                }
                .controlSize(.small)
                .disabled(helper.isBusy)
            }
        }
        .help("使用受簽章的 Privileged Helper 透過 pmset 控制 macOS 低耗電模式")
    }

    private var lowBatteryWarningControl: some View {
        Stepper(
            value: $monitor.lowBatteryThreshold,
            in: 5...50,
            step: 5
        ) {
            HStack(spacing: 10) {
                Image(systemName: "battery.25")
                    .font(.title2)
                    .foregroundStyle(.red)
                Text("圖示變紅的電量")
                    .font(.headline)
                Text("\(monitor.lowBatteryThreshold)%")
                    .font(.title3.bold())
                    .monospacedDigit()
                    .frame(minWidth: 42, alignment: .trailing)
            }
        }
        .fixedSize()
        .controlSize(.regular)
        .padding(.horizontal, 14)
        .frame(height: 50)
    }
}

/// 每次使用電池睡眠的期間、電量變化與平均每小時耗電，最新的在最上面。
struct SleepLogSection: View {
    let log: [SleepRecord]
    @State private var showsAllRows = false
    private static let collapsedRows = 5

    var body: some View {
        if let average = SleepLog.averagePerHour(log) {
            let rows = Array(log.reversed())
            let visible = showsAllRows ? rows : Array(rows.prefix(Self.collapsedRows))
            let averageText = String(format: "%.1f", average)
            VStack(alignment: .leading, spacing: 8) {
                Text("已記錄 \(log.count) 次 · 平均每小時 \(averageText)%")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                VStack(spacing: 0) {
                    ForEach(visible) { record in
                        let rate = String(format: "%.1f", record.dropPerHour)
                        HStack {
                            Text(verbatim: Self.period(record))
                            Spacer()
                            Text(SystemMonitor.durationText(minutes: record.minutes))
                                .foregroundStyle(.secondary)
                                .frame(width: 110, alignment: .trailing)
                            Text(verbatim: "\(record.fromLevel)% → \(record.toLevel)%")
                                .frame(width: 110, alignment: .trailing)
                            Label("每小時 \(rate)%", systemImage: record.isHigh ? "exclamationmark.triangle.fill" : "moon.zzz")
                                .foregroundStyle(record.isHigh ? Color.orange : Color.primary)
                                .frame(width: 130, alignment: .trailing)
                        }
                        .font(.callout)
                        .monospacedDigit()
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .accessibilityElement(children: .combine)
                        if record.id != visible.last?.id { Divider() }
                    }
                }
                .cardSurface(cornerRadius: 10)

                if rows.count > Self.collapsedRows {
                    Button(showsAllRows ? "只顯示最近 \(Self.collapsedRows) 次" : "顯示全部 \(rows.count) 次") { showsAllRows.toggle() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }
        } else {
            Text("使用電池睡眠超過 10 分鐘，喚醒後會記錄這段時間的耗電；睡眠前後有接電源的不記錄。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// 例如「12/22 01:10 – 08:05」；跨日時兩邊都寫日期。
    private static func period(_ record: SleepRecord) -> String {
        let end = Calendar.current.isDate(record.start, inSameDayAs: record.end)
            ? SystemMonitor.clockFormatter.string(from: record.end) : dayTimeFormatter.string(from: record.end)
        return "\(dayTimeFormatter.string(from: record.start)) – \(end)"
    }

    private static let dayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "M/d HH:mm"
        return formatter
    }()
}

/// 每天一筆的健康度與循環次數；累積兩天以上才畫趨勢圖。
struct BatteryHealthLogSection: View {
    @Bindable var monitor: SystemMonitor
    /// 要看的天數；0 代表全部。
    @State private var rangeDays = 90
    @State private var showsAllRows = false

    private struct Point: Identifiable {
        let id: String
        let date: Date
        let health: Int
        let cycles: Int
        /// 與前一筆紀錄相比的變化。
        var healthChange = 0
        var cycleChange = 0
    }

    private static let collapsedRows = 7

    private var points: [Point] {
        var result: [Point] = []
        for entry in monitor.batteryHealthLog {
            guard let date = SystemMonitor.dayKeyFormatter.date(from: entry.day) else { continue }
            var point = Point(id: entry.day, date: date, health: entry.health, cycles: entry.cycles)
            if let previous = result.last {
                point.healthChange = entry.health - previous.health
                point.cycleChange = entry.cycles - previous.cycles
            }
            result.append(point)
        }
        guard rangeDays > 0, let cutoff = Calendar.current.date(byAdding: .day, value: -rangeDays, to: Date()) else { return result }
        return result.filter { $0.date >= cutoff }
    }

    var body: some View {
        let total = monitor.batteryHealthLog.count
        let points = points
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Picker("範圍", selection: $rangeDays) {
                    Text("30 天").tag(30)
                    Text("90 天").tag(90)
                    Text("1 年").tag(365)
                    Text("全部").tag(0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 320)
                Spacer()
                Text("已記錄 \(total) 天").font(.caption).foregroundStyle(.secondary)
            }

            if let first = points.first, let last = points.last, points.count >= 2 {
                Text("\(first.id)：\(first.health)%、\(first.cycles) 次循環 → 目前 \(last.health)%、\(last.cycles) 次循環")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                let lowest = points.map(\.health).min() ?? 100
                Chart(points) { point in
                    LineMark(x: .value("日期", point.date), y: .value("健康度", point.health))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("日期", point.date), y: .value("健康度", point.health))
                        .symbolSize(points.count > 60 ? 0 : 18)
                }
                .foregroundStyle(.red)
                .chartYScale(domain: max(0, min(lowest - 5, 80))...100)
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        if let v = value.as(Int.self) { AxisValueLabel("\(v)%") }
                    }
                }
                .chartXAxis {
                    // 一天一筆，刻度以「天」為單位，最多約 6 個。
                    let spanDays = max(1, Int(last.date.timeIntervalSince(first.date) / 86400))
                    AxisMarks(values: .stride(by: .day, count: max(1, spanDays / 5))) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    }
                }
                .frame(height: 120)
            } else {
                Text("每天會記錄一筆健康度與循環次數，累積兩天以上後顯示趨勢。")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if !points.isEmpty {
                let rows = Array(points.reversed())
                let visible = showsAllRows ? rows : Array(rows.prefix(Self.collapsedRows))
                VStack(spacing: 0) {
                    ForEach(visible) { point in
                        HStack {
                            Text(point.id).monospacedDigit()
                            Spacer()
                            Label("\(point.health)%\(Self.changeText(point.healthChange, unit: "%"))", systemImage: "heart.fill")
                                .foregroundStyle(point.healthChange < 0 ? Color.orange : Color.primary)
                                .frame(width: 120, alignment: .leading)
                            Label("\(point.cycles) 次\(Self.changeText(point.cycleChange, unit: ""))", systemImage: "arrow.3.trianglepath")
                                .frame(width: 120, alignment: .leading)
                        }
                        .font(.callout)
                        .monospacedDigit()
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        if point.id != visible.last?.id { Divider() }
                    }
                }
                .cardSurface(cornerRadius: 10)

                if rows.count > Self.collapsedRows {
                    Button(showsAllRows ? "只顯示最近 \(Self.collapsedRows) 天" : "顯示全部 \(rows.count) 天") { showsAllRows.toggle() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
            }
        }
    }

    /// 與前一筆相同時不顯示；有變化時顯示成「（−1%）」。
    private static func changeText(_ change: Int, unit: String) -> String {
        guard change != 0 else { return "" }
        let sign = change > 0 ? "+" : "−"
        return String(localized: "（\(sign)\(abs(change))\(unit)）")
    }
}

/// 接著電源時「為什麼有／沒有在充電」。
struct ChargeStateBanner: View {
    let state: ChargeState
    let chargerWatts: Int

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: state.symbol).foregroundStyle(state.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.title).font(.callout.weight(.semibold))
                Text(state.detail(chargerWatts: chargerWatts)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(state.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

extension ChargeState {
    var symbol: String {
        switch self {
        case .charging: "bolt.circle.fill"
        case .full: "checkmark.circle.fill"
        case .onHold: "pause.circle.fill"
        case .drainingOnCharger: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .charging, .full: .green
        case .onHold: .blue
        case .drainingOnCharger: .orange
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .charging: "正在充電"
        case .full: "電池已充滿，未充電"
        case .onHold: "充電暫停"
        case .drainingOnCharger: "接著充電器，電池仍在放電"
        }
    }

    func detail(chargerWatts: Int) -> LocalizedStringKey {
        switch self {
        case .charging: "充電器正在為電池充電。"
        case .full: chargerWatts > 0 ? "Mac 直接使用充電器的電力，需要時最高可取用 \(chargerWatts) W。" : "Mac 直接使用充電器的電力。"
        case .onHold: "充電器與線材都正常。macOS 暫停了充電，通常是已到「充電上限」，或「最佳化電池充電」正在延後充到 100%；Mac 仍使用充電器的電力。"
        case .drainingOnCharger: "充電器目前提供的電力不夠系統使用，或沒有實際供電。改用瓦數更高的充電器，或檢查線材與插頭。"
        }
    }
}

/// 接上電源時顯示：充電器與線材誰是瓶頸的結論、充電器的各組檔位，以及線材額定規格。
struct ChargerCableCard: View {
    @Bindable var monitor: SystemMonitor

    var body: some View {
        if let verdict = monitor.chargingVerdict {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    IconChip(symbol: "powerplug.fill", color: .teal, size: 24)
                    Text("充電器與線材").font(.headline)
                }

                if let state = monitor.chargeState { ChargeStateBanner(state: state, chargerWatts: monitor.chargerMaxWatts) }

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: verdict.limited ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(verdict.limited ? Color.orange : Color.green)
                    Text(verdict.text).font(.callout).fixedSize(horizontal: false, vertical: true)
                }

                if let supply = monitor.activeSupply, !supply.pdos.isEmpty {
                    PDProfilesView(supply: supply, monitor: monitor)
                } else if !monitor.chargerProfiles.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("充電器檔位").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(monitor.chargerProfiles) { profile in
                                VStack(spacing: 2) {
                                    Text(Self.trim(profile.volts) + " V").font(.system(size: 14, weight: .semibold, design: .rounded))
                                    Text("\(Self.trim(profile.amps)) A · \(Self.trim(profile.watts)) W").font(.caption2)
                                        .foregroundStyle(profile.isActive ? monitor.accentContrastColor.opacity(0.85) : Color.secondary)
                                }
                                .monospacedDigit()
                                .foregroundStyle(profile.isActive ? monitor.accentContrastColor : Color.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(profile.isActive ? monitor.accentColor : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .help(profile.isActive ? "目前使用的檔位" : "")
                                .accessibilityLabel("\(Self.trim(profile.volts)) 伏特 \(Self.trim(profile.amps)) 安培\(profile.isActive ? "，目前使用" : "")")
                            }
                        }
                    }
                }

                if let cable = monitor.poweringPort?.cable {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("線材").font(.caption).foregroundStyle(.secondary)
                        Text("額定 \(cable.ratingText) · \(cable.speed)")
                            .font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
                    }
                }

                if let status = monitor.chargePathResistance {
                    ChargePathResistanceView(status: status, fullAmps: monitor.activeSupply?.contract?.amps)
                }
            }
            .padding(Metrics.panelPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(cornerRadius: Metrics.panelRadius)
        }
    }

    /// 整數不帶小數點，其餘保留到小數兩位（例如 5、2.25）。
    private static func trim(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value).replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
    }
}

/// 充電器宣告的完整 USB‑PD 檔位（含 PPS／EPR），標出 Mac 實際協商的那一個。
struct PDProfilesView: View {
    let supply: PortPower
    @Bindable var monitor: SystemMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("充電器檔位").font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(supply.pdos) { pdo in
                    let active = supply.contract?.position == pdo.position
                    VStack(spacing: 2) {
                        Text(pdo.voltageText).font(.system(size: 13, weight: .semibold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(pdo.limitText).font(.caption2)
                            .foregroundStyle(active ? monitor.accentContrastColor.opacity(0.85) : Color.secondary)
                    }
                    .monospacedDigit()
                    .foregroundStyle(active ? monitor.accentContrastColor : Color.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(active ? monitor.accentColor : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .help(active ? String(localized: "目前使用的檔位") : "")
                    .accessibilityLabel("\(pdo.voltageText) \(pdo.limitText)\(active ? String(localized: "，目前使用") : "")")
                }
            }
            if let contract = supply.contract {
                HStack(spacing: 6) {
                    Text("目前協商").foregroundStyle(.secondary)
                    Text(contract.text).fontWeight(.semibold).monospacedDigit()
                }
                .font(.caption)
                // 充滿或暫停充電時不提醒：這時沒有在充電，說「充電可能變慢」會和上方的狀態矛盾。
                if contract.capabilityMismatch, monitor.chargeState == .charging || monitor.chargeState == .drainingOnCharger {
                    Label("Mac 需要的電力超過充電器這個檔位能給的，充電可能變慢。", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// 充電路徑電阻（線材＋接頭＋充電器輸出）的估算結果或收集進度。
struct ChargePathResistanceView: View {
    let status: ResistanceSampler.Status
    /// 協商的最大電流（A）；用來說明滿載時路徑上損失多少功率。
    let fullAmps: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("充電路徑電阻（估算）").font(.caption).foregroundStyle(.secondary)
            switch status {
            case .ready(let estimate):
                let mohm = Int(estimate.milliohms.rounded())
                Text("約 \(mohm) mΩ").font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
                let r2 = String(format: "%.2f", estimate.rSquared)
                Group {
                    if let amps = fullAmps, amps > 0.1 {
                        let loss = String(format: "%.1f", amps * amps * estimate.milliohms / 1000)
                        let a = PDObject.num(amps)
                        Text("以協商的 \(a) A 滿載時，路徑上約損失 \(loss) W。依 \(estimate.samples) 筆負載變化估算（擬合度 \(r2)），包含線材、兩端接頭與充電器；同一個充電器換線比較才有意義。")
                    } else {
                        Text("依 \(estimate.samples) 筆負載變化估算（擬合度 \(r2)），包含線材、兩端接頭與充電器；同一個充電器換線比較才有意義。")
                    }
                }
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            case .collecting(let samples, let span):
                let spanText = String(format: "%.1f", span)
                Text("收集中：已記錄 \(samples) 筆，電流變化 \(spanText) A。系統約每分鐘更新一次電壓與電流，需要至少 5 筆、電流變化 1 A 以上（例如先閒置再跑重度工作）。")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            case .unreliable:
                Text("電壓和電流的變化不一致（充電器可能在調整電壓），暫時無法估算。")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
