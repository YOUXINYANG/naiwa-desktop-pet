import Foundation
import CoreGraphics

// Shared by the offline pose renderers. Stage coordinates start at the top left.
typealias Point = SIMD2<Float>
typealias Color = SIMD4<Float>
private let width = Take.stanceWidth, height = Take.stanceHeight
private let space = CGColorSpace(name: CGColorSpace.sRGB)!
typealias Marks = [(Int, Int)]

private struct Track {
    let location, delta: Point
}

// Locally fit translation, rotation and uniform scale to the tracked points.
// One displacement field drives both lookups, so the eyes, palm and toe tips
// meet at the same location before mixing the two premultiplied samples.
private func displacement(_ p: Point, _ tracks: [Track]) -> Point {
    var weight: Float = 0, radius: Float = 0
    var center = Point.zero, drift = Point.zero, fit = Point.zero
    for k in tracks {
        let q = k.location - p
        let d = k.delta
        let r = q.x*q.x + q.y*q.y
        let a = 1 / (r + 25)
        let w = a*a
        weight += w
        radius += w*r
        center += w*q
        drift += w*d
        fit += w*Point(q.x*d.x + q.y*d.y, q.x*d.y - q.y*d.x)
    }
    let mean = drift / weight
    fit -= Point(center.x*mean.x + center.y*mean.y, center.x*mean.y - center.y*mean.x)
    let slope = fit / max(1e-8, radius - (center.x*center.x + center.y*center.y)/weight)
    return mean - Point(slope.x*center.x - slope.y*center.y, slope.x*center.y + slope.y*center.x)/weight
}

typealias Pixel = SIMD4<UInt8>
private func read(_ pixels: UnsafePointer<Pixel>, _ p: Point) -> Color {
    guard p.x >= 0, p.x < Float(width-1), p.y >= 0, p.y < Float(height-1) else { return .zero }
    let x = Int(p.x), y = Int(p.y), i = y*width + x
    let u = p.x-Float(x), v = p.y-Float(y)
    let above = (1-u)*Color(pixels[i]) + u*Color(pixels[i+1])
    let below = (1-u)*Color(pixels[i+width]) + u*Color(pixels[i+width+1])
    return (1-v)*above + v*below
}

func surface() -> CGContext {
    CGContext(data:nil, width:width, height:height, bitsPerComponent:8, bytesPerRow:width*4,
              space:space, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
}

// Where a limb reveals the background, blending the two alpha masks leaves a
// translucent second contour. Measure signed distance to each registered edge
// and reconstruct just one silhouette, including its antialiasing band.
private func contour(_ layer: [Color]) -> [Float] {
    var d = [Float](repeating: 1000, count: width*height)
    for i in width+1..<(width*(height-1)-1) {
        let a = layer[i].w
        if a > 1 && a < 254 {
            d[i] = abs(a/255 - 0.5) * 2
        } else if abs(a-layer[i-1].w) > 127 || abs(a-layer[i+1].w) > 127 ||
                  abs(a-layer[i-width].w) > 127 || abs(a-layer[i+width].w) > 127 {
            d[i] = 0.5
        }
        d[i] = min(d[i], 1 + min(d[i-1],d[i-width]), 1.4142 + min(d[i-width-1],d[i-width+1]))
    }
    for i in (width+1..<(width*(height-1)-1)).reversed() {
        d[i] = min(d[i], 1 + min(d[i+1],d[i+width]), 1.4142 + min(d[i+width-1],d[i+width+1]))
    }
    for i in d.indices where layer[i].w < 127.5 { d[i] = -d[i] }
    return d
}

// A turning subject can move a palm past its own shoulder or a toe past
// the other ankle. Trace a short step along the landmark paths at a time
// so the inverse map stays smooth even as the relative angles change.
private func follow(_ p:Point,_ tracks:[Track],_ distance:Float) -> Point {
    let steps = max(1,Int(ceil(abs(distance)*12)))
    let step = distance/Float(steps)
    var point = p
    for s in 0..<steps {
        let position = Float(s)*step
        var total:Float = 0, velocity = Point.zero
        for track in tracks {
            let v = track.location + position*track.delta - point
            let a = 1/(v.x*v.x + v.y*v.y + 160)
            let strength = a*a*a
            velocity += strength*track.delta
            total += strength
        }
        point += velocity*(step/total)
    }
    return point
}

func inbetween(_ left: CGContext, _ right: CGContext, first: Marks, last: Marks,
                t: Float, followTurn: Bool = false, offset: ((Point) -> Point)? = nil) -> CGImage {
    precondition(first.count == last.count)
    let tracks = zip(first,last).map { a,b -> Track in
        let origin = Point(Float(a.0),Float(a.1))
        let delta = Point(Float(b.0),Float(b.1)) - origin
        return Track(location: origin + t*delta, delta:delta)
    }
    let out = surface()
    let src = left.data!.assumingMemoryBound(to:Pixel.self)
    let dst = right.data!.assumingMemoryBound(to:Pixel.self)
    let pixels = out.data!.assumingMemoryBound(to:Pixel.self)
    let mix = t*t*(3 - 2*t)
    var a = [Color](repeating: .zero, count: width*height)
    var b = a
    for y in 0..<height {
        for x in 0..<width {
            var p = Point(Float(x),Float(y))
            if let offset { p -= offset(p) }
            if followTurn {
                if p.x<60 || p.x>367 || p.y<15 { continue }
                a[y*width+x] = read(src, follow(p,tracks,-t))
                b[y*width+x] = read(dst, follow(p,tracks,1-t))
                continue
            }
            let move = displacement(p, tracks)
            a[y*width+x] = read(src, p-t*move)
            b[y*width+x] = read(dst, p+(1-t)*move)
        }
    }
    withExtendedLifetime((left,right)) {}
    let da = contour(a), db = contour(b)
    for i in a.indices {
        let d = (1-t)*da[i] + t*db[i]
        if d <= -1 { continue }
        // Prefer the unobscured sample where a soft matte meets solid skin.
        let wa = (1-mix) * min(1, max(0.01, (da[i]+0.5)/8))
        let wb = mix * min(1, max(0.01, (db[i]+0.5)/8))
        let color = wa*a[i] + wb*b[i]
        if color.w < 0.01 { continue }
        let alpha = min(1, 0.5 + d*0.5)
        let result = color * (255*alpha / color.w)
        pixels[i] = Pixel(clamping: SIMD4<Int>(result.rounded(.toNearestOrEven)))
    }
    return out.makeImage()!
}
