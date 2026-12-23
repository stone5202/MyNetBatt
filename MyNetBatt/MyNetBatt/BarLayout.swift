import CoreGraphics
import Foundation

// MARK: - 選單列小工具的組合方式

/// 可以放到選單列的小工具。
nonisolated enum BarModule: String, CaseIterable, Identifiable, Sendable {
    case network, cpu, memory, disk, battery, ports
    var id: String { rawValue }
}

/// 選單列上的一個項目，裡面由左到右排著一個或多個小工具。
nonisolated struct BarGroup: Equatable, Identifiable {
    /// 用哪一個選單列項目顯示；項目的位置由系統記住，換順序時對調的是內容。
    var slot: Int
    var modules: [BarModule]
    /// 設定頁的動畫用第一個小工具辨識，不會因為內容換到別的項目就整個重畫。
    var id: BarModule { modules[0] }
}

/// 小工具要放到哪裡；編號都是移動前的。
nonisolated enum BarTarget: Equatable {
    /// 放進第幾個項目、排在第幾個前面。
    case group(Int, at: Int)
    /// 自成一個項目，排在第幾個項目前面。
    case newGroup(at: Int)
    case hidden
}

/// 選單列小工具的排列：由左到右的項目，沒列到的小工具不顯示。
nonisolated struct BarLayout: Equatable {
    private(set) var groups: [BarGroup] = []

    /// 由存檔還原：不認得或重複的小工具、空的項目略過；項目編號缺漏或重複時補上沒用到的。
    init(stored: [[String]], slots: [Int] = []) {
        var seen = Set<BarModule>()
        for (index, names) in stored.enumerated() {
            let modules = names.compactMap(BarModule.init).filter { seen.insert($0).inserted }
            guard !modules.isEmpty else { continue }
            let slot = slots.indices.contains(index) ? slots[index] : -1
            let isFree = BarModule.allCases.indices.contains(slot) && !groups.contains { $0.slot == slot }
            groups.append(BarGroup(slot: isFree ? slot : freeSlot(avoiding: slots), modules: modules))
        }
    }

    var storedGroups: [[String]] { groups.map { $0.modules.map(\.rawValue) } }
    var storedSlots: [Int] { groups.map(\.slot) }
    /// 只看排列、不看用哪個選單列項目顯示。
    var arrangement: [[BarModule]] { groups.map(\.modules) }
    var hidden: [BarModule] { BarModule.allCases.filter { groupIndex(of: $0) == nil } }

    func modules(in slot: Int) -> [BarModule] { groups.first { $0.slot == slot }?.modules ?? [] }
    func groupIndex(of module: BarModule) -> Int? { groups.firstIndex { $0.modules.contains(module) } }

    private func freeSlot(avoiding reserved: [Int] = []) -> Int {
        let free = BarModule.allCases.indices.filter { slot in !groups.contains { $0.slot == slot } }
        return free.first { !reserved.contains($0) } ?? free[0]
    }

    mutating func move(_ module: BarModule, to target: BarTarget) {
        let source = groupIndex(of: module)
        switch target {
        case .hidden:
            remove(module)
        case .group(let index, let position):
            guard groups.indices.contains(index) else { return }
            var position = max(0, min(position, groups[index].modules.count))
            if source == index, let old = groups[index].modules.firstIndex(of: module) {
                groups[index].modules.remove(at: old)
                if old < position { position -= 1 }
                groups[index].modules.insert(module, at: position)
            } else {
                let slot = groups[index].slot
                remove(module)
                if let index = groups.firstIndex(where: { $0.slot == slot }) { groups[index].modules.insert(module, at: position) }
            }
        case .newGroup(let index):
            if let source, groups[source].modules.count == 1 {
                moveGroup(source, to: index)
            } else {
                remove(module)
                groups.insert(BarGroup(slot: freeSlot(), modules: [module]), at: max(0, min(index, groups.count)))
            }
        }
    }

    /// 整個項目移到第 index 個項目前面（編號是移動前的）。
    mutating func moveGroup(_ source: Int, to index: Int) {
        guard groups.indices.contains(source) else { return }
        let group = groups.remove(at: source)
        groups.insert(group, at: max(0, min(index > source ? index - 1 : index, groups.count)))
    }

    /// 往左（-1）或往右（1）移一格：先在同一個項目裡移動，已經在邊上時移動整個項目。
    mutating func shift(_ module: BarModule, by offset: Int) {
        guard let index = groupIndex(of: module), let position = groups[index].modules.firstIndex(of: module) else { return }
        if groups[index].modules.indices.contains(position + offset) {
            groups[index].modules.swapAt(position, position + offset)
        } else if groups.indices.contains(index + offset) {
            groups.swapAt(index, index + offset)
        }
    }

    private mutating func remove(_ module: BarModule) {
        for index in groups.indices { groups[index].modules.removeAll { $0 == module } }
        groups.removeAll { $0.modules.isEmpty }
    }

    // MARK: 和實際的選單列對齊

    /// 使用者在選單列上按住 ⌘ 拖過項目後，讓這裡的順序跟著實際的左右順序（內容不變）。
    mutating func adoptOrder(slotsLeftToRight order: [Int]) {
        let rank = Self.ranks(order)
        groups = groups.enumerated().sorted { (rank[$0.element.slot] ?? .max, $0.offset) < (rank[$1.element.slot] ?? .max, $1.offset) }.map(\.element)
    }

    /// 讓第一個項目的內容顯示在最左邊的選單列項目，依此類推。
    mutating func assignSlots(leftToRight order: [Int]) {
        let rank = Self.ranks(order)
        let slots = groups.map(\.slot).enumerated().sorted { (rank[$0.element] ?? .max, $0.offset) < (rank[$1.element] ?? .max, $1.offset) }.map(\.element)
        for index in groups.indices { groups[index].slot = slots[index] }
    }

    private static func ranks(_ order: [Int]) -> [Int: Int] {
        Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: 位置判斷

    /// 拖到這個位置放開會放到哪裡。frames 是每個項目的外框與裡面各小工具的中心 x；hiddenTop 以下是「不顯示」區。
    static func target(at point: CGPoint, groups: [(frame: CGRect, centers: [CGFloat])], hiddenTop: CGFloat) -> BarTarget {
        if point.y >= hiddenTop { return .hidden }
        if let index = groups.firstIndex(where: { $0.frame.contains(point) }) {
            return .group(index, at: groups[index].centers.filter { $0 < point.x }.count)
        }
        return .newGroup(at: insertion(at: point, frames: groups.map(\.frame)))
    }

    /// 在這個位置放開會插到第幾個項目前面；項目多到換行時，先找最靠近的那一行再看左右。
    static func insertion(at point: CGPoint, frames: [CGRect]) -> Int {
        func distance(_ frame: CGRect) -> CGFloat { max(frame.minY - point.y, point.y - frame.maxY, 0) }
        guard let row = frames.min(by: { distance($0) < distance($1) }) else { return 0 }
        return frames.filter { $0.maxY <= row.minY || ($0.minY < row.maxY && $0.midX < point.x) }.count
    }

    /// 點在一個項目的哪一個小工具上；x 從項目左緣起算，落在間隔或邊緣外時取最近的。
    static func module(at x: Double, widths: [(module: BarModule, width: Double)], spacing: Double) -> BarModule? {
        var left = 0.0
        for (module, width) in widths {
            left += width + spacing
            if x < left - spacing / 2 { return module }
        }
        return widths.last?.module
    }
}
