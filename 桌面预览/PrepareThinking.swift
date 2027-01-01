import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

private let w = Take.stanceWidth, h = Take.stanceHeight
private let bounds = CGRect(x:0,y:0,width:w,height:h)
private let base = URL(fileURLWithPath:".")
private let input = base.appendingPathComponent("../动作选片/奶蛙Hub五个动作/原动图/05-托腮思考.gif")
private let output = base.appendingPathComponent("Thinking",isDirectory:true)

private func save(_ image: CGImage, _ key: Int) {
    let url = output.appendingPathComponent(Take.name(key))
    let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,image,nil)
    precondition(CGImageDestinationFinalize(dest))
}

private func unit(_ x: Float) -> Float { min(1,max(0,x)) }
private func ease(_ x: Float) -> Float {
    let t = unit(x)
    return t*t*(3-2*t)
}
private func px(_ c: Color) -> Pixel {
    Pixel(clamping:SIMD4<Int>(c.rounded(.toNearestOrEven)))
}
private func pixels(_ c: CGContext) -> UnsafeMutablePointer<Pixel> {
    c.data!.assumingMemoryBound(to:Pixel.self)
}
private func sample(_ data: UnsafePointer<Pixel>, _ x: Float, _ y: Float) -> Color {
    guard x>=0 && x<Float(w-1) && y>=0 && y<Float(h-1) else { return .zero }
    let row = Int(y)*w + Int(x), u = x-Float(Int(x)), v = y-Float(Int(y))
    let a = (1-u)*Color(data[row]) + u*Color(data[row+1])
    let b = (1-u)*Color(data[row+w]) + u*Color(data[row+w+1])
    return (1-v)*a+v*b
}

// Key the white studio backdrop on the outside only, retaining the eyes,
// fingertips, chin and belly at their original positions in each exposure.
private func upperBody(_ image:CGImage) -> CGImage {
    precondition(image.width==320 && image.height==320)
    let matte = surface()
    matte.draw(image,in:CGRect(x:0,y:h-320,width:320,height:320))
    let p = pixels(matte)
    for y in 0..<320 {
        let line = y*w
        func foreground(_ x: Int) -> Bool {
            let c = p[line+x]
            return Int(c.x)-Int(c.z)>36 || c.y<165
        }
        let first = (0..<320).first(where:foreground) ?? 320
        let last = (0..<320).last(where:foreground) ?? -1
        for x in 0..<320 {
            let i = line+x
            if x < first || x > last { p[i] = .zero; continue }
            let c = Color(p[i])
            let warm = ease((c.x-c.z-28)/45) * ease((c.x-114)/94)
            let yellow = ease((c.y-c.z-37)/45) * warm
            let color = c + warm*Color(13,-4,-14,0) + yellow*Color(-6,-23,-32,0)
            let edge = min(x-first,last-x)
            let alpha = edge == 0 ? unit(max((c.x-c.z-28)/65,(190-c.y)/72)) : 1
            p[i] = px(color * alpha)
        }
    }
    return matte.makeImage()!.cropping(to:CGRect(x:0,y:0,width:320,height:320))!
}

// The GIF ends across the lower forearm. Continue its tucked hand and
// waist with the matching parts of the standing take. The legs stay fixed.
private func compose(_ image: CGImage, idle: CGContext) -> CGContext {
    let out = surface(), source = pixels(idle), result = pixels(out)
    out.interpolationQuality = .high
    out.draw(upperBody(image),in:CGRect(x:124,y:h-204,width:188,height:188))
    for y in 179..<h {
        let j = y*w
        if y>=247 {
            result.advanced(by:j).update(from:source.advanced(by:j),count:w)
            continue
        }
        for x in 116...318 {
            let f = Float(x)
            let u = ease(Float(247-y)/25)
            let front = ease((235-f)/52)
            let dx = u*(front*9 - 11*ease((f-217)/40)*ease((305-f)/34))
            let dy = u * (4+front*3)
            let v = Float(y)
            let edge = 141.8 + 0.012*max(0,222-v)*max(0,222-v)
            let sx = max(149.5,f+dx)
            var lower = sample(source,sx,v-dy)
            let remove = 1-ease((f-151)/16)
            let shade = 1 - 0.30*remove*(1-ease((f-edge)/12))
            lower *= Color(shade,shade,shade,1) * (1-remove*(1-ease((f-edge+0.8)/1.6)))
            if y>=228 && f<168 {
                let s = ease((v-228)/12) * remove
                lower = (1-s)*lower + s*sample(source,f,v)
            }
            let upper = Color(result[j+x])
            let t = ease((v-186)/18)
            let tone = 1-0.16*front*(1-ease((v-199)/13))
            lower *= Color(tone,tone,tone,1)
            if f < 170 && y < 204 {
                let under = ease((v-187)/12)
                result[j+x] = px(upper + lower * (under*(1-upper.w/255)))
            } else {
                result[j+x] = px((1-t)*upper+t*lower)
            }
        }
    }
    withExtendedLifetime(idle) {}
    return out
}

