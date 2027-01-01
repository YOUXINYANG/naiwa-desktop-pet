import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

private let w = Take.stanceWidth, h = Take.stanceHeight
private let box = CGRect(x:0,y:0,width:w,height:h)
private let base = URL(fileURLWithPath:".")
private let input = base.appendingPathComponent("../动作选片/奶蛙Hub五个动作/原动图/11-摆臂跳舞.gif")
private let output = base.appendingPathComponent("Dance",isDirectory:true)
private let ox = 48, oy = 60
private func at(_ x:Int,_ y:Int) -> Int { (oy+y)*w+x+ox }
private func data(_ c:CGContext) -> UnsafeMutablePointer<Pixel> {
    c.data!.assumingMemoryBound(to:Pixel.self)
}
private func clamp(_ t: Float) -> Float { min(1,max(0,t)) }
private func smooth(_ t: Float) -> Float { let s = clamp(t); return s*s*(3-2*s) }
private func byte(_ c:Color) -> Pixel { Pixel(clamping:SIMD4<Int>(c.rounded(.toNearestOrEven))) }
private func save(_ image:CGImage, _ key:Int) {
    let url = output.appendingPathComponent(Take.name(key))
    let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,image,nil)
    precondition(CGImageDestinationFinalize(dest))
}

// The palette has a repeating two-pixel screen. Cancel it before separating
// skin, dark fingertips and eyes from the blue studio and the grey floor.
private func isolate(_ frame:CGImage) -> CGContext {
    precondition(frame.width == 320 && frame.height == 240)
    let result = surface()
    result.draw(frame,in:CGRect(x:ox,y:h-oy-240,width:320,height:240))
    let pixels = data(result)
    var filtered = [Color](repeating:.zero,count:w*h)
    for y in 1...238 {
        for x in 0..<320 {
            let i = at(x,y)
            let left = Color(pixels[x == 0 ? i : i-1])
            let right = Color(pixels[x == 319 ? i : i+1])
            filtered[i] = (left+right+2*Color(pixels[i]))/4
        }
    }
    result.clear(box)
    var colors = [Color](repeating:.zero,count:w*h)
    var alpha = [Float](repeating:0,count:w*h)
    for y in 1...238 {
        for x in 0..<320 {
            let i = at(x,y)
            let up = filtered[y == 1 ? i : i-w], down = filtered[y == 238 ? i : i+w]
            let c = (up + down + 2*filtered[i])/4
            let floor = smooth(Float(y-185)/7)
            let edge = max((c.x-c.z-3-25*floor)/(37+8*floor),(155-c.z)/46)
            alpha[i] = clamp(edge)
            let skin = smooth((c.x-93)/115)
            let warm = smooth((c.x-c.z-34)/67)
            let grade = skin*Color(13,0,-12,0) + warm*Color(12,5,2,0)
            colors[i] = c + grade
        }
    }
    // Keep the connected foreground. Small artefacts
    // in the studio backdrop never reach the transparent export.
    var visited = [Bool](repeating:false,count:w*h)
    var largest = [Int]()
    for seed in alpha.indices where !visited[seed] && alpha[seed]>0.46 {
        var list = [seed], j = 0
        visited[seed] = true
        while j < list.count {
            let i = list[j]
            for n in [i-1,i+1,i-w,i+w] where !visited[n] && alpha[n]>0.46 {
                visited[n] = true
                list.append(n)
            }
            j += 1
        }
        if list.count > largest.count { largest = list }
    }
    for i in largest {
        pixels[i] = byte(colors[i]*alpha[i])
        for j in [i-1,i+1,i-w,i+w] where alpha[j]<=0.46 && alpha[j]>0 {
            pixels[j] = byte(colors[i]*alpha[j])
        }
    }
    // Close dithering pinholes without filling the space between the arms.
    for i in at(0,2)...at(319,237) where pixels[i].w<200 {
        let pair = pixels[i-1].w>210 && pixels[i+1].w>210
        if pair || (pixels[i-w].w>210 && pixels[i+w].w>210) {
            pixels[i] = byte(colors[i])
        }
    }
    return result
}

