import Foundation
import CoreGraphics
import ImageIO

/// The larger stage leaves room for the extended palm. Both shots use the
/// same foot baseline. No resizing, mirroring or joint warping per pose.
struct Character {
    static let area = CGSize(width: Take.stageHeight * CGFloat(Take.stanceWidth) / CGFloat(Take.stanceHeight),
                             height: Take.stageHeight)
    static let standingHeight: CGFloat = 537
    private let files: [Int: URL]

    init(resources: URL, originalsOnly: Bool = false) throws {
        var urls = [Int: URL]()
        let originals = Take.resources.union(Take.stanceSource)
        let allFrames = originals.union(Take.stance).union(Take.desk).union(Take.sit)
            .union(Take.thinkingFrames).union(Take.danceClip.frames).union(Take.saluteClip.frames)
            .union(Take.boxingClip.frames)
        for frame in originalsOnly ? originals : allFrames {
            let isStance = Take.isStance(frame)
            let dir = resources.appendingPathComponent(Take.folder(frame))
            let url = dir.appendingPathComponent(Take.name(frame))
            let valid: Bool = autoreleasepool {
                guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
                      let info = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any]
                else { return false }
                return info[kCGImagePropertyPixelWidth] as? Int == (isStance ? Take.stanceWidth : Take.width)
                    && info[kCGImagePropertyPixelHeight] as? Int == (isStance ? Take.stanceHeight : Take.height)
            }
            guard valid else { throw CocoaError(.fileReadCorruptFile) }
            urls[frame] = url
        }
        files = urls
    }

    // Do not pin hundreds of decompressed images while waiting for a click.
    func picture(_ frame: Int) -> CGImage? {
        guard let file = files[frame], let source = CGImageSourceCreateWithURL(file as CFURL,nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCache:false] as CFDictionary)
    }

    func draw(_ frame: Int, in rect: CGRect, on ctx: CGContext) {
        guard let image = picture(frame) else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clear(rect)
        let scale = min(rect.width/Self.area.width, rect.height/Self.area.height)
        let w = Take.isStance(frame) ? Self.area.width : CGFloat(Take.width)
        let h = Take.isStance(frame) ? Self.area.height : CGFloat(Take.height)
        ctx.interpolationQuality = .high
        ctx.draw(image, in:CGRect(x:rect.midX-w*scale/2, y:rect.midY-Self.area.height*scale/2,
                                  width:w*scale,height:h*scale))
    }
}
