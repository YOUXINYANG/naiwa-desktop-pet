import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

private let w = Take.stanceWidth, h = Take.stanceHeight
private let bounds = CGRect(x:0,y:0,width:w,height:h)
private let root = URL(fileURLWithPath:".")
private let target = root.appendingPathComponent("Salute",isDirectory:true)
private func pixels(_ c:CGContext) -> UnsafeMutablePointer<Pixel> {
    c.data!.assumingMemoryBound(to:Pixel.self)
}
private func clamp(_ t:Float) -> Float { min(1,max(0,t)) }
private func ease(_ t:Float) -> Float { let q = clamp(t); return q*q*(3-2*q) }
private func byte(_ c:Color) -> Pixel { Pixel(clamping:SIMD4<Int>(c.rounded(.toNearestOrEven))) }
private func sample(_ p:UnsafePointer<Pixel>,_ x:Float,_ y:Float) -> Color {
    guard x>=0 && y>=0 && x<Float(w-1) && y<Float(h-1) else { return .zero }
    let i = Int(y)*w+Int(x), u = x-Float(Int(x)), v = y-Float(Int(y))
    let row = Color(p[i])*(1-u)+Color(p[i+1])*u
    let next = Color(p[i+w])*(1-u)+Color(p[i+w+1])*u
    return row*(1-v)+next*v
}
private func save(_ c:CGContext,_ key:Int) {
    let url = target.appendingPathComponent(Take.name(key))
    let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,c.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(dest))
}

// Move the warm, backlit shot into the idle take's palette. Keep the
// highlights and the green eyes, tint the pale patch and warm the grey hands.
private func grade(_ rgb:Color) -> Color {
    let chroma = rgb.x-rgb.z
    let skin = ease((chroma-56)/60)
    let cream = (1-skin)*ease((rgb.x-130)/67)*ease((rgb.y-110)/56)
    let dark = (1-skin)*(1-ease((rgb.x-87)/50))*ease((rgb.x-20)/30)
    let gold = skin*ease((rgb.x-95)/84)
    return rgb + cream*Color(0,-9,-32,0) + dark*Color(13,1,-11,0) +
           gold*Color(11,3,9,0) + skin*(1-gold)*Color(10,10,4,0)
}

private struct Span {
    let center, radius:Float
    init(_ start:Int,_ end:Int) {
        center = Float(start+end-1)/2
        radius = Float(end-start)/2
    }
}
private func legs(_ c:CGContext,_ y:Int) -> [Span] {
    let row = pixels(c).advanced(by:y*w)
    var left:Int?
    var parts = [Span]()
    for x in 112...340 {
        if row[x].w>=125 { if left == nil { left=x } }
        else if let start = left {
            if x-start>5 { parts.append(Span(start,x)) }
            left=nil
        }
    }
    precondition(parts.count>=2,"missing leg on row \(y)")
    return Array(parts.prefix(2))
}

// Both feet are outside the GIF. Fit each calf separately to the stationary
// ankles, retaining the original knee motion above and the actual toes below.
private func anchorFeet(_ c:CGContext, _ idle:CGContext) {
    let old = surface()
    old.draw(c.makeImage()!,in:bounds)
    let dst = pixels(c), src = pixels(old), rest = pixels(idle)
    let start = 307, finish = 345
    let top = legs(old,start), lower = legs(old,start+8), anchors = legs(idle,finish)
    // Gradually transfer part of the hip sway to the knee. The travel
    // decreases down the leg and reaches zero at the ankle.
    let correction = (anchors[0].center+anchors[1].center-top[0].center-top[1].center)*0.25
    for y in 261..<start {
        let drift = correction*ease(Float(y-261)/46)
        for x in 115...335 {
            let s = 1-ease(Float(x-278)/24)
            dst[y*w+x] = byte(sample(src,Float(x)-drift*s,Float(y)))
        }
    }
    for y in start..<finish {
        let t = Float(y-start)/Float(finish-start)
        let blend = ease(t)
        let source = legs(old,y)
        dst.advanced(by:y*w).update(repeating:.zero,count:w)
        for k in 0...1 {
            let a = top[k], b = anchors[k]
            let tilt = (lower[k].center-a.center)/8
            let drift = t*(1-t)*(1-t)*Float(finish-start)*tilt
            let center = (1-blend)*(a.center+correction) + blend*b.center + drift
            let r = (1-blend)*source[k].radius + blend*b.radius + 1.7*sin(.pi*t)
            for x in Int(center-r-1)...Int(center+r+2) {
                let d = (Float(x)-center)/r
                let q = max(-0.85,min(0.85,d))
                let alpha = clamp(r+0.5-abs(Float(x)-center))
                guard alpha>0 else { continue }
                let high = sample(src,source[k].center+source[k].radius*q,Float(y))
                let low = sample(rest,b.center+b.radius*q,Float(finish))
                let tone = high*(1-blend) + low*blend
                dst[y*w+x] = byte(tone*(255*alpha/max(1,tone.w)))
            }
        }
    }
    dst.advanced(by:finish*w).update(from:rest.advanced(by:finish*w),count:(h-finish)*w)
    withExtendedLifetime((old,idle)) {}
}