// Subpixel matte reconstruction after filling the missing borders. Blur
// the edge coverage only, keeping the eyes and other fine detail intact.
private func feather(_ c:CGContext) {
    let pixels = data(c)
    let old = Array(UnsafeBufferPointer(start:pixels,count:w*h))
    for i in w+1..<(w*(h-1)-1) {
        let neighbors = Int(old[i-1].w)+Int(old[i+1].w)+Int(old[i-w].w)+Int(old[i+w].w)
        if (neighbors==0 && old[i].w==0) || (neighbors==1020 && old[i].w==255) { continue }
        let sides = Color(old[i-1])+Color(old[i+1])+Color(old[i-w])+Color(old[i+w])
        let diag = Color(old[i-w-1])+Color(old[i-w+1])+Color(old[i+w-1])+Color(old[i+w+1])
        let a = (Color(old[i])*4+2*sides+diag)/16
        if a.w>0.5 { pixels[i] = byte(a*(clamp((a.w-50)/155)*255/a.w)) }
    }
}
private func runs(_ c:CGContext, _ y:Int) -> [ClosedRange<Int>] {
    let p = data(c)
    var result = [ClosedRange<Int>]()
    var start:Int?
    for x in 0...320 {
        if p[at(x,y)].w>118 {
            if start == nil { start=x }
        } else if let left = start {
            if x-left>2 { result.append(left...(x-1)) }
            start=nil
        }
    }
    return result
}


// The studio camera pushes in as the dancer approaches. Interpolate the
// camera track between beats, without chasing the dancer's vertical motion.
private func track(_ i:Int,_ stops:Marks) -> Float {
    for (a,b) in zip(stops,stops.dropFirst()) where i<=b.0 {
        let t = clamp(Float(i-a.0)/Float(b.0-a.0))
        return Float(a.1)+t*Float(b.1-a.1)
    }
    return Float(stops.last!.1)
}
private func floorY(_ i:Int) -> Float {
    track(i,[(0,243),(3,240),(27,240),(33,244),(61,245),(70,246),(76,250),(83,257),
             (96,263),(119,264),(134,266),(145,270),(154,276),(184,277),(200,282),(212,282)])
}
private func stage(_ c:CGContext, _ i:Int) -> CGContext {
    let x = track(i,[(0,132),(4,137),(34,137),(58,140),(73,152),(93,151),(124,143),(143,142),
                     (149,166),(155,204),(162,224),(188,232),(195,227),(201,204),(207,163),(212,157)])
    let scale = track(i,[(0,162),(33,161),(55,158),(62,151),(78,149),(93,145),
                         (109,141),(113,133),(118,133),(128,139),(134,133),(138,129),
                         (142,131),(155,134),(178,134),(212,132)])/100
    let result = surface()
    result.interpolationQuality = .high
    let position = CGRect(x:CGFloat(224-(x+Float(ox))*scale),
                          y:CGFloat(7-(Float(h-oy)-floorY(i))*scale),
                          width:CGFloat(Float(w)*scale),height:CGFloat(Float(h)*scale))
    result.draw(c.makeImage()!,in:position)
    return result
}
private func sample(_ p:UnsafePointer<Pixel>,_ x:Float,_ y:Float) -> Color {
    let u = x+Float(ox), v = y+Float(oy)
    if u<0 || v<0 || u>=Float(w-1) || v>=Float(h-1) { return .zero }
    let a = u-Float(Int(u)), b = v-Float(Int(v)), j = Int(u)+w*Int(v)
    let row = (1-a)*Color(p[j]) + a*Color(p[j+1])
    let next = (1-a)*Color(p[j+w]) + a*Color(p[j+w+1])
    return row*(1-b) + next*b
}

