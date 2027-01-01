import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

private let w = Take.stanceWidth, h = Take.stanceHeight
private let bounds = CGRect(x:0,y:0,width:w,height:h)
private let root = URL(fileURLWithPath:".")
private let target = root.appendingPathComponent("Boxing",isDirectory:true)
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

// Frame numbers follow the 09 reference, starting at zero. The camera moves
// and crops the subject, so the tracks are relative to a planted wide stance.
// The last component of each hand is the reach towards the lens (percent).
// The elbow tracks distinguish a horizontal hook from the same hand position
// on the way down. The gaze, head pitch and shoulder turn are independent.
private typealias V = SIMD3<Float>
private struct Track {
    let t:Int
    var crown, angles, left, right:V
    var elbows:SIMD4<Float>
    init(_ t:Int,_ x:Float,_ y:Float,_ z:Float,_ yaw:Float,_ pitch:Float,_ twist:Float,
         _ lx:Float,_ ly:Float,_ l:Float,_ a:Float,_ b:Float,
         _ rx:Float,_ ry:Float,_ r:Float,_ c:Float,_ d:Float) {
        self.t=t; crown=V(x,y,z); angles=V(yaw,pitch,twist)
        left=V(lx,ly,l); right=V(rx,ry,r); elbows = .init(a,b,c,d)
    }
}
private let keys:[Track] = [
 //      head centre    gaze,tilt,turn   left fist      elbow     right fist     elbow
 .init(-12,245, 83,  5, -9,  0, -8,    109,264,12, 137,208,   265,282,44, 320,214),
 .init( -9,246, 86, 24,  6,  3,  5,    118,228,43, 134,203,   293,247,48, 325,215),
 .init( -6,256, 98, 48, 27,  5, 21,    155,161,73, 149,193,   314,196,62, 333,204),
 .init( -3,272,107, 62, 48,  6, 31,    207,106,75, 163,172,   315,167,65, 329,197),
 // Guard, outside slip and roll across the body.
 .init(  0,278,113, 71, 59,  8, 38,    245, 95,66, 193,152,   310,167,62, 308,188),
 .init(  1,278,113, 71, 59,  8, 38,    245, 95,66, 193,152,   310,167,62, 308,188),
 .init(  2,277,132, 86, 38, 23, 44,    315,167,79, 241,180,   287,204,55, 304,206),
 .init(  3,271,143, 96, 33, 26, 39,    312,183,76, 242,201,   268,218,51, 304,222),
 .init(  4,263,154,105, 25, 31, 32,    300,193,75, 224,218,   251,223,56, 300,229),
 .init(  5,245,162,119, 14, 32, 16,    278,192,95, 205,231,   214,237,45, 292,230),
 .init(  6,208,162,120,-15, 31,-10,    184,236,48, 161,228,   224,209,89, 282,221),
 .init(  7,177,145,101,-37, 25,-30,    144,199,45, 153,222,   170,192,84, 240,209),
 .init(  8,160,117, 76,-50, 11,-43,    126,174,50, 151,195,   150,154,76, 211,189),
 .init(  9,160,117, 76,-50, 11,-43,    126,174,50, 151,195,   150,154,76, 211,189),
 .init( 10,164,100, 52,-38,  7,-20,    124,172,57, 148,193,   214,150,90, 268,184),
 // Open the chest before driving the right elbow across at shoulder height.
 .init( 11,173, 88, 20,-10, -3,  6,    154,140,57, 136,186,   270,140,55, 276,168),
 .init( 12,175, 88,  7,-15, -5, 13,    150,147,60, 136,188,   284,139,57, 272,156),
 .init( 13,168, 94, 11,-37,  1,  5,    139,156,54, 143,191,   305,127,60, 267,139),
 .init( 14,152,104, 37,-56,  5,-23,    126,164,48, 147,178,   248,117,95, 295,116),
 .init( 15,149,115, 66,-61,  9,-59,    129,176,34, 161,194,    49,170,85, 138,144),
 .init( 16,149,115, 66,-61,  9,-59,    129,176,34, 161,194,    49,170,85, 138,144),
 .init( 17,239,109, 74, 10, 12,-17,    134,108,57, 165,119,   242,205,74, 300,190),
 .init( 18,286,111, 53, 38, 14,  8,    218,103,83, 147, 96,   317,178,50, 316,196),
 .init( 19,305,126, 62, 55, 14, 62,    397,176,76, 312,154,   321,191,28, 308,202),
 .init( 20,305,130, 74, 52, 16, 52,    291,198,81, 235,195,   323,203,33, 314,209),
 .init( 21,294,122, 76, 40, 16, 33,    260,160,76, 198,170,   319,198,39, 308,198),
 .init( 22,294,122, 76, 40, 16, 33,    260,160,76, 198,170,   319,198,39, 308,198),
 // Rise on the other side, release and wind up the overhand.
 .init( 23,260, 89, 29,-21, -4,-28,    176,126,42, 165,154,   239,111,93, 290,173),
 .init( 24,249, 84,-12,-40,-11,-57,    172,148,21, 168,170,   207, 31,91, 236,115),
 .init( 25,250, 84,-10,-43, -8,-53,    171,144,22, 166,164,   202, 32,87, 237,116),
 .init( 26,263, 90, 11,-12,  0,-28,    159,132,25, 178,144,   208,159,82, 272,178),
 .init( 27,274, 94, 24,  8,  3,-13,    148,121,30, 184,133,   248,193,68, 308,188),
 .init( 28,284,100, 36, 21,  6, -3,    128,113,50, 177,122,   276,187,66, 320,183),
 .init( 29,290,105, 48, 42,  9, 42,    320,108,99, 229,101,   319,177,42, 311,185),
 .init( 30,301,121, 65, 52, 11, 62,    393,234,76, 315,192,   320,181,32, 314,189),
 .init( 31,301,121, 66, 53, 12, 59,    372,233,73, 294,200,   320,174,32, 313,188),
 .init( 32,238,111, 78, 13,  9, 21,    225,191,83, 166,201,   323,158,59, 299,158),
 .init( 33,171,101, 36,-30,  8,  9,    115,181,51, 126,194,   307,131,57, 262,137),
 .init( 34,144,109, 38,-58,  7,-19,    107,169,43, 145,179,   203,130,98, 286,122),
 .init( 35,130,133, 65,-66, 10,-54,    103,186,30, 142,202,    46,209,86, 122,175),
 .init( 36,130,141, 68,-70, 11,-59,    109,197,31, 142,214,    58,231,78, 138,222),
 .init( 37,134,138, 60,-62,  8,-41,    101,193,41, 131,212,   149,218,85, 225,194),
 .init( 38,146,108, 31,-49,  3,-15,    131,203,62, 122,195,   232,156,78, 255,147),
 .init( 39,158, 87, -8,-44,-10, 43,    248, 31,93, 193,104,   284,143,31, 269,152),
 .init( 40,159, 86,-10,-46,-11, 45,    250, 31,90, 198,101,   282,143,29, 269,153),
 .init( 41,160, 90,  4,-40, -5, 10,    168,158,80, 126,183,   280,123,59, 262,147),
 .init( 42,147,101, 35,-51,  0,-31,    117,174,41, 135,185,   142,143,99, 236,132),
 .init( 43,128,134, 61,-67,  9,-61,     99,185,25, 142,210,    44,231,78, 116,200),
 .init( 44,128,142, 66,-67, 11,-62,    105,191,23, 144,210,    53,238,76, 127,212),
 .init( 45,129,144, 66,-67, 11,-60,    105,192,25, 145,211,    62,239,74, 138,221),
 .init( 46,144,139, 72,-60, 11,-49,    103,188,32, 139,211,    99,229,76, 173,216),
 // Left hook passes the lens, both hands recoil and the right hand lifts.
 .init( 47,233,100, 57,  7,  3,-15,    107,141,38, 151,146,   242,196,76, 310,181),
 .init( 48,279, 98, 37, 20,  5, -5,    103,128,56, 164,134,   282,185,67, 310,175),
 .init( 49,301,111, 49, 45, 11, 29,    208, 69,99, 151, 89,   323,174,43, 322,188),
 .init( 50,314,138, 72, 61, 16, 65,    395,227,79, 319,186,   321,204,28, 315,214),
 .init( 51,314,139, 72, 61, 16, 63,    351,257,68, 288,201,   320,208,24, 315,216),
 .init( 52,306,139, 80, 58, 17, 58,    296,257,61, 254,205,   326,218,20, 316,220),
 .init( 53,280,112, 65, 16,  9, 15,    226,155,89, 165,141,   309,235,50, 311,202),
 .init( 54,251, 99, 45, -4,  7,-14,    191, 83,67, 142,122,   258,171,88, 305,204),
 .init( 55,251, 99, 45, -4,  7,-14,    191, 83,67, 142,122,   258,171,88, 305,204),
 .init( 56,244, 81, -7,-35,-12,-53,    160,148,31, 171,161,   231, 32,95, 262,120),
 .init( 57,245, 78,-13,-41,-10,-53,    157,138,25, 166,160,   198, 32,90, 240,112),
 .init( 58,245, 78,-13,-41,-10,-53,    157,138,25, 166,160,   198, 32,90, 240,112),
 .init( 59,277, 88,  7,  0,  2,-23,    164,111,43, 178,145,   265,196,75, 306,153),
 // Duck under the return: the crown, then the back, face the camera.
 .init( 60,317,143, 73, 61, 23, 61,    394,172,80, 311,156,   321,219,39, 315,230),
 .init( 61,319,149, 84, 64, 28, 64,    394,190,79, 313,168,   320,226,37, 312,229),
 .init( 62,299,207,122, 48, 67, 41,    295,277,60, 216,243,   340,256,44, 330,228),
 .init( 63,244,254,148, 10,146, 12,    177,288,47, 151,233,   310,286,43, 314,234),
 .init( 64,208,254,149,-19,143,-12,    136,269,42, 141,235,   267,291,53, 292,237),
 .init( 65,157,208,122,-45, 72,-35,    110,248,35, 123,222,   205,255,66, 261,226),
 .init( 66,135,131, 59,-63, 14,-59,     99,197,27, 144,208,   102,105,99, 190,176),
 .init( 67,150, 95, 17,-47, -5,-41,    111,180,37, 129,191,   164, 41,84, 219,119),
 .init( 68,164, 86,  0,-31, -6,-24,    112,172,43, 135,183,   202, 49,71, 257,121),
 .init( 69,167, 86, -4,-30, -7,-11,    116,166,72, 135,175,   226, 86,68, 267,133),
 .init( 70,164, 86,-12,-27, -6,  7,    135,176,87, 125,198,   268,138,34, 267,152),
 .init( 71,165, 85,-13,-27, -6, 12,    165,171,90, 134,201,   272,139,36, 266,151),
 .init( 72,162, 88, -5,-34, -4,  8,    128,176,76, 125,191,   283,135,49, 265,142),
 // Final pair of crosses. Continue the final downswing into the recovery.
 .init( 73,149, 98,  7,-46,  0,  3,    104,181,54, 134,188,   307,110,66, 260,126),
 .init( 74,143,104, 23,-55,  3,-17,    109,175,46, 136,187,   210, 92,99, 288,107),
 .init( 75,140,114, 43,-60,  8,-49,    105,178,32, 134,193,    78,125,95, 173,121),
 .init( 76,149,123, 59,-56,  8,-61,    126,180,28, 145,192,    43,186,77, 129,164),
 .init( 77,222, 93, 42,  0,  1,-10,    114,112,61, 160,123,   258,189,70, 305,165),
 .init( 78,283,109, 50, 38, 10, 39,    321,105,99, 231,105,   309,166,40, 303,185),
 .init( 79,295,115, 59, 45, 10, 51,    356,114,94, 269,110,   319,174,38, 305,190),
 .init( 80,310,145, 72, 62, 19, 62,    374,242,73, 295,201,   324,213,30, 323,215),
 .init( 82,296,154, 90, 47, 22, 45,    280,238,62, 220,210,   316,208,52, 317,208),
 .init( 85,252,117, 72, 12, 11,  9,    194,143,72, 175,205,   299,158,73, 309,214),
 .init( 87,236,108, 62, -6,  7, -8,    178,139,67, 151,198,   282,150,70, 306,203),
 .init( 90,238,101, 50,-12,  5,-14,    146,191,48, 133,201,   301,211,67, 316,204),
 .init( 93,244, 86, 12,-10,  1,-10,    110,253,17, 136,206,   275,273,49, 323,211),
 .init( 95,245, 83,  5, -9,  0, -8,    109,264,12, 137,208,   265,282,44, 320,214)
]