private func isolate(_ buffer:UnsafePointer<UInt8>,_ mask:[UInt8],_ idle:CGContext) -> CGContext {
    let raw = surface(), p = pixels(raw)
    for y in 0..<320 {
        for x in 0..<320 {
            let i = y*320+x
            let alpha = Float(mask[i])/255
            if alpha<0.04 { continue }
            let c = Color(Float(buffer[3*i]),Float(buffer[3*i+1]),Float(buffer[3*i+2]),255)
            p[y*w+x] = byte(grade(c)*ease((alpha-0.08)/0.84))
        }
    }
    let result = surface()
    result.interpolationQuality = .high
    let crop = raw.makeImage()!.cropping(to:CGRect(x:0,y:0,width:320,height:320))!
    result.draw(crop,in:CGRect(x:52,y:h-360,width:344,height:344))
    anchorFeet(result,idle)
    return result
}


// The GIF starts and ends with the hand already raised. These are separate
// shoulder, elbow, wrist and fingertip landmarks in the two endpoint poses.
private struct Salute {
    let shoulder, joint, wrist:Point
    let hand:Marks
    let guides:Marks
    let handOnHip:Bool
}
private let startPose = Salute(shoulder:Point(193,117),joint:Point(144,93),wrist:Point(168,53),
    hand:[(165,46),(177,41),(208,42),(208,51),(201,55),(194,65),(171,65),(166,60)],
    guides:[(240,35),(215,66),(253,54),(229,83),(246,80),(268,61),(280,90),(209,97),
            (181,137),(148,178),(144,203),(159,231),(185,124),(226,120),(277,130),
            (292,202),(261,235),(223,263),(169,249),
            (186,272),(185,304),(241,273),(239,307)]+fixedFeet+[(291,87),(294,123),(292,167),(275,222)],
    handOnHip:true)
private let endPose = Salute(shoulder:Point(188,113),joint:Point(137,87),wrist:Point(160,45),
    hand:[(159,36),(178,34),(199,43),(200,53),(188,63),(170,61),(160,55)],
    guides:[(236,36),(213,71),(251,60),(222,86),(248,80),(265,60),(277,92),(201,98),
            (171,136),(163,178),(151,218),(154,241),(206,142),(253,129),(277,150),
            (287,207),(280,252),(219,279),(173,263),
            (201,289),(208,309),(262,288),(272,304)]+fixedFeet+[(283,103),(294,142),(293,179),(284,222)],
    handOnHip:false)
private let restMarks:Marks = [
    (214,36),(177,58),(205,57),(175,76),(195,76),(249,59),(266,93),(185,100),
    (171,143),(147,178),(143,207),(145,234),(176,136),(201,142),(223,159),
    (310,215),(288,270),(224,293),(167,270),
    (178,297),(191,321),(248,303),(259,329)]+fixedFeet+[(269,103),(286,138),(299,170),(291,237)]
private let fixedFeet:Marks = [(194,342),(213,347),(255,347),(271,349),(175,365),(213,367),(236,382),(271,385)]