// Roll the last studio scanline into a short rounded edge. Used for toes,
// the tip of the tail and the fingers during a jump, never for whole limbs.
private func cap(_ c:CGContext,_ span:ClosedRange<Int>,_ y:Int,_ depth:Float,_ sign:Int = 1) {
    let p = data(c)
    let center = Float(span.lowerBound+span.upperBound)*0.5
    for j in 1...max(1,Int(ceil(depth))) {
        let radius = sqrt(max(0,1-pow(Float(j)/(depth+0.5),2)))
        for x in span {
            let sx = center+(Float(x)-center)/max(0.01,radius)
            guard sx>=Float(span.lowerBound)-0.5 && sx<=Float(span.upperBound)+0.5 else { continue }
            p[at(x,y+j*sign)] = byte(sample(p,sx,Float(y))*clamp(depth+0.6-Float(j)))
        }
    }
}

// Match the clipped leg to its ankle on the studio floor. Keep the texture
// at the last visible cross-section and use the actual planted foot from
// exposure 4, facing outwards on the right and foreshortened in front.
private func plant(_ c:CGContext, _ donor:CGContext, _ span:ClosedRange<Int>,
                   ankle:Float, floor:Float, direction:Float, size:Float) {
    let p = data(c), shoe = data(donor)
    let left = Float(span.lowerBound), right = Float(span.upperBound)
    let center = (left+right)/2, half = (right-left+1)/2
    let end = max(241, floor-10.5*size)
    let radius = min(half,5.9*size)
    for y in 236...Int(end+3) {
        let t = clamp((Float(y)-238)/(end-238))
        let x0 = center + (ankle-center)*(t+0.08*t*(1-t))
        let r = half+(radius-half)*(1-pow(1-t,1.26))
        for x in Int(x0-r-1)...Int(x0+r+1) {
            let d = (Float(x)-x0)/r
            let alpha = clamp(r+0.5-abs(Float(x)-x0))
            if alpha<=0 { continue }
            let sx = center+max(-0.83,min(0.83,d))*half
            var skin = (sample(p,sx,234.5)+sample(p,sx,232.5)+sample(p,center,234))/3
            skin *= 255/max(1,skin.w)
            let shadow = Color(90,56,28,255) + Color(21,17,6,0)*(1-d*d)
            let tone = skin + (shadow-skin)*smooth(t)
            let k = at(x,y), fade = smooth(Float(y-235)/3)
            p[k] = byte(tone*alpha*fade + Color(p[k])*(1-fade))
        }
    }
    let width = size*abs(direction)
    let facing:Float = direction < 0 ? 1 : -1
    for y in Int(end-2)...Int(floor+1) {
        let v = 238-(floor-Float(y))/size
        let a = smooth((Float(y)-end+2)/4)
        for x in Int(ankle-41*size)...Int(ankle+41*size) {
            let dx = Float(x)-ankle
            let u = 93+facing*dx/(size*(1-a)+width*a)
            if u<62 || u>107 || v>238.5 { continue }
            let src = sample(shoe,u,v)
            let dest = at(x,y)
            p[dest] = byte(src + Color(p[dest])*(1-src.w/255))
        }
    }
}

