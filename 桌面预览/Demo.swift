import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main
struct Demo {
    static func main() throws {
        let art = try Character(resources: URL(fileURLWithPath: "."))
        func surface(_ w: Int,_ h: Int) -> CGContext {
            CGContext(data:nil, width:w, height:h, bitsPerComponent:8, bytesPerRow:0,
                      space:CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        }
        func render(_ frame: Int, _ w: Int,_ h: Int) -> CGImage {
            let c = surface(w,h)
            art.draw(frame, in: CGRect(x:0,y:0,width:w,height:h), on:c)
            return c.makeImage()!
        }
        let samples = [Take.idle,48] + [6,9,16,23,36,64,110,151,165,174,177,179,189,317,324,327,330,334,336,338,341]
            .map { Take.stance[$0] } + [Take.idle]
        let w = 224, h = 200
        let c = surface(w*6,h*4)
        for (i,p) in samples.enumerated() {
            let cell = CGRect(x:i%6*w,y:(3-i/6)*h,width:w,height:h)
            c.setFillColor(CGColor(gray:i/6%2 == 0 ? 0.12 : 0.97,alpha:1))
            c.fill(cell)
            c.draw(render(p,w,h), in:cell)
        }
        let sheet = CGImageDestinationCreateWithURL(URL(fileURLWithPath:".build/Poses.png") as CFURL,
                                 UTType.png.identifier as CFString,1,nil)!
        CGImageDestinationAddImage(sheet,c.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(sheet))
        // Render both takes and the unchanged idle frame on the same background.
        let comparison = surface(960, 336)
        comparison.setFillColor(CGColor(red:0.96,green:0.97,blue:0.93,alpha:1))
        comparison.fill(CGRect(x:0,y:0,width:960,height:336))
        for (i,key) in [Take.idle, Take.laugh[42], Take.stanceSource[200]].enumerated() {
            comparison.draw(render(key,336,300),in:CGRect(x:320*i-8,y:18,width:336,height:300))
        }
        let destination = URL(fileURLWithPath:".build/Palette.png")
        let palette = CGImageDestinationCreateWithURL(
            destination as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(palette,comparison.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(palette))
        guard CommandLine.arguments.count > 1 else { return }
        let file = URL(fileURLWithPath:CommandLine.arguments[1])
        let typing = CommandLine.arguments.contains("--typing")
        let thinking = CommandLine.arguments.contains("--thinking")
        let action: Expression? = CommandLine.arguments.contains("--boxing") ? .boxing
            : CommandLine.arguments.contains("--salute") ? .salute
            : CommandLine.arguments.contains("--dance") ? .dance : nil
        let count:Int
        if let clip = action?.clip {
            count = 27 + clip.entry.count + clip.source.count + clip.exit.count + 30
        } else {
            count = thinking ? 27 + Int(ceil(Motion.thinkingLength*Double(Take.fps))) + 30
                  : typing ? 276 : 42 + Take.stance.count + 36
        }
        // Use the actual exposure boundaries. Sampling a rounded 70 ms
        // frame at 2/30 s would duplicate the preceding pose and skip one.
        func presentation(_ i:Int) -> Double {
            let fps = Double(Take.fps)
            guard let clip = action?.clip else { return Double(i)/fps }
            let j = i-27-clip.entry.count
            if j<0 { return Double(i)/fps }
            let start = 27/fps + clip.sourceStart
            if j<clip.source.count { return start + clip.time(j) }
            return start + clip.seconds + Double(j-clip.source.count)/fps
        }
        var demo = Motion(now:0)
        let gif = CGImageDestinationCreateWithURL(file as CFURL, UTType.gif.identifier as CFString,count,nil)!
        CGImageDestinationSetProperties(gif,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for i in 0..<count {
            autoreleasepool {
                let canvas = surface(336,336)
                let t = presentation(i)
                let delay = ((presentation(i+1)*100).rounded() - (t*100).rounded())/100
                let p: Int
                if thinking || action != nil {
                    if i == 27 { demo.play(action ?? .thinking,at:t) }
                    demo.advance(to:t)
                    p = demo.frame(at:t)
                } else if typing {
                    // Use the live animation controller with two bursts of input.
                    if ((27...78).contains(i) || (109...159).contains(i)) && i%3 == 0 {
                        demo.typed(at:t)
                    }
                    demo.advance(to:t)
                    p = demo.frame(at:t)
                } else {
                    p = t < 1.40 ? Motion.sample(Take.blink,elapsed:t-0.56) : Motion.sample(Take.stance,elapsed:t-1.40)
                }
                let grad = CGGradient(colorsSpace: CGColorSpace(name:CGColorSpace.sRGB)!,
                           colors: [CGColor(red:0.89,green:0.93,blue:0.87,alpha:1),
                                    CGColor(red:0.97,green:0.97,blue:0.92,alpha:1)] as CFArray,locations:nil)!
                canvas.drawLinearGradient(grad,start:.zero,end:CGPoint(x:0,y:336),options:[])
                canvas.draw(render(p,336,300),in:CGRect(x:0,y:18,width:336,height:300))
                CGImageDestinationAddImage(gif,canvas.makeImage()!,
                    [kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]] as CFDictionary)
            }
        }
        precondition(CGImageDestinationFinalize(gif))
    }
}