// Remove only the far hand from its rest position and only the raised arm
// from the target, leaving a clean contour behind the moving limb.
private func plate(_ input:CGContext, _ pose:Salute?) -> CGContext {
    let c = surface()
    c.draw(input.makeImage()!,in:bounds)
    let dst = pixels(c), src = pixels(input)
    if let pose {
        let neck = pose.shoulder.x+11
        let lower = pose.shoulder.x-16
        for y in 22...143 {
            let t = ease(Float(y-89)/49)
            let edge = (1-t)*neck + t*lower
            let v = Float(y)
            for x in 85...212 {
                let f = Float(x), i = y*w+x
                if y<92 {
                    if f<neck || (y<66 && f<neck+3 && src[i].y<130) { dst[i] = .zero }
                    continue
                }
                let amount = (1-ease((f-neck)/9))*(1-ease((v-128)/15))
                let tone = sample(src,neck+4,min(v,111))
                let fill = tone*ease((f-edge+1)/2)
                dst[i] = byte(Color(src[i])*(1-amount)+fill*amount)
            }
        }
    } else {
        for y in 157..<228 {
            let v = Float(y)
            let edge = 141.7 + 0.0068*max(0,211-v)*max(0,211-v)
            for x in 120..<153 {
                let i = y*w+x, f = Float(x)
                let q = ease((v-156)/17)*ease((228-v)/6)*ease((153-f)/4)
                let shade = 0.76+0.24*ease((f-edge)/10)
                let skin = sample(src,153,v)*Color(shade,shade,shade,1)*ease((f-edge+1)/2)
                dst[i] = byte((1-q)*Color(src[i])+q*skin)
            }
        }
    }
    clearFreeArm(c,pose)
    withExtendedLifetime(input) {}
    return c
}

// Independent tracks prevent the free hand from dragging the belly with
// it as it slides to the hip in the first pose or down to the side in the last.
private struct FreeArm {
    let path, marks:Marks
    let shoulderY:Float
}
private let relaxed = FreeArm(
    path:[(229,103),(264,101),(285,126),(284,154),(280,176),(273,192),
          (264,201),(247,210),(219,216),(191,220),(168,228),(160,224),
          (158,217),(157,205),(160,201),(172,198),(168,192),(171,187),
          (191,191),(209,181),(222,172),(235,169),(234,148),(231,126)],
    marks:[(232,111),(273,112),(237,145),(281,145),(235,169),(281,176),
           (270,193),(256,206),(228,213),(214,177),(209,198),(192,193),(192,217),
           (170,189),(160,203),(160,216),(168,226),(183,204)],shoulderY:110)
private let onHip = FreeArm(
    path:[(271,81),(330,70),(343,154),(308,193),(285,209),(278,206),(262,195),
          (261,185),(265,181),(272,184),(280,189),(291,161),(292,142),(286,113)],
    marks:[(280,88),(318,90),(291,118),(328,120),(293,148),(331,154),
           (318,175),(308,188),(299,197),(289,164),(304,170),(281,187),(291,202),
           (269,183),(262,186),(265,194),(278,204),(277,197)],shoulderY:87)
private let atSide = FreeArm(
    path:[(271,103),(322,90),(313,256),(291,251),(282,244),(284,207),
          (287,180),(286,147),(281,126)],
    marks:[(276,112),(301,113),(288,142),(308,143),(288,170),(300,172),
           (300,192),(300,207),(301,217),(287,177),(293,196),(286,218),(301,218),
           (285,235),(288,244),(294,248),(302,247),(294,232)],shoulderY:111)

private func cutout(_ input:CGContext,_ outline:Marks) -> CGContext {
    let c = surface()
    c.addLines(between:outline.map{ CGPoint(x:$0.0,y:h-$0.1) })
    c.closePath()
    c.clip()
    c.draw(input.makeImage()!,in:bounds)
    return c
}

