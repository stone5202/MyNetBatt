import Combine
import SwiftUI

// MARK: - 設定頁：用滑鼠拖動，排列選單列小工具

/// 上方是模擬的選單列，一個框就是選單列上的一個項目；下方是不顯示的小工具。
/// 拖進同一個框就合併、拖到框外自成一個項目、拖到下方不顯示。右鍵選單與輔助使用動作提供同樣的操作。
struct BarArrangeView: View {
    @Bindable var monitor: SystemMonitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 各元件在這個畫面裡的位置，用來判斷拖到了哪裡。
    @State private var chipFrames: [BarModule: CGRect] = [:]
    @State private var groupFrames: [BarModule: CGRect] = [:]
    @State private var hiddenTop: CGFloat = .infinity
    /// 拖動被系統中斷時會自動清掉，不會留下浮在半空的小工具。
    @GestureState private var drag: BarDrag?

    private static let space = "barArrange"
    private static let groupSpacing: CGFloat = 14

    var body: some View {
        let layout = monitor.barLayout
        let target = drag.flatMap { effectiveTarget($0) }
        VStack(alignment: .leading, spacing: 12) {
            if monitor.barProfileTrigger != .none { profilePicker }
            FlowLayout(spacing: Self.groupSpacing, lineSpacing: 10) {
                ForEach(layout.groups) { groupView($0, highlighted: isTarget($0, target)) }
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
            .overlay {
                if layout.groups.isEmpty {
                    Text("選單列上沒有任何小工具；再次打開 MyNetBatt 可以回到這裡。").font(.callout).foregroundStyle(.secondary)
                }
            }
            hiddenArea(layout.hidden, highlighted: target == .hidden)
        }
        .overlay(alignment: .topLeading) {
            if let drag { floating(drag).position(x: drag.location.x - drag.grab.width, y: drag.location.y - drag.grab.height) }
        }
        .overlay(alignment: .topLeading) {
            // 畫在拖動中的小工具上面，才不會被蓋住。
            if let mark = target.flatMap(insertionMark) {
                Capsule().fill(monitor.accentColor).frame(width: 3, height: mark.height).position(x: mark.midX, y: mark.midY)
            }
        }
        .coordinateSpace(.named(Self.space))
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: layout.arrangement)
        .padding(.vertical, 4)
        .onAppear { monitor.barOrderCheck.send() }
    }

    // MARK: 元件