// Contact points in the fixed 448 x 400 stage. The fingertip outline is
// traced on each of the six poses, including the spread fingers mid-take.
private struct Contact {
    let face: Marks
    let wrist: (Int,Int)
    let elbow: (Int,Int)
    let outline: Marks
}
private let poses: [Int:Contact] = [
    0: Contact(face:[(206,35),(170,69),(213,58),(182,88),(209,80),(250,75)],
        wrist:(182,121), elbow:(156,174),
        outline:[(171,115),(170,107),(169,89),(172,88),(179,95),(184,91),(190,90),
                 (197,92),(199,96),(197,99),(200,103),(199,106),(201,109),(199,115),
                 (195,117),(190,137),(184,162),(175,183),(169,189),(158,196),(148,197),
                 (124,197),(124,117),(155,117),(169,119)]),
    17: Contact(face:[(221,37),(189,71),(234,70),(200,95),(225,94),(261,80)],
        wrist:(201,134), elbow:(157,172),
        outline:[(190,124),(190,110),(192,97),(194,95),(197,96),(201,103),(207,100),
                 (213,101),(215,105),(213,109),(217,112),(218,117),(217,119),(220,123),
                 (218,127),(212,128),(209,136),(192,164),(175,184),(162,191),(153,193),
                 (116,193),(116,154),(146,154),(177,132)]),
    39: Contact(face:[(202,40),(165,86),(203,83),(177,104),(199,101),(247,78)],
        wrist:(189,144), elbow:(147,181),
        outline:[(179,132),(180,119),(176,110),(178,108),(189,116),(197,110),(201,110),
                 (202,116),(199,121),(205,119),(209,121),(210,127),(206,129),(210,131),
                 (210,135),(201,140),(196,149),(185,166),(172,184),(150,200),(149,204),
                 (116,204),(116,169),(134,169),(168,140)]),
    61: Contact(face:[(215,37),(185,77),(228,76),(196,94),(218,94),(257,75)],
        wrist:(199,138), elbow:(154,175),
        outline:[(187,125),(188,110),(187,102),(190,100),(196,106),(199,98),(202,97),
                 (206,99),(207,102),(204,111),(214,106),(218,107),(219,111),(211,119),
                 (218,118),(222,120),(222,123),(210,130),(205,138),(195,153),(174,182),
                 (153,196),(117,196),(117,160),(144,160),(172,134)]),
    80: Contact(face:[(210,40),(179,84),(220,83),(190,104),(212,104),(253,80)],
        wrist:(194,144), elbow:(151,179),
        outline:[(183,130),(185,119),(183,109),(186,107),(193,114),(200,111),(206,112),
                 (208,116),(206,120),(209,121),(212,126),(210,129),(213,132),(212,136),
                 (205,140),(198,152),(177,182),(152,200),(117,201),(117,166),(136,166),
                 (172,139)]),
    96: Contact(face:[(215,37),(185,72),(228,67),(197,94),(219,93),(256,74)],
        wrist:(195,137), elbow:(153,176),
        outline:[(182,122),(183,113),(188,102),(190,101),(193,104),(199,103),(202,105),
                 (202,110),(206,113),(207,118),(210,120),(210,126),(205,130),(203,137),
                 (195,154),(177,180),(155,197),(117,198),(117,163),(141,163),(173,138)])
]