private func blend(_ a:Color,_ b:Color,_ t:Float) -> Color { a+(b-a)*t }
private func dot(_ p:V,_ q:V) -> Float { p.x*q.x+p.y*q.y+p.z*q.z }
private func length(_ p:V) -> Float { sqrt(dot(p,p)) }
private func unit(_ p:V) -> V { p / max(0.0001,length(p)) }
private func cross(_ p:V,_ q:V) -> V { V(p.y*q.z-p.z*q.y,p.z*q.x-p.x*q.z,p.x*q.y-p.y*q.x) }
private func xy(_ p:V) -> Point { Point(p.x,p.y) }
private func rad(_ degrees:Float) -> Float { degrees * .pi/180 }

// Smooth the fast reframing between blows. The centre of each shutter
// interval stays on the corresponding source tick, including the holds.
private func track(_ t:Float) -> Track {
    let i = keys.lastIndex(where:{Float($0.t)<=t}) ?? 0
    let lo = keys[i], hi = keys[min(i+1,keys.count-1)]
    let f = clamp((t-Float(lo.t))/Float(max(1,hi.t-lo.t)))
    let a = keys[max(0,i-1)], b = keys[min(i+2,keys.count-1)]
    let duration = Float(hi.t-lo.t)
    let pre = duration / Float(max(1,hi.t-a.t))
    let post = duration / Float(max(1,b.t-lo.t))
    var r = lo
    for k in [\Track.crown, \Track.angles, \Track.left, \Track.right] {
        let x = lo[keyPath:k], y = hi[keyPath:k]
        let m = (y-a[keyPath:k])*pre, n = (b[keyPath:k]-x)*post
        r[keyPath:k] = x+(y-x)*ease(f)+(m*(1-f)-n*f)*(f*(1-f))
    }
    r.elbows = lo.elbows+(hi.elbows-lo.elbows)*f
    return r
}