private func clearFreeArm(_ c:CGContext, _ pose:Salute?) {
    let p = pixels(c)
    for y in 80...260 {
        let v = Float(y)
        for x in (152...343).reversed() {
            let i = y*w+x, f = Float(x)
            let fill:Color, amount:Float
            if let pose {
                let hip = pose.handOnHip
                let side = hip ? 292-0.0029*(v-150)*(v-150) : 293-0.0026*(v-166)*(v-166)
                let slope = hip ? ease((v-146)/30)*ease((219-v)/20) : 0
                let boundary = side-12-27*slope
                let s = ease((f-boundary+4)/9)
                let skin = sample(p,boundary-6,v)
                let core = sample(p,boundary-13,v)
                let shade = 1-0.13*ease((f-boundary)/(side-boundary))
                let material = (skin+core)*Color(shade,shade,shade,1)/2
                let yellow = Color(195,111,22,255)+ease((230-v)/100)*Color(36,55,22,0)
                let tint = max(ease((f-boundary-3)/17),hip ? ease((v-199)/10) : ease((f-276)/13))
                fill = (material*(1-tint)+yellow*tint) * ease((side-f+1.2)/2.4)
                amount = s*ease((v-(hip ? 83:105))/19)*ease(((hip ? 223:258)-v)/10)
            } else {
                let r = hypot((f-182)/76,(v-195)/58)
                let light = ease((235-v)/95)
                let yellow = Color(244,165,55,255)+light*Color(4,19,22,0)
                let cream = Color(205,154,93,255)+light*Color(13,30,39,0)
                let gold = ease((r-0.90)/0.14)
                fill = (cream*(1-gold)+yellow*gold)
                let upper = ease((f-218)/18)*ease((v-107)/28)*ease((294-f)/18)
                let lower = ease((f-152)/8)*ease((v-169)/18)*ease((294-f)/31)
                amount = max(upper,lower)*ease((243-v)/20)*Float(p[i].w)/255
            }
            p[i] = byte(Color(p[i])*(1-amount)+fill*amount)
        }
    }
}

private func unit(_ a:Float) -> Point { Point(cos(a),sin(a)) }
private func length(_ p:Point) -> Float { hypot(p.x,p.y) }
private func dot(_ a:Point,_ b:Point) -> Float { a.x*b.x+a.y*b.y }
private func over(_ front:Color,_ back:Color) -> Color { front + back*(1-front.w/255) }

// Rotate each segment independently about its joint. The palm is sampled
// rigidly, and the changing foreshortening only affects the arm lengths.
private struct Segment {
    let from,axis:Point
    let extent,near,far:Float
    init(_ a:Point,_ b:Point,_ r:Float,_ s:Float) {
        from = a
        extent = length(b-a)
        axis = (b-a)/max(1,extent)
        near = r
        far = s
    }
    func color(_ point:Point,_ forearm:Bool,_ source:UnsafePointer<Pixel>,_ ref:Segment) -> Color {
        let d = point-from
        let u = dot(d,axis)
        let t = clamp(u/extent)
        let r = near+(far-near)*t + 1.8*sin(t * .pi)
        let lateral = d-axis*(t*extent)
        let dist = length(lateral)
        let a = clamp(r+0.6-dist)
        if a==0 { return .zero }
        let v = lateral/r
        let light = clamp(0.49-0.34*v.x-0.47*v.y-0.25*dot(v,v))
        let shadow = forearm ? Color(192,106,18,255) : Color(172,80,9,255)
        let highlight = Color(255,224,118,255)
        let brightness = light + (forearm ? 0.22*t : 0.14*(1-t))
        let normal = Point(-axis.y,axis.x)
        let side = dot(normal,v)
        let along = max(0.12,min(0.87,t))
        let center = ref.from + ref.axis*ref.extent*along
        let refR = ref.near+(ref.far-ref.near)*along
        let pt = center+Point(-ref.axis.y,ref.axis.x)*(side*refR*0.87)
        let tex = sample(source,pt.x,pt.y)
        let weight = 0.65*ease(tex.w/255)*ease((1.05-abs(side))/0.3)
        let paint = shadow+(highlight-shadow)*clamp(brightness)
        return ((1-weight)*paint+weight*tex)*a
    }
}

