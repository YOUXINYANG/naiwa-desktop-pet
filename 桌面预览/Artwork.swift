import AppKit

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

// The left column of the approved sheet has the same foot baseline in both rows.
// Use a single viewport so switching pictures doesn't shift the feet.
struct Artwork {
    private let sheet: CGImage
    static let area = CGSize(width: 296, height: 504)
    static let figureHeight: CGFloat = 489

    init(url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == 1536, image.height == 1024 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        sheet = image
    }

    func draw(_ face: Expression, in rect: CGRect, on ctx: CGContext) {
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.translateBy(x: rect.midX, y: rect.midY)
        let scale = min(rect.width / Self.area.width, rect.height / Self.area.height)
        ctx.scaleBy(x: scale, y: scale)
        ctx.interpolationQuality = .high
        let y: CGFloat = face == .glance ? 764 : 252
        ctx.draw(sheet, in: CGRect(x: -280, y: -y, width: 1536, height: 1024))
        ctx.restoreGState()
    }
}