private func motion(_ t:Float) -> Track {
    var k = track(t)
    let a = track(t-1), b = track(t+1)
    let smoothing = 0.17*ease((t+10)/8)*ease((94-t)/9)
    k.crown += (a.crown+b.crown-2*k.crown)*smoothing
    k.angles += (a.angles+b.angles-2*k.angles)*smoothing
    k.elbows += (a.elbows+b.elbows-2*k.elbows)*(smoothing*0.53)
    return k
}

private struct Arm {
    let shoulder, elbow, fist:V
    let scale:Float

    // Close to a direction reversal the wrist can be travelling quickly
    // while the elbow barely moves. Integrate their paths independently.
    init(_ a:Arm, toward b:Arm, fraction f:Float) {
        shoulder=a.shoulder+(b.shoulder-a.shoulder)*f
        elbow=a.elbow+(b.elbow-a.elbow)*f
        fist=a.fist+(b.fist-a.fist)*f
        scale=a.scale+(b.scale-a.scale)*f
    }

    init(_ s:V,_ hand:V,_ guide:Point,_ side:Float,_ hip:V,_ head:V) {
        // Keep both bone lengths fixed. The camera loses depth, especially
        // on a folded guard. Search the possible wrist depths and the valid
        // circle of elbows for the closest unobstructed match to the track.
        let reach:Float = 174
        var delta = V(hand.x-s.x,hand.y-s.y,0)
        if length(delta)>reach { delta = unit(delta)*reach }
        let zMax = sqrt(max(0,reach*reach-dot(delta,delta)))
        let target = hand.z*0.01*zMax
        let rib = hip+(head-hip)*0.46
        func overlap(_ p:V) -> Float {
            let depth = max(0,109-length(p-hip),91-length(p-rib),62-length(p-head))
            return depth*depth
        }
        var best:Float = .infinity
        var joint = s, endpoint = s
        for i in 0...24 {
            let dz = zMax*Float(i)/24
            let vector = delta+V(0,0,dz)
            let span = length(vector)
            if span<40 { continue }
            let wrist = s+vector, dir = vector/span
            let along = (span*span+82*82-92*92)/(2*span)
            let pivot = s+dir*along
            let radius = sqrt(max(0,82*82-along*along))
            let first = unit(cross(dir,abs(dir.y)<0.85 ? V(0,1,0) : V(1,0,0)))
            let second = cross(dir,first)
            let penalty = 0.23*(dz-target)*(dz-target)+6*overlap(wrist)
            if penalty>best { continue }
            for j in 0..<72 {
                let angle = Float(j)*(.pi/36)
                let e = pivot + radius*(first*cos(angle)+second*sin(angle))
                let err = xy(e)-guide
                let inner = max(0,(rib.x-e.x)*side+30)
                let behind = max(0,s.z-e.z)
                let foldedBack = max(0,e.z-wrist.z-8)
                var cost = penalty+err.x*err.x+err.y*err.y
                cost += 0.50*inner*inner+0.22*behind*behind+0.48*foldedBack*foldedBack
                if cost>best { continue }
                cost += 8*overlap(e) + 5*overlap((wrist+e)*0.5)
                if cost<best { best=cost; joint=e; endpoint=wrist }
            }
        }
        shoulder=s; elbow=joint; fist=endpoint
        scale = 1+0.42*ease((endpoint.z-88)/135)
    }
}