    /// 選擇要調整哪一組；選單列會先換成那一組，離開這一頁就恢復。
    private var profilePicker: some View {
        let trigger = monitor.barProfileTrigger
        return Picker("調整的排列", selection: Binding(get: { monitor.barEditSide ?? monitor.barProfileSide }, set: { monitor.barEditSide = $0 })) {
            ForEach([true, false], id: \.self) { side in
                let title = trigger.title(side: side)
                Text(verbatim: side == monitor.barProfileGate.isOn ? String(localized: "\(title)（目前）") : title).tag(side)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .onDisappear { monitor.barEditSide = nil }
    }

    private func groupView(_ group: BarGroup, highlighted: Bool) -> some View {
        let isLifted = drag.map { $0.wholeGroup && group.modules.contains($0.module) } ?? false
        return HStack(spacing: 2) {
            if group.modules.count > 1 {
                let gaugeModules = group.modules.filter(\.supportsGauge)
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
                    .frame(width: 18, height: 40).contentShape(Rectangle())
                    .pointerStyle(.grabIdle)
                    .gesture(dragGesture(group.modules[0], wholeGroup: true))
                    .contextMenu {
                        if gaugeModules.count > 1 {
                            if monitor.barGaugeConfig.uniformState(for: gaugeModules) != false {
                                Button("整組改用標準樣式") { monitor.setBarGauge(false, for: gaugeModules) }
                            }
                            if monitor.barGaugeConfig.uniformState(for: gaugeModules) != true {
                                Button("整組改用直條樣式") { monitor.setBarGauge(true, for: gaugeModules) }
                            }
                        }
                    }
                    .help("拖動整組")
                    .accessibilityHidden(true)
            }
            ForEach(group.modules) { module in
                interactive(BarChip(monitor: monitor, module: module, compact: group.modules.count > 1), module)
            }
        }
        .padding(4)
        // 和其他卡片同一種半透明底色；不透明的白底在玻璃質感下會很突兀。
        .cardSurface(cornerRadius: 10, fill: 0.12)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(monitor.accentColor, lineWidth: highlighted ? 2 : 0))
        .opacity(isLifted ? 0.3 : 1)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { groupFrames[group.id] = $0 }
    }

    private func hiddenArea(_ modules: [BarModule], highlighted: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("不顯示").font(.callout).foregroundStyle(.secondary)
            if modules.isEmpty {
                Text("把小工具拖到這裡就不會出現在選單列").font(.callout).foregroundStyle(.tertiary)
            }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(modules) { interactive(HiddenBarChip(module: $0), $0) }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(highlighted ? monitor.accentColor : Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: highlighted ? 2 : 1, dash: highlighted ? [] : [5, 4])))
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).minY } action: { hiddenTop = $0 }
    }

    /// 拖動、右鍵選單與輔助使用；顯示中與不顯示的小工具共用。
    private func interactive(_ chip: some View, _ module: BarModule) -> some View {
        chip
            .opacity(drag?.module == module && drag?.wholeGroup == false ? 0.3 : 1)
            .contentShape(Rectangle())
            .pointerStyle(.grabIdle)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { chipFrames[module] = $0 }
            .gesture(dragGesture(module, wholeGroup: false))
            .contextMenu { actions(module) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(module.title)
            .accessibilityValue(monitor.barRule(module) == .always || placement(module) == String(localized: "不顯示")
                ? placement(module) : "\(placement(module))\(String(localized: "、"))\(module.title(of: monitor.barRule(module)))")
            .accessibilityActions { actions(module) }
    }

    /// 跟著游標移動的樣子。
    private func floating(_ drag: BarDrag) -> some View {
        let group = monitor.barLayout.groupIndex(of: drag.module).map { monitor.barLayout.groups[$0].modules } ?? []
        let modules = drag.wholeGroup ? group : [drag.module]
        return HStack(spacing: 2) { ForEach(modules) { BarChip(monitor: monitor, module: $0, compact: group.count > 1) } }
            .padding(4)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(monitor.accentColor, lineWidth: 1))
            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            .fixedSize()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: 拖動

    private func dragGesture(_ module: BarModule, wholeGroup: Bool) -> some Gesture {
        func state(_ value: DragGesture.Value) -> BarDrag {
            let frame = (wholeGroup ? groupFrames : chipFrames)[module] ?? CGRect(origin: value.startLocation, size: .zero)
            return BarDrag(module: module, wholeGroup: wholeGroup, location: value.location,
                           grab: CGSize(width: value.startLocation.x - frame.midX, height: value.startLocation.y - frame.midY))
        }
        return DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .updating($drag) { value, drag, _ in drag = state(value) }
            .onEnded { value in
                let drag = state(value)
                monitor.barLayout = result(of: drag, target: target(drag))
            }
    }

    private func target(_ drag: BarDrag) -> BarTarget {
        let groups = monitor.barLayout.groups.map { group in
            (frame: groupFrames[group.id] ?? .zero, centers: group.modules.map { chipFrames[$0]?.midX ?? 0 })
        }
        if drag.wholeGroup { return .newGroup(at: BarLayout.insertion(at: drag.location, frames: groups.map(\.frame))) }
        return BarLayout.target(at: drag.location, groups: groups, hiddenTop: hiddenTop)
    }

    private func result(of drag: BarDrag, target: BarTarget) -> BarLayout {
        var layout = monitor.barLayout
        if drag.wholeGroup, case .newGroup(let index) = target, let source = layout.groupIndex(of: drag.module) {
            layout.moveGroup(source, to: index)
        } else if !drag.wholeGroup {
            layout.move(drag.module, to: target)
        }
        return layout
    }

    /// 放開後排列會改變時才提示位置。
    private func effectiveTarget(_ drag: BarDrag) -> BarTarget? {
        let target = target(drag)
        return result(of: drag, target: target).arrangement == monitor.barLayout.arrangement ? nil : target
    }

    private func isTarget(_ group: BarGroup, _ target: BarTarget?) -> Bool {
        if case .group(let index, _) = target { return monitor.barLayout.groups[index].id == group.id }
        return false
    }

    /// 插入位置的直線：在框裡是合併，在兩個框之間是自成一個項目。
    private func insertionMark(_ target: BarTarget) -> CGRect? {
        let groups = monitor.barLayout.groups
        func line(_ x: CGFloat, _ frame: CGRect, _ inset: CGFloat) -> CGRect { CGRect(x: x, y: frame.minY + inset, width: 0, height: frame.height - inset * 2) }
        switch target {
        case .hidden: return nil
        case .group(let index, let position):
            let modules = groups[index].modules
            guard let frame = groupFrames[groups[index].id] else { return nil }
            if position < modules.count { return chipFrames[modules[position]].map { line($0.minX - 1, frame, 8) } }
            return chipFrames[modules[modules.count - 1]].map { line($0.maxX + 1, frame, 8) }
        case .newGroup(let index):
            let before = index < groups.count ? groupFrames[groups[index].id] : nil, after = index > 0 ? groupFrames[groups[index - 1].id] : nil
            // 換行的地方，線畫在游標所在的那一行。
            let y = drag?.location.y ?? 0
            if let after, before.map({ abs(after.midY - y) < abs($0.midY - y) }) ?? true { return line(after.maxX + Self.groupSpacing / 2, after, 2) }
            return before.map { line($0.minX - Self.groupSpacing / 2, $0, 2) }
        }
    }

    // MARK: 右鍵選單與輔助使用

    @ViewBuilder
    private func actions(_ module: BarModule) -> some View {
        let layout = monitor.barLayout, index = layout.groupIndex(of: module)
        if let index {
            if layout.groups[index].modules.count > 1 { Button("自成一個項目") { monitor.barLayout.move(module, to: .newGroup(at: index + 1)) } }
        } else {
            Button("顯示") { monitor.barLayout.move(module, to: .newGroup(at: 0)) }
        }
        ForEach(Array(layout.groups.enumerated()).filter { $0.offset != index }, id: \.element.id) { other in
            Button("和「\(names(other.element.modules))」合併") { monitor.barLayout.move(module, to: .group(other.offset, at: other.element.modules.count)) }
        }
        if index != nil {
            Button("往左移") { monitor.barLayout.shift(module, by: -1) }
            Button("往右移") { monitor.barLayout.shift(module, by: 1) }
            Button("不顯示") { monitor.barLayout.move(module, to: .hidden) }
        }
        if let index {
            let gaugeModules = layout.groups[index].modules.filter(\.supportsGauge)
            if module.supportsGauge || gaugeModules.count > 1 {
                Divider()
                if module.supportsGauge {
                    Button(monitor.isBarGauge(module) ? "改用標準樣式" : "改用直條樣式") {
                        monitor.setBarGauge(!monitor.isBarGauge(module), for: module)
                    }
                }
                if gaugeModules.count > 1 {
                    if monitor.barGaugeConfig.uniformState(for: gaugeModules) != false {
                        Button("整組改用標準樣式") { monitor.setBarGauge(false, for: gaugeModules) }
                    }
                    if monitor.barGaugeConfig.uniformState(for: gaugeModules) != true {
                        Button("整組改用直條樣式") { monitor.setBarGauge(true, for: gaugeModules) }
                    }
                }
            }
        }
    }

    private func placement(_ module: BarModule) -> String {
        guard let index = monitor.barLayout.groupIndex(of: module) else { return String(localized: "不顯示") }
        let others = monitor.barLayout.groups[index].modules.filter { $0 != module }
        return others.isEmpty ? String(localized: "單獨顯示") : String(localized: "和「\(names(others))」合併")
    }

    private func names(_ modules: [BarModule]) -> String { modules.map(\.title).joined(separator: String(localized: "、")) }
}