private func finishFeet(_ c:CGContext, _ donor:CGContext,_ i:Int) {
    let spans = runs(c,237)
    let floor = floorY(i)
    if i<78 || (135...142).contains(i) {
        for span in spans {
            let amount:Float = i<=61 ? floor-238 : (i>=135 ? (i==136 ? 2 : 12) : min(9,floor-238))
            cap(c,span,238,amount)
        }
        return
    }
    let size = track(i,[(78,86),(91,105),(119,110),(149,118),(212,125)])/100
    var legs = spans
    if (122...127).contains(i) || i==131 {
        if i<=127 { legs[0] = legs[0].lowerBound...min(78,legs[0].upperBound) }
        for path in spans where path.lowerBound<150 {
            if path.lowerBound>110 { cap(c,path,238,7); legs.removeAll{$0==path} }
            else if path.upperBound>78 { cap(c,77...path.upperBound,238,4) }
        }
    }
    if i==168 || i==169 || i==195 {
        let tail = i==195 ? legs.removeFirst() : legs.removeLast()
        cap(c,tail,238,3)
    }
    if let span = legs.first, legs.count == 1 {
        let mid = span.lowerBound + span.count/2
        if (178...187).contains(i) || (193...202).contains(i) {
            legs = [span.lowerBound...(mid-1),mid...span.upperBound]
        }
    }
    let left = track(i,[(78,163),(82,159),(85,152),(87,133),(89,104),(90,98),
        (103,98),(110,94),(115,104),(118,85),(120,51),(124,44),(127,49),(131,84),(134,92),
        (143,94),(146,98),(149,122),(152,144),(155,170),(158,207),(161,183),
        (164,219),(168,222),(185,220),(190,193),(192,204),(194,213),(197,211),(200,208),
        (202,187),(204,114),(207,75),(209,73),(212,123)])
    let right = track(i,[(78,185),(82,183),(86,177),(90,168),(92,176),(96,201),
        (99,215),(102,201),(106,220),(110,207),(115,223),(118,190),(125,195),
        (134,183),(143,148),(147,224),(151,248),(155,252),(166,253),(174,244),
        (184,242),(190,248),(193,249),(199,236),(202,219),(204,185),(207,181),(212,177)])
    if legs.count==2 {
        let raised = (156...166).contains(i)
        if (78...80).contains(i) {
            plant(c,donor,legs[0],ankle:left,floor:floor,direction:-0.8,size:size)
            cap(c,legs[1],238,6); return
        } else if raised {
            cap(c,legs[0],238, i<160 ? 9 : 15)
        } else {
            let lateral: Float = (193...202).contains(i) ? 0.71 : -0.87
            let depth: Float = (167...202).contains(i) ? 8 : 3
            plant(c,donor,legs[0],ankle:left,floor:floor-depth,direction:lateral,size:size)
        }
    }
    if let foot = legs.last {
        let lateral: Float = (167...192).contains(i) ? -0.74 : 0.82
        plant(c,donor,foot,ankle:right,floor:floor,direction:lateral,size:size)
    }
}


// Only the jump and two beats at full arm extension touch the top/right
// borders. Splice in a visible crown or wrist from the same recording.
private func finishTop(_ c:CGContext,_ i:Int,_ reference:[Int:CGContext]) {
    let p = data(c)
    if i==63 || i==64 || i==118 {
        for span in runs(c,1) { cap(c,span,1,i==118 ? 3:5,-1) }
    }
    if (135...142).contains(i) {
        let lift:[(Float,Float)] = [(143,16),(140,5),(137,-3),(134,-7),(134,-8),(132,-9),(123,10),(123,10)]
        let (cx,eye) = lift[i-135]
        let donor = data(reference[143]!)
        for y in -45...23 {
            for x in Int(cx-34)...Int(cx+34) {
                let dx = Float(x)-cx
                let sx = 118+dx
                let sy = 41+Float(y)-eye - (i==135 || i==136 ? dx*0.13 : 0)
                let head = sample(donor,sx,sy)
                let k = at(x,y)
                let s = (137...140).contains(i) ? smooth(Float(y-13)/10) : smooth(Float(y-1)/7)
                let old = Color(p[k])
                let overlap = (1-s)*head + s*old
                let join = clamp((head.w+old.w)/255)
                if y>0 && overlap.w>1 && s<1 {
                    p[k] = byte(overlap*(255*join/overlap.w))
                } else if y<1 || s==0 { p[k] = byte(head) }
            }
        }
    }
    guard (113...117).contains(i) || i==162 || i==163 else { return }
    let side = i>=162
    let angle:Float
    let origin:Point
    if side {
        origin = i==162 ? Point(317,77) : Point(317,62)
        angle = i==162 ? 1.22 : 0.9
    } else {
        let index = i-113
        origin = Point([56,56,55,70,112][index],3)
        angle = [-0.95,-0.92,-0.84,-0.56,-0.26][index]
    }
    let cs = cos(angle), sn = sin(angle)
    let ref = data(reference[96]!)
    for y in (Int(origin.y)-39)...(Int(origin.y)+27) {
        for x in (Int(origin.x)-41)...(Int(origin.x)+41) {
            let dx = Float(x)-origin.x, dy = Float(y)-origin.y
            let distance = side ? Float(x-319):Float(1-y)
            if distance < -6 { continue }
            let rx = cs*dx + sn*dy, ry = cs*dy-sn*dx
            if abs(rx)>15 || ry>8 { continue }
            let hand = sample(ref,96+rx,60+ry)
            let j = at(x,y)
            let alpha = smooth((distance+6)/6)
            p[j] = byte(hand*alpha + Color(p[j])*(1-alpha*hand.w/255))
        }
    }
}