private struct Rig {
    let hip, head, spine, chest, flank:V
    let gaze, ear, chin:V
    let left,right:Arm
    init(_ k:Track) {
        let centre = k.crown
        let bend = ease((centre.z-44)/102)
        let pelvis = V(225+(centre.x-225)*0.16,225+12*bend,0)
        let up = unit(centre-pelvis)
        // Rotate the shoulder girdle about the spine, independently of
        // where the head looks. On the low roll the back hides the bib.
        let roll = atan2(up.x,sqrt(up.y*up.y+up.z*up.z))
        let horizontal = V(cos(roll),-up.x*up.y/cos(roll),-up.x*up.z/cos(roll))
        let outward = cross(up,horizontal)
        let twist = rad(k.angles.z)
        let side = horizontal*cos(twist)-outward*sin(twist)
        let front = outward*cos(twist)+horizontal*sin(twist)
        spine=up; hip=pelvis; head=centre; chest=front; flank=side
        let yaw = rad(k.angles.x), pitch = rad(k.angles.y)
        let aim = V(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
        let localX = V(cos(yaw),0,-sin(yaw))
        let localY = cross(aim,localX)
        let bank = roll*0.54
        gaze=aim; ear=localX*cos(bank)+localY*sin(bank); chin=cross(aim,ear)
        let hub = pelvis+(centre-pelvis)*0.54+front*17
        let shoulders = side*60
        left = Arm(hub-shoulders,k.left,Point(k.elbows.x,k.elbows.y),-1,pelvis,centre)
        right = Arm(hub+shoulders,k.right,Point(k.elbows.z,k.elbows.w),1,pelvis,centre)
    }
}

// Orthographic depth rasterizer for the curved body and articulated limbs.
// A tapered segment is the envelope of all spheres along it. Solve for the
// nearest surface along each ray analytically, including the rounded ends.
private struct Depth {
    var z = [Float](repeating:-1000,count:w*h)
    mutating func segment(_ a:V,_ b:V,_ ra:Float,_ rb:Float,_ soft:Float=0) {
        let d = b-a, dr = rb-ra
        let x0 = max(1,Int(min(a.x-ra,b.x-rb))), x1 = min(w-2,Int(max(a.x+ra,b.x+rb))+1)
        let y0 = max(1,Int(min(a.y-ra,b.y-rb))), y1 = min(h-2,Int(max(a.y+ra,b.y+rb))+1)
        guard x1>=x0 && y1>=y0 else { return }
        let den = d.x*d.x+d.y*d.y-dr*dr
        let factor = den>0.0001 ? d.z/sqrt(den*(den+d.z*d.z)) : 0
        for j in y0...y1 {
            let y = Float(j)-a.y
            for i in x0...x1 {
                let x = Float(i)-a.x
                let c = ra*ra-x*x-y*y
                let k = x*d.x+y*d.y+ra*dr
                var t:Float = 0
                if den>0.0001 {
                    let q = k/den
                    let r2 = c+k*q
                    if r2<0 { continue }
                    t = clamp(q+factor*sqrt(r2))
                } else if c<0 || c+2*k-den>=0 && d.z+sqrt(c+2*k-den)>sqrt(c) {
                    t = 1
                }
                let disc = c+t*(2*k-den*t)
                if disc<0 { continue }
                let hit = a.z+t*d.z+sqrt(disc), index = j*w+i
                let old = z[index]
                let overlap = max(0,soft-abs(hit-old))
                z[index] = max(old,hit)+(soft>0 ? overlap*overlap/(4*soft) : 0)
            }
        }
    }
    mutating func arm(_ a:Arm) {
        let v = unit(a.fist-a.elbow)
        let wrist = a.fist-14*v
        let s = a.scale, r:Float = 22.5+(s-1)*5
        segment(a.shoulder,a.elbow,25,r)
        segment(a.elbow,wrist,r,15.5*s,11)
        segment(wrist,a.fist,14*s,17.5*s,4)
    }
    func normal(_ i:Int, radius:Int=1) -> V {
        let a = z[i]
        func slope(_ m:Int) -> Float {
            let l = z[i-m*radius], r = z[i+m*radius]
            if l < -500 && r < -500 { return 0 }
            if l < -500 { return (a-r)/Float(radius) }
            if r < -500 { return (l-a)/Float(radius) }
            return (l-r)*0.5/Float(radius)
        }
        return unit(V(slope(1),slope(w),1))
    }
}

// Keep the original stance's feet, iris, clenched hand and chest texture.
// Only the offline renderer needs the rig or any of these material lookups.
private struct Plates {
    let base, fist, belly, rest:CGContext
    init(_ art:Character) {
        func load(_ n:Int) -> CGContext {
            let c = surface()
            art.draw(1000+n,in:bounds,on:c)
            return c
        }
        base=load(320); fist=load(213); belly=load(329); rest=load(327)
    }
    private func gold(_ n:V,_ y:Float) -> Color {
        let lum = clamp(0.34+dot(n,V(-0.24,-0.52,0.36)))
        let high = ease((lum-0.68)/0.38)
        let low = ease((y-80)/222)
        let amber = blend(Color(176,87,14,255),Color(255,205,72,255),lum)
        return amber + high*Color(1,14,32,0) - low*Color(11,19,5,0)
    }

