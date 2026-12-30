import Foundation

struct Home: Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var layout = ""
    var heading: Double?
    var isSample = false
}

enum SpotKind: String, CaseIterable {
    case door, window, room

    var title: String {
        switch self {
        case .door: return "门"
        case .window: return "窗"
        case .room: return "房间"
        }
    }

    var symbol: String {
        switch self {
        case .door: return "door.left.hand.open"
        case .window: return "window.vertical.open"
        case .room: return "sofa"
        }
    }
}

enum Sector {
    // 行优先。索引仅用于定位，和传统数序无关。
    static let names = ["西北", "北", "东北", "西", "中心", "东", "西南", "南", "东南"]

    static func title(_ index: Int?) -> String {
        guard let index, names.indices.contains(index) else { return "未定位" }
        return names[index]
    }
}

struct Spot: Identifiable, Equatable {
    var id = UUID()
    var homeID: UUID
    var kind: SpotKind = .room
    var name = ""
    var sector: Int?
    var light: Bool?
    var air: Bool?
    var path: Bool?
    var damp: Bool?
    var note = ""

    subscript(issue: Issue) -> Bool? {
        get { self[keyPath: issue.field] }
        set { self[keyPath: issue.field] = newValue }
    }

    var answered: Int { Issue.allCases.filter { self[$0] != nil }.count }
    var label: String { "\(name) · \(Sector.title(sector))" }
}

struct ActionKey: Hashable {
    let spotID: UUID
    let issue: Issue
}

enum Issue: String, CaseIterable {
    case light, air, path, damp

    var field: WritableKeyPath<Spot, Bool?> {
        switch self {
        case .light: return \.light
        case .air: return \.air
        case .path: return \.path
        case .damp: return \.damp
        }
    }

    var title: String {
        switch self {
        case .light: return "采光"
        case .air: return "通风"
        case .path: return "动线"
        case .damp: return "湿气"
        }
    }

    var symbol: String {
        switch self {
        case .light: return "sun.max"
        case .air: return "wind"
        case .path: return "figure.walk"
        case .damp: return "drop"
        }
    }

    var question: String {
        switch self {
        case .light: return "白天在这里看清常用物品需要开灯吗？"
        case .air: return "这里的通风口或可开启窗被物品挡住了吗？"
        case .path: return "日常经过这里需要绕开杂物吗？"
        case .damp: return "这里能看到水渍或凝露吗？"
        }
    }

    var observation: String {
        switch self {
        case .light: return "白天需开灯"
        case .air: return "通风口或窗受遮挡"
        case .path: return "杂物挡路"
        case .damp: return "可见水渍或凝露"
        }
    }

    var advice: String {
        switch self {
        case .light: return "移开容易挪动的遮光物，再在同一时段对比。仍看不清时补充照明。"
        case .air: return "安全移开挡住风口或窗边的物品，再检查能否正常使用。"
        case .path: return "把通道上的杂物收进固定位置，沿原路线再走一次。"
        case .damp: return "记下水渍位置和时间，次日复查。持续渗水请联系物业或专业人员。"
        }
    }
}

enum EntryError: LocalizedError {
    case invalidHeading, emptyName, missingRecord, invalidText, unavailable

    var errorDescription: String? {
        switch self {
        case .invalidHeading: return "朝向请填 0 到 360 之间的度数，最多六位小数，或留空。"
        case .emptyName: return "请输入名称。"
        case .missingRecord: return "记录已不存在，请返回列表查看。"
        case .invalidText: return "文字中有无法保存的控制字符，请删除后重试。"
        case .unavailable: return "本机资料暂时无法读取，请重试。"
        }
    }
}

enum Heading {
    static func parse(_ text: String) throws -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let number = trimmed.replacingOccurrences(of: "，", with: ".")
            .replacingOccurrences(of: ",", with: ".")
        let parts = number.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, (parts.count < 2 || parts[1].count <= 6),
              number.allSatisfy({ "0123456789.".contains($0) }),
              let degrees = Double(number), Compass.direction(degrees) != nil
        else { throw EntryError.invalidHeading }
        return degrees
    }

    static func text(_ degrees: Double?) -> String {
        guard let degrees else { return "" }
        return degrees.formatted(.number.locale(Locale(identifier: "en_US_POSIX"))
            .grouping(.never).precision(.fractionLength(0...6)))
    }

    static func summary(_ degrees: Double?) -> String {
        guard let direction = Compass.direction(degrees) else { return "朝向未填" }
        return "\(direction) · \(text(degrees))°"
    }
}