private func liftLayers(_ pose:CGContext, _ contact:Contact, idle:CGContext) -> (CGContext,CGContext) {
    let mask = surface(), body = surface()
    mask.addLines(between:contact.outline.map { CGPoint(x:$0.0,y:h-$0.1) })
    mask.closePath()
    mask.setFillColor(gray:1,alpha:1)
    mask.fillPath()
    body.draw(pose.makeImage()!,in:bounds)
    let arm = pixels(mask), torso = pixels(body), standing = pixels(idle)
    let top = Float(contact.outline.map { $0.1 }.min()!)
    let chin = Float((0..<w).first { torso[(Int(top)-3)*w+$0].w > 120 }!)
    for y in 80...206 {
        let v = Float(y)
        let opening = ease((v-top-3)/55)
        let edge = (1-opening)*chin + opening * (144 + 0.007*max(0,188-v)*max(0,188-v))
        let right = Float(contact.wrist.0)+24 - 30*ease((v-top-33)/(190-top-33))
        let cheekColor = sample(torso,Float(contact.wrist.0+25),v)
        for x in 116...239 {
            let i = y*w+x, f = Float(x)
            let original = Color(torso[i])
            arm[i] = px(original*(Float(arm[i].w)/255))
            // Fill the cheek and chest as one smooth surface behind the
            // moving arm. Feather outside the entire path, not each finger.
            let erase = ease((v-top+5)/5) * ease((right+9-f)/12) * ease((206-v)/12)
            if erase <= 0 { continue }
            let belly = sample(standing,max(153,f+4),v-5)
            let shade = 0.79+0.21*ease((f-edge)/31)
            let skin = (1-opening)*cheekColor + opening*belly
            let fill = skin * Color(shade,shade,shade,1) * ease((f-edge+1)/2)
            torso[i] = px((1-erase)*original+erase*fill)
        }
    }
    withExtendedLifetime(idle) {}
    return (body,mask)
}

// Build the resting torso once, with the small visible strip of the far
// hand tucked behind the belly. The near hand remains intact.
private func withoutHand(_ idle:CGContext) -> CGContext {
    let clean = surface()
    clean.draw(idle.makeImage()!,in:bounds)
    let dst = pixels(clean)
    for y in 156..<228 {
        let v = Float(y)
        let edge = 141.7 + 0.0068*max(0,211-v)*max(0,211-v)
        for x in 120..<153 {
            let i = y*w+x, f = Float(x)
            let q = ease((v-156)/17)*ease((228-v)/6)*ease((153-f)/4)
            let shade = 0.76+0.24*ease((f-edge)/10)
            let skin = sample(dst,153,v)*Color(shade,shade,shade,1)*ease((f-edge+1)/2)
            dst[i] = px((1-q)*Color(dst[i])+q*skin)
        }
    }
    return clean
}

