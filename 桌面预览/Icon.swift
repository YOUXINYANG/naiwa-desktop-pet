import AppKit

@main
struct AppIcon {
    static func main() throws {
        let art = try Artwork(url: URL(fileURLWithPath: CommandLine.arguments[1]))
        let directory = URL(fileURLWithPath: CommandLine.arguments[2])
        for points in [16, 32, 128, 256, 512] {
            for density in [1, 2] {
                let side = points * density
                let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.scaleBy(x: CGFloat(side)/512, y: CGFloat(side)/512)
                let tile = CGPath(roundedRect: CGRect(x: 47, y: 47, width: 418, height: 418),
                                  cornerWidth: 94, cornerHeight: 94, transform: nil)
                context.addPath(tile)
                context.clip()
                let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                    colors: [CGColor(red: 0.17, green: 0.25, blue: 0.21, alpha: 1),
                             CGColor(red: 0.43, green: 0.60, blue: 0.49, alpha: 1)] as CFArray,
                    locations: nil)!
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 512), options: [])
                art.draw(.glance, in: CGRect(x: 56, y: -184, width: 400, height: 612), on: context)
                let name = "icon_\(points)x\(points)" + (density == 2 ? "@2x" : "") + ".png"
                let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
                try rep.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
            }
        }
    }
}
