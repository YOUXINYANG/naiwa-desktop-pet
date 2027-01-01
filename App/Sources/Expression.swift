enum Expression: Int, CaseIterable {
    case glance, laugh, stance, typing, thinking, dance, salute, boxing
    static let clickActions: [Expression] = [.laugh,.stance,.dance,.salute,.boxing]
    static func randomClick() -> Expression { clickActions.randomElement()! }
    var title: String {
        switch self {
        case .glance: return "侧眼发呆"
        case .laugh: return "捧腹大笑"
        case .stance: return "大笑接叶问起手式"
        case .typing: return "敲键盘"
        case .thinking: return "托腮思考"
        case .dance: return "摆臂跳舞"
        case .salute: return "敬礼摇摆"
        case .boxing: return "街头拳击"
        }
    }
}