private func prepareReach(_ index:Int, pose:CGContext, idle:CGContext) {
    let key = Take.contacts[index], contact = poses[key]!
    let (body,arm) = liftLayers(pose,contact,idle:idle)
    let fixed = [(304,187),(311,228),(144,240),(166,269),(218,262),(293,268)]
    let first = [(214,36),(176,58),(205,57),(175,76),(195,76),(255,75),
                 (236,169),(171,191),(158,210),(167,226),(264,201)] + fixed
    let last = contact.face + [(237,171),(161,196),(149,215),(159,231),(273,207)] + fixed
    let hand = pixels(arm), clean = withoutHand(idle)
    for tick in 1..<Take.reachTicks {
        autoreleasepool {
            let t = ease(Float(tick)/Float(Take.reachTicks))
            let main = inbetween(clean,body,first:first,last:last,t:t)
            let result = surface()
            result.draw(main,in:bounds)
            let dst = pixels(result)
            let wrist = Point(Float(contact.wrist.0),Float(contact.wrist.1))
            let elbow = Point(Float(contact.elbow.0),Float(contact.elbow.1))
            // Track the palm as a rigid cutout along a shallow arc. Only
            // shorten the visible part of the forearm as it turns toward us.
            let swing = sin(t * .pi)
            let approach = t + (1-t)*0.74*ease((t-0.79)/0.21)
            var palm = (1-approach)*Point(147,203)+approach*wrist - Point(21,3)*sin(approach * .pi)
            palm.y += 13*(1-ease(t/0.22))
            let pivot = (1-t)*Point(149,207)+t*elbow + Point(2,0)*swing
            let shoulder = max(palm.y+1,pivot.y)
            for y in 78...235 {
                let v = Float(y)
                let line = pixels(pose).advanced(by:y*w)
                let outerEdge = Float((116..<220).first { line[$0].w>126 } ?? 220)
                let d = unit((v-palm.y)/(shoulder-palm.y))
                let sy = wrist.y + (elbow.y-wrist.y)*d + min(0,v-palm.y) + max(0,v-shoulder)
                let dx = (wrist.x-palm.x)*(1-d) + (elbow.x-pivot.x)*d
                for x in 105...228 {
                    let i = y*w+x
                    let f = Float(x)
                    var back = Color(dst[i])
                    let center = palm.x*(1-d)+pivot.x*d
                    let radius = 11+9*ease(d)*ease((v-palm.y+1)/14)
                    var lifted = sample(hand,f+dx,sy)
                    if t < 0.98 && v > palm.y-20 {
                        // Round the foreshortened elbow and hide the far edge
                        // of the upper arm when it points towards the viewer.
                        let turn = ease((t-0.06)/0.17)
                        let end = max(0,v-shoulder)
                        let dist = hypot(f-center,end)
                        let edge = ease((min(radius,11+9*turn)+1-dist)/2)
                        let k = ease((v-palm.y+9)/9)*ease((0.98-t)/0.23)
                        let light = ease((center+13-f)/32)
                        let skin = Color(207,128,40,255) + light*Color(37,53,33,0)
                        let fill = lifted + skin*(1-lifted.w/255)
                        let trim = 1-ease((palm.x-9-f)/3)*ease((0.98-t)/0.23)
                        lifted *= trim
                        lifted = lifted*(1-k) + fill*(k*edge)
                    }
                    let start = ease((t-0.015)/0.040)
                    let emerge = ease((t-0.05)/0.17)
                    let edge = 148 + 68*emerge + 0.15*(202-v)
                    let visible = ease((edge-f)/3)*ease((223+16*emerge-v)/5)
                    let front = lifted*visible
                    if t<0.11 {
                        let original = Color(pixels(idle)[i])
                        back = original*(1-start) + back*start
                    }
                    var composite = front*start + (1-front.w*start/255)*back
                    // Let the supporting shoulder emerge under the forearm
                    // and settle its contact shadow as the hand reaches the chin.
                    if t>0.58 {
                        let skin = Color(line[x])
                        let gap = (1-ease((t-0.58)/0.32))*25
                        let shoulder = ease((f-outerEdge-gap+1.5)/2)
                        let outside = ease((center-f-4)/9)*ease((v-palm.y+29)/11)
                        let amount = shoulder*outside
                        let cover = amount*skin + (1-amount*skin.w/255)*composite
                        let settle = 0.018 + 0.09*ease((v-palm.y+5)/20)
                        let s = ease(1-(1-t)/settle)
                        composite = (1-s)*cover + s*skin
                    }
                    dst[i] = px(composite)
                }
            }
            // Copy the stationary lower body without resampling the outline.
            let firstFixed = 247*w
            dst.advanced(by:firstFixed).update(from:pixels(idle).advanced(by:firstFixed),count:h*w-firstFixed)
            save(result.makeImage()!,Take.reaches[index][tick])
        }
    }
    withExtendedLifetime(arm) {}
}

@main
struct PrepareThinking {
    static func main() throws {
        let art = try Character(resources:base,originalsOnly:true)
        guard let source = CGImageSourceCreateWithURL(input as CFURL,nil),
              CGImageSourceGetCount(source) == 97 else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let idle = surface()
        art.draw(Take.idle,in:bounds,on:idle)
        for i in 0..<97 {
            autoreleasepool {
                let gif = CGImageSourceCreateImageAtIndex(source,i,nil)!
                let pose = compose(gif,idle:idle)
                save(pose.makeImage()!,Take.thought[i])
                if let index = Take.contacts.firstIndex(of:i) {
                    prepareReach(index,pose:pose,idle:idle)
                }
            }
        }
    }
}