private func reach(_ idle:CGContext,_ frame:CGContext,_ pose:Salute,_ ids:[Int]) {
    let rest = plate(idle,nil), torso = plate(frame,pose)
    let palm = cutout(frame,pose.hand)
    let free = pose.handOnHip ? onHip : atSide
    let baseArm = cutout(idle,relaxed.path), finalArm = cutout(frame,free.path)
    let upperSource = Segment(pose.shoulder,pose.joint,22,16.5)
    let foreSource = Segment(pose.joint,pose.wrist,16.5,9)
    let tip = pose.wrist-pose.joint
    for tick in 1...ids.count {
        autoreleasepool {
            let q = Float(tick)/Float(ids.count+1)
            let t = ease(q)
            let body = inbetween(rest,torso,first:restMarks,last:pose.guides,
                                 t:t,followTurn:true)
            let armLayer = surface()
            let freeImage = inbetween(baseArm,finalArm,first:relaxed.marks,last:free.marks,
                                      t:t,followTurn:true)
            armLayer.draw(freeImage,in:bounds)
            let armPixels = pixels(armLayer)
            let blendAt = relaxed.shoulderY*(1-t)+free.shoulderY*t
            let result = surface()
            result.draw(body,in:bounds)
            let dst = pixels(result), src = pixels(frame), original = pixels(idle), hand = pixels(palm)
            let shoulder = Point(184,150)*(1-t)+t*pose.shoulder
            let elbow = Point(166,182)*(1-t)+t*pose.joint-Point(31,0)*sin(.pi*t)
            let angle = (1-t)*2.58 + t*(2 * .pi + atan2(tip.y,tip.x))
            let wrist = elbow+unit(angle)*(27+(length(tip)-27)*ease(t/0.39))
            let rotation = angle-0.94+1.97*ease(t) - (2 * .pi + atan2(tip.y,tip.x)+1.03)
            let direction = unit(rotation), down = Point(-direction.y,direction.x)
            let upper = Segment(shoulder,elbow,22,16.5)
            let fore = Segment(elbow,wrist,16.5,9)
            for y in 5..<270 {
                for x in 18..<341 {
                    let i = y*w+x
                    let p = Point(Float(x),Float(y))
                    let armFade = ease((p.y-blendAt+6)/30)
                    let base = Color(dst[i])
                    let upperTone = Color(armPixels[i])
                    var back = over(upperTone*armFade,base)
                    let under = upper.color(p,false,src,upperSource)
                    let shoulderBlend = ease((t-0.1)/0.42)*ease((p.y-74)/18)
                    let edge = ease((shoulder.x-p.x+8)/19)
                    let depth = max(1-back.w/255,shoulderBlend*edge)
                    back = over(under*depth,back)
                    var arm = fore.color(p,true,src,foreSource)
                    let joint = ease((16-length(p-elbow))/12)*under.w/255
                    arm += (under-arm)*(0.46*joint)
                    let u = dot(p-wrist,direction), v = dot(p-wrist,down)
                    let lift = 0.57+0.43*ease(t/0.31)
                    var fingers = sample(hand,pose.wrist.x+u/lift,pose.wrist.y+v)
                    if fingers.w>0 {
                        let tone = min(1,0.48*fingers.w/max(1,fingers.x))
                        fingers *= Color(tone,tone,tone,1)
                    }
                    let front = over(fingers,arm)
                    let reveal = 1 - (1-ease((t-0.03)/0.18))*base.w/255
                    var final = over(front*reveal,back)
                    if t<0.045 {
                        let s = ease((t-0.004)/0.024)
                        final = (1-s)*Color(original[i]) + s*final
                    }
                    if t>0.94 {
                        let s = ease((t-0.94)/0.06)
                        final = (1-s)*final+s*Color(src[i])
                    }
                    dst[i] = byte(final)
                }
            }
            dst.advanced(by:345*w).update(from:original.advanced(by:345*w),count:(h-345)*w)
            withExtendedLifetime(armLayer) {}
            save(result,ids[tick-1])
        }
    }
    withExtendedLifetime((idle,frame,palm)) {}
}
@main
struct PrepareSalute {
    static func main() throws {
        let dir = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let rgb = try Data(contentsOf:dir.appendingPathComponent("prep.rgb"),options:.mappedIfSafe)
        let art = try Character(resources:root,originalsOnly:true)
        let idle = surface()
        art.draw(Take.idle,in:bounds,on:idle)
        try FileManager.default.createDirectory(at:target,withIntermediateDirectories:true)
        let clip = Take.saluteClip
        precondition(rgb.count==320*320*3*clip.source.count)
        try rgb.withUnsafeBytes { bytes in
            let samples = bytes.bindMemory(to:UInt8.self).baseAddress!
            for i in clip.source.indices {
                try autoreleasepool {
                    let mask = try Data(contentsOf:dir.appendingPathComponent("masks/\(i).gray"))
                    precondition(mask.count==320*320)
                    let pose = isolate(samples.advanced(by:i*320*320*3),Array(mask),idle)
                    save(pose,clip.source[i])
                    if i==0 { reach(idle,pose,startPose,Array(clip.entry.dropFirst())) }
                    if i==clip.source.count-1 { reach(idle,pose,endPose,Array(clip.exit.dropLast().reversed())) }
                }
            }
        }
    }
}