    private func bodyColor(_ p:V,_ n:V,_ rig:Rig,_ bib:UnsafePointer<Pixel>) -> Color {
        let v = p-rig.hip
        let rise = dot(v,rig.spine) - 0.21*max(0,rig.head.z)
        let facing = dot(v,rig.chest)
        let across = dot(v,rig.flank)
        var skin = gold(n,p.y)
        if rise<69 && facing>0 && rig.head.z<132 {
            // The bib is attached to the ribs. When the frog turns, its
            // far edge wraps around the flank and disappears from view.
            let u = atan2(across,facing)*89
            let d = sqrt(u*u/(84*84)+rise*rise/(59*59))
            if d<1.08 {
                let tex = sample(bib,251+u*0.68,235-rise*0.75)
                let strength = clamp(0.62+dot(n,V(-0.34,-0.26,0.25)))
                let cream = tex - (1-strength)*Color(54,47,38,0)
                skin = blend(skin,cream,1-ease((d-0.96)/0.11))
            }
        }
        let head = p-rig.head
        let fy = dot(head,rig.chin)
        let fz = dot(head,rig.gaze)
        if fz>26 && abs(fy-6)<6 && length(head)<48 && rig.gaze.z>0 {
            let x = dot(head,rig.ear)
            let dy = fy-6.5+0.004*x*x
            let mask = (1-ease((abs(x)-15)/7))*(1-ease((abs(dy)-0.32)/1.65))
            skin = blend(skin,Color(77,48,11,255),mask)
        }
        return skin
    }

