import SwiftUI

// MARK: - 線材紀錄（連接埠頁的次頁）
/// 接過這台 Mac 的線材：可以取名字、看規格與晶片內容，以及使用紀錄。使用中的預設展開。
struct CableLogCard: View {
    @Bindable var monitor: SystemMonitor
    @State private var pendingDelete: CableRecord?
    /// 使用者改變過展開狀態的線材。
    @State private var toggled: Set<String> = []

    var body: some View {
        let inUse = Set(monitor.portInfos.filter(\.isConnected).compactMap { $0.cable?.fingerprint })
        // 使用中的排前面，其餘依最後使用時間。
        let records = monitor.cableLog.sorted {
            (inUse.contains($0.id) ? 0 : 1, $1.lastSeen) < (inUse.contains($1.id) ? 0 : 1, $0.lastSeen)
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                IconChip(symbol: "tag.fill", color: .orange, size: 24)
                Text("我的線材").font(.headline)
                Spacer()
                if !records.isEmpty {
                    Text("已記錄 \(records.count) 條").font(.caption).foregroundStyle(.secondary)
                }
            }
            if records.isEmpty {
                Text("接上有 e‑marker 晶片的線材後會自動記錄在這裡，可以幫它取名字。").foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                ForEach(records) { record in
                    row(record, inUse: inUse.contains(record.id))
                    if record.id != records.last?.id { Divider() }
                }
                Text("用晶片內容辨識線材：同型號的線會算成同一條，沒有晶片的線無法記錄。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Metrics.panelPadding)
        .cardSurface(cornerRadius: Metrics.panelRadius)
        .confirmationDialog("要刪除這條線材的紀錄嗎？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { record in
            Button("刪除", role: .destructive) { monitor.removeCable(record.id) }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("名稱與使用紀錄會一起刪除，無法復原。下次接上時會重新開始記錄。")
        }
    }

    private func row(_ record: CableRecord, inUse: Bool) -> some View {
        let isExpanded = inUse != toggled.contains(record.id)
        return VStack(alignment: .leading, spacing: 10) {
            header(record, inUse: inUse, isExpanded: isExpanded)
            if isExpanded { CableDetails(record: record).padding(.leading, 34) }
        }
        .padding(.vertical, 4)
    }

    private func header(_ record: CableRecord, inUse: Bool, isExpanded: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "cable.connector")
                .foregroundStyle(inUse ? Color.blue : Color.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    CableNameField(name: record.name) { monitor.renameCable(record.id, to: $0) }
                    if inUse {
                        Text("使用中")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Color.blue.opacity(0.14), in: Capsule())
                    }
                }
                Text(verbatim: "\(record.info.kindText) · \(record.info.speed) · \(record.info.ratingText)")
                    .font(.caption).monospacedDigit()
                Text("最後使用 \(CableDetails.dateText(record.lastSeen))（\(record.lastPort)）")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Button(isExpanded ? "收合" : "詳細資訊") { toggled.formSymmetricDifference([record.id]) }
                .buttonStyle(.link)
                .font(.callout)
            Button {
                pendingDelete = record
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .disabled(inUse)
            .help(inUse ? "使用中的線材不能刪除" : "刪除這條線材的紀錄")
            .accessibilityLabel("刪除這條線材的紀錄")
        }
    }
}

/// 一條線材的規格、晶片內容與使用紀錄。
private struct CableDetails: View {
    let record: CableRecord

    var body: some View {
        let info = record.info
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 6) {
            GridRow { label("最高速度"); Text(verbatim: info.speed) }
            GridRow {
                label("額定供電")
                if info.maxVolts == 50 { Text("\(info.ratingText)，USB‑PD 最高用到 48 V") } else { Text(verbatim: info.ratingText) }
            }
            GridRow { label("類型"); Text(info.isActive ? "主動式，線內有訊號處理元件" : "被動式，線內沒有訊號處理元件") }
            if let meters = info.estimatedMeters {
                GridRow { label("估計長度"); Text("約 \(meters) 公尺，依晶片標示的訊號延遲推算") }
            }
            if let chip = info.chip {
                GridRow {
                    label("廠商")
                    if chip.vendor == 0 { Text("晶片沒有填寫。這很常見，不代表線材有問題") } else { Text(verbatim: "\(info.vendor) (\(hex(chip.vendor)))") }
                }
                GridRow { label("產品代碼"); Text(verbatim: hex(chip.product)).textSelection(.enabled) }
                GridRow {
                    label("USB‑IF 認證編號")
                    if chip.certification == 0 { Text("晶片沒有填寫") } else { Text(verbatim: String(chip.certification)).textSelection(.enabled) }
                }
                GridRow { label("晶片規格欄位"); Text(verbatim: String(format: "0x%08X", chip.vdo)).textSelection(.enabled) }
            }
            GridRow { label("第一次使用"); Text(verbatim: Self.dateText(record.firstSeen)) }
            GridRow { label("接上次數"); Text(verbatim: "\(record.connections)") }
        }
        .font(.callout)
        .monospacedDigit()
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func label(_ title: LocalizedStringKey) -> some View { Text(title).foregroundStyle(.secondary) }
    private func hex(_ value: Int) -> String { String(format: "0x%04X", value) }

    static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits))
    }
}

/// 線材名稱欄位：按 Return 或離開欄位時才儲存。
private struct CableNameField: View {
    let name: String
    let commit: (String) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("幫這條線取名字", text: $draft)
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 260)
            .focused($focused)
            .onSubmit(save)
            .onChange(of: focused) { if !focused { save() } }
            .onChange(of: name, initial: true) { if !focused { draft = name } }
            .onDisappear(perform: save)
            .accessibilityLabel("線材名稱")
    }

    private func save() {
        let cleaned = CableLog.cleanName(draft)
        draft = cleaned
        if cleaned != name { commit(cleaned) }
    }
}