// Feature tracks for the four short links only. The 213 studio exposures
// between them keep their own timing and poses. Each row follows the skull,
// far arm, near arm, belly, then both legs and foot contact points.
private let marks: [Int: Marks] = [
    Take.idle: [
        (214,36),(178,54),(205,57),(175,75),(195,76),(186,108),(245,52),(262,95),
        (155,163),(138,181),(134,198),(137,204),(145,190),(146,219),(139,212),
        (271,127),(268,184),(250,205),(205,215),(180,192),(160,208),(166,223),
        (194,151),(144,233),(170,272),(220,294),(287,270),(310,216),(300,167),
        (171,289),(185,323),(205,347),(153,366),(172,373),(225,363),
        (246,300),(271,326),(265,360),(223,384),(251,392),(281,374)],
    5050: [
        (224,49),(211,69),(250,74),(220,84),(241,87),(184,101),(250,64),(267,100),
        (165,146),(156,170),(153,206),(160,225),(174,221),(177,247),(165,238),
        (267,119),(261,160),(240,181),(216,188),(201,181),(182,196),(195,209),
        (197,144),(176,239),(188,272),(240,277),(290,265),(304,221),(285,159),
        (192,282),(204,319),(199,360),(185,381),(204,393),(241,384),
        (259,285),(250,312),(233,349),(212,356),(254,373),(281,366)],
    5000: [
        (215,40),(244,66),(257,69),(246,84),(257,82),(165,90),(249,55),(247,109),
        (166,124),(161,160),(157,180),(161,204),(165,200),(165,227),(165,218),
        (221,124),(243,137),(246,150),(263,159),(270,154),(280,168),(273,172),
        (204,120),(163,216),(185,263),(230,281),(283,257),(296,216),(282,180),
        (204,277),(205,322),(175,349),(161,352),(185,385),(220,386),
        (250,283),(244,319),(215,354),(197,352),(222,381),(248,381)],
    5212: [
        (260,46),(237,70),(278,63),(248,83),(271,80),(225,116),(286,76),(298,105),
        (211,127),(181,115),(190,98),(207,92),(229,74),(226,99),(215,104),
        (300,143),(297,185),(278,205),(252,215),(235,203),(220,216),(230,228),
        (225,153),(160,232),(170,272),(222,295),(294,267),(303,217),(320,170),
        (165,292),(185,331),(179,370),(140,382),(166,392),(192,384),
        (266,294),(258,334),(251,373),(240,390),(270,393),(288,385)],
    5186: [
        (231,61),(212,79),(252,84),(219,94),(239,99),(188,114),(259,83),(265,110),
        (168,161),(136,147),(144,133),(162,130),(182,119),(183,136),(170,139),
        (275,146),(275,190),(249,207),(226,206),(214,192),(202,207),(211,217),
        (195,156),(147,234),(150,272),(198,289),(267,268),(281,216),(295,171),
        (149,297),(185,310),(199,363),(164,377),(188,383),(215,377),
        (237,291),(227,327),(239,371),(210,382),(234,393),(252,386)]
]