    private func armColor(_ p:V,_ n:V,_ arm:Arm,_ paw:UnsafePointer<Pixel>) -> Color {
        let v = unit(arm.fist-arm.elbow)
        let d = (p-arm.fist)/arm.scale
        let along = dot(v,d)
        var color = gold(n,p.y)
        if along > -24 && length(d)<32 {
            let side = unit(cross(v,abs(v.y)<0.84 ? V(0,1,0) : V(1,0,0)))
            let u = dot(d,side)
            let y = dot(d,cross(side,v))
            let sampleX = 202-max(-10,min(10,along*0.62))
            let sampleY = 187+max(-10,min(10,y*0.63))
            let hand = sample(paw,sampleX,sampleY)
            let line = ease((along-1)/13)*max(0,cos(u*0.6))
            let light = dot(n,V(-0.12,-0.29,0.11))
            let shaded = hand + light*Color(60,53,32,0) - line*Color(18,15,8,0)
            color = blend(color,shaded,ease((along+22)/16))
        }
        return color
    }

    // The green eyes are independent spheres. Test them against the surface
    // before drawing, so the far eye disappears on a profile or a deep bow.
    private func eyes(_ rig:Rig,_ field:inout Depth,_ out:UnsafeMutablePointer<Pixel>) {
        guard rig.gaze.z > -0.37 else { return }
        let iris = pixels(fist)
        for sign:Float in [-1,1] {
            let centre = rig.head + rig.gaze*29.5 + rig.ear*(sign*27.4) - rig.chin*10
            for y in Int(centre.y)-12...Int(centre.y)+12 {
                for x in Int(centre.x)-12...Int(centre.x)+12 {
                    let d = Point(Float(x)-centre.x,Float(y)-centre.y)
                    let r = 123-d.x*d.x-d.y*d.y
                    if r<=0 { continue }
                    let i = y*w+x, z = centre.z+sqrt(r)
                    if field.z[i]>z { continue }
                    field.z[i] = z
                    let u = d.x-2.7-2*rig.gaze.x, v = d.y-1.7*rig.gaze.y
                    let s = sample(iris,190.3+max(-10,min(10,u*0.92)),80+v*0.91)
                    let shade = clamp((11-sqrt(r))/10)
                    let green = blend(s,Color(104,123,61,255),shade*0.84)
                    out[i] = byte(green)
                }
            }
        }
    }