private struct BarDrag: Equatable {
    /// 拖動的小工具；拖動整組時是那一組的第一個。
    let module: BarModule
    let wholeGroup: Bool
    let location: CGPoint
    /// 按下時游標離元件中心多遠，拖動時保持同樣的距離。
    let grab: CGSize
}

/// 選單列上的樣子加上名稱。
private struct BarChip: View {
    @Bindable var monitor: SystemMonitor
    let module: BarModule
    let compact: Bool

    var body: some View {
        let rule = monitor.barRule(module)
        VStack(spacing: 2) {
            BarWidgetView(monitor: monitor, module: module, compact: compact)
            HStack(spacing: 2) {
                // 不是一律顯示的小工具加上記號，才看得出選單列上為什麼沒有它。
                if rule != .always { Image(systemName: rule == .collapsed ? "chevron.left" : "eye").font(.system(size: 8, weight: .semibold)) }
                Text(verbatim: module.title).font(.system(size: 10)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 5).padding(.vertical, 3)
        .frame(minWidth: 40)
    }
}

private struct HiddenBarChip: View {
    let module: BarModule

    var body: some View {
        HStack(spacing: 6) {
            IconChip(symbol: module.symbol, color: module.color, size: 18)
            Text(verbatim: module.title).font(.callout).lineLimit(1).fixedSize()
        }
        .padding(.leading, 5).padding(.trailing, 9).padding(.vertical, 4)
        .cardSurface(cornerRadius: 8, fill: 0.12)
    }
}