private func guides(_ id:Int,_ other:Int) -> Marks {
    var m = marks[id]!
    if min(id,other)==Take.idle && max(id,other)==5050 {
        // Swing the toes around the planted heels. Track each foot in
        // silhouette order as it turns through the front-facing view.
        m.removeLast(12)
        m += id==Take.idle ?
            [(171,289),(185,323),(205,347),(153,366),(167,373),(219,365),
             (246,300),(271,326),(265,360),(224,384),(251,391),(282,376),
             (200,313),(216,334),(229,333),(161,153),(178,131),(180,53),(214,42),(200,83)] :
            [(192,282),(204,319),(199,360),(185,380),(199,392),(217,391),
             (259,285),(250,312),(233,349),(225,365),(256,374),(281,367),
             (212,315),(220,330),(230,334),(168,147),(176,128),(191,75),(223,51),(240,92)]
    }
    if min(id,other)==5000 && max(id,other)==5050 {
        // When the shoulder turns away the hand disappears around the
        // belly. Its fingertips are occluded rather than dragged across it.
        m.replaceSubrange(8..<23,with:id==5050 ?
            [(165,146),(156,172),(154,206),(164,228),(176,247),
             (266,118),(265,161),(237,184),(203,189),(185,198),(197,207)] :
            [(163,123),(164,155),(169,179),(174,198),(173,220),
             (232,110),(250,134),(246,150),(234,151),(227,150),(235,158)])
        m += id==5050 ?
            [(146,303),(167,287),(185,283),(184,255),(190,121),(210,59),
             (199,69),(221,69),(215,77),(214,248),(207,220),(258,200)] :
            [(116,249),(154,237),(170,232),(166,228),(183,103),(241,57),
             (232,65),(253,66),(246,74),(229,244),(246,192),(286,175)]
    }
    return m
}
private func link(_ frames:[Int], _ poses:[Int:CGContext]) {
    let first = frames.first!, last = frames.last!
    for i in 1..<(frames.count-1) {
        autoreleasepool {
            let q = Float(i)/Float(frames.count-1)
            // A slight dip into the turn; toe contacts stay on the baseline.
            let t = 0.32*q + 0.68*smooth(q)
            let dip:Float = (first==Take.idle ? 5 : 2)*sin(.pi*q)
            let key = inbetween(poses[first]!,poses[last]!,first:guides(first,last),last:guides(last,first),t:t,followTurn:true) { p in
                Point(0,dip*smooth((349-p.y)/175))
            }
            save(key,frames[i])
        }
    }
}

@main
struct PrepareDance {
    static func main() throws {
        guard let gif = CGImageSourceCreateWithURL(input as CFURL,nil),
              CGImageSourceGetCount(gif)==Take.dance.count else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let references = Dictionary(uniqueKeysWithValues:[4,96,143].map {
            ($0,isolate(CGImageSourceCreateImageAtIndex(gif,$0,nil)!))
        })
        let art = try Character(resources:base,originalsOnly:true)
        let idle = surface()
        art.draw(Take.idle,in:box,on:idle)
        var keys = [Take.idle:idle]
        for i in Take.dance.indices {
            autoreleasepool {
                let raw = isolate(CGImageSourceCreateImageAtIndex(gif,i,nil)!)
                finishFeet(raw,references[4]!,i)
                finishTop(raw,i,references)
                feather(raw)
                let pose = stage(raw,i)
                let id = Take.dance[i]
                if marks[id] != nil { keys[id] = pose }
                save(pose.makeImage()!,id)
            }
        }
        let approach = Take.turn + [Take.dance.first!]
        let release = [Take.dance.last!] + Take.settle
        for route in [approach,release] {
            let mid = route.indices.first { $0>0 && keys[route[$0]] != nil }!
            link(Array(route[...mid]),keys)
            link(Array(route[mid...]),keys)
        }
    }
}