    func render(_ t:Float) -> CGContext {
        let rig = Rig(motion(t))
        let c = surface(), out = pixels(c)
        let source = pixels(base), paw = pixels(fist), bib = pixels(belly)
        let axis = rig.head-rig.hip
        var body = Depth()
        let waist = rig.hip + axis*0.22
        let shoulders = rig.hip + axis*0.53
        let neck = rig.hip + axis*0.81
        body.segment(rig.hip,waist,91,87)
        body.segment(waist,shoulders,87,66,3)
        body.segment(shoulders,neck,66,46,3)
        body.segment(neck,rig.head,46,45,3)
        for j in 0..<h {
            let y = Float(j)
            let shift = (xy(rig.hip)-Point(225,225))*(1-ease((y-265)/78))
            for i in 0..<w {
                let index = j*w+i
                if j>=345 {
                    out[index] = source[index]
                    continue
                }
                let p = V(Float(i),y,body.z[index])
                if p.z > -500 {
                    let n = body.normal(index,radius:5)
                    // At the bottom of the roll the back and nape face
                    // the lens. Use a continuous lighting normal across
                    // those overlapping volumes instead of concentric seams.
                    let bend = ease((rig.head.z-98)/36)
                    let fromHead = p-rig.head
                    let distance = sqrt(fromHead.x*fromHead.x+fromHead.y*fromHead.y)
                    let sky = unit(V(p.x-rig.hip.x,p.y-rig.hip.y,68))
                    let crest = unit(V(fromHead.x,fromHead.y,20))
                    let rounded = sky+(crest-sky)*(1-ease((distance-33)/24))
                    let normal = unit(n+(rounded-n)*bend)
                    let occlusion = bend*ease((fromHead.y+5)/34)*(1-ease((distance-35)/31))
                    let color = bodyColor(p,normal,rig,bib)
                    out[index] = byte(color - occlusion*Color(28,27,10,0))
                } else if y-shift.y>=265 {
                    out[index] = byte(sample(source,p.x-shift.x,y-shift.y)*ease((y-shift.y-265)/6))
                }
            }
        }
        eyes(rig,&body,out)
        // A short, symmetric shutter follows fast strikes. Reuse the same
        // body and eyes at every subframe to keep the expression crisp.
        let previous = Rig(motion(t-1)), next = Rig(motion(t+1))
        let span = max(length(previous.left.fist-next.left.fist),
                       length(previous.right.fist-next.right.fist))
        let shutter = 0.155*ease((span-55)/98)*ease((t+1)/2)*ease((81-t)/2)
        let steps = Int(ceil(shutter*span/6))
        if steps == 0 {
            paintArms(rig.left,rig.right,body,c,paw)
        } else {
            var sum = [Color](repeating:.zero,count:w*345)
            var total:Float = 0
            for step in -steps...steps {
                let neighbour = step<0 ? previous : next
                let u = Float(abs(step))/Float(steps)
                let fraction = shutter*u
                let weight = 1-0.74*u*u
                let snapshot = surface(), dst = pixels(snapshot)
                dst.update(from:out,count:sum.count)
                paintArms(Arm(rig.left,toward:neighbour.left,fraction:fraction),
                          Arm(rig.right,toward:neighbour.right,fraction:fraction),body,snapshot,paw)
                for i in sum.indices { sum[i] += weight*Color(dst[i]) }
                withExtendedLifetime(snapshot) {}
                total += weight
            }
            for i in sum.indices { out[i] = byte(sum[i]/total) }
        }
        soften(c)
        return c
    }

    private func paintArms(_ first:Arm,_ second:Arm,_ body:Depth,_ c:CGContext,
                           _ paw:UnsafePointer<Pixel>) {
        var left=Depth(), right=Depth()
        left.arm(first); right.arm(second)
        let out=pixels(c)
        // Depth, not the sign of the head turn, determines which arm is in
        // front. A short contact shadow falls only on visible skin.
        for j in 1..<345 {
            for i in 1..<(w-1) {
                let index=j*w+i
                let d = body.z[index]
                let l = left.z[index], r = right.z[index]
                let z = max(l,r)
                if z > -500 && z>d {
                    let arm = l>r ? first : second
                    let normal = l>r ? left.normal(index) : right.normal(index)
                    let p = V(Float(i),Float(j),z)
                    let color = armColor(p,normal,arm,paw)
                    // Blend only at the shoulder socket, never across the
                    // silhouette of a fist crossing the belly or the eyes.
                    let root = 1-ease((length(p-arm.shoulder)-24)/27)
                    let seam = root*(1-ease((z-d)/33))
                    let socket = Color(out[index])-seam*Color(14,18,7,0)
                    out[index] = byte(blend(color,socket,seam))
                } else if d > -500 && j>13 && i>7 {
                    var shade:Float = 0
                    for k in [3,6,9,12] {
                        let q = index-k*w-k/2
                        shade += ease((max(left.z[q],right.z[q])-d)/31)
                    }
                    out[index] = byte(Color(out[index])*(Color(repeating:1)-shade*Color(0.043,0.055,0.062,0)))
                }
            }
        }
    }
    // Match the edges of the camera-derived stance without resampling feet.
    private func soften(_ c:CGContext) {
        let temp = surface(), row = pixels(temp), out = pixels(c)
        for i in w..<(w*345) {
            row[i] = byte((Color(out[i-1])+2*Color(out[i])+Color(out[i+1]))*0.25)
        }
        for i in (2*w)..<(w*344) {
            out[i] = byte((Color(row[i-w])+2*Color(row[i])+Color(row[i+w]))*0.25)
        }
        withExtendedLifetime(temp) {}
    }
}

@main
private struct PrepareBoxing {
    static func main() throws {
        try FileManager.default.createDirectory(at:target,withIntermediateDirectories:true)
        let plates = Plates(try Character(resources:root,originalsOnly:true))
        // Number the lifts separately from the main clip to keep the 81
        // timing keys stable if the entry or recovery is edited later.
        for i in -12...95 {
            let key = i < 0 ? 7116+i : (i<=80 ? 7000+i : 7040+i)
            autoreleasepool { save(plates.render(Float(i)),key) }
        }
        let rest = plates.rest, wide = plates.render(-12)
        let starting:Marks = [(252,41),(222,66),(279,75),(245,89),(170,150),(313,162),
                             (127,210),(107,261),(324,226),(264,291),(223,175),(229,292),
                             (147,300),(331,326),(138,346),(85,358),(315,354),(371,381)]
        let ending:Marks = [(245,40),(213,73),(267,77),(238,89),(176,142),(296,147),
                           (136,201),(109,264),(317,212),(265,282),(224,174),(226,284),
                           (136,295),(316,319),(129,343),(77,356),(310,352),(367,380)]
        func join(_ key:Int,_ t:Float) {
            let layer = surface()
            let frame = inbetween(rest,wide,first:starting,last:ending,t:t)
            layer.draw(frame,in:bounds)
            save(layer,key)
        }
        for i in 1...3 { join(7100+i,Float(i)/4) }
        for i in 1...5 { join(7135+i,1-Float(i)/6) }
        print("Prepared 09 · 81 boxing poses + 35 transition frames")
    }
}
