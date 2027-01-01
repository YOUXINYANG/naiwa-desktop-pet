import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// The original transparent WebP contains only the seated loop. Work offline
// on exactly the same stage and foot baseline as the existing standing shot.
private let w = Take.stanceWidth, h = Take.stanceHeight
private let stage = CGRect(x:0,y:0,width:w,height:h)
private let root = URL(fileURLWithPath:".")
private let input = root.appendingPathComponent("../动作选片/奶蛙Hub五个动作/原动图/14-敲键盘.webp")
private let output = root.appendingPathComponent("Typing",isDirectory:true)

private func write(_ frame: CGImage, key: Int) {
    let url = output.appendingPathComponent(Take.name(key))
    let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,frame,nil)
    precondition(CGImageDestinationFinalize(dest))
}

private func deskFrame(_ source: CGImageSource, _ n: Int) -> CGContext {
    let frame = CGImageSourceCreateImageAtIndex(source,n,[kCGImageSourceShouldCache:false] as CFDictionary)!
    precondition(frame.width == 640 && frame.height == 640)
    let canvas = surface()
    canvas.interpolationQuality = .high
    canvas.draw(frame,in:CGRect(x:-36,y:-51,width:512,height:512))
    return canvas
}

// Pairs follow crown, eyes, jaw, shoulders, wrists, elbow, belly, pelvis,
// knee, ankle and toe contacts. The computer and stool never enter this fit.
private let standing: Marks = [
    (212,36),(181,51),(177,58),(204,58),(193,58),(214,58),(204,68),(176,75),(196,76),
    (186,100),(178,131),(250,59),(268,97),(287,140),(305,180),(309,227),(290,267),
    (156,161),(144,174),(133,192),(146,186),(134,203),(144,222),
    (236,140),(235,167),(263,195),(246,207),(198,193),(196,218),
    (171,190),(158,205),(159,216),(172,225),(185,222),(182,200),
    (182,135),(143,229),(158,262),(185,285),(222,293),(271,283),
    (172,293),(177,311),(198,347),(214,347),(153,366),(170,374),(222,367),
    (226,295),(230,310),(256,358),(271,358),(280,374),(224,383),(247,393),(278,384)
]
private let seated: Marks = [
    (269,81),(236,96),(232,105),(251,106),(241,106),(261,106),(251,116),(230,125),(248,125),
    (247,149),(239,169),(312,109),(331,141),(351,185),(365,230),(363,267),(343,294),
    (223,189),(203,192),(187,200),(187,205),(159,212),(174,215),
    (282,169),(273,196),(308,207),(283,225),(222,203),(220,218),
    (196,207),(185,214),(185,219),(195,220),(205,219),(204,211),
    (249,170),(209,246),(217,265),(227,283),(241,294),(299,309),
    (200,284),(202,302),(215,341),(232,336),(174,362),(188,365),(241,347),
    (238,283),(235,303),(247,350),(263,350),(272,359),(207,380),(229,388),(256,372)
]

private func mask(_ points: Marks) -> CGContext {
    let c = surface()
    c.beginPath()
    c.addLines(between:points.map { CGPoint(x:$0.0,y:h-$0.1) })
    c.closePath()
    c.setShouldAntialias(false)
    c.setFillColor(gray:1,alpha:1)
    c.fillPath()
    return c
}

// The hands hide part of the keyboard and the thigh covers the seat. Only
// separate the visible rigid parts. Keep a small underlap behind the frog so
// the edge stays connected while the furniture slides into position.
private func layers(_ reference: CGContext) -> (CGContext,CGImage,CGImage) {
    let deskMask = mask([(40,100),(146,100),(151,218),(182,218),(186,222),(222,222),
                         (227,226),(238,229),(239,242),(199,244),(173,264),(173,371),
                         (204,376),(204,399),(40,399)])
    let seatMask = mask([(262,348),(274,315),(285,313),(303,306),(325,304),
                         (336,302),(345,296),(380,295),(380,399),(276,399),(276,348)])
    let body = surface(), table = surface(), stool = surface()
    func data(_ c: CGContext) -> UnsafeMutablePointer<Pixel> { c.data!.assumingMemoryBound(to:Pixel.self) }
    let src = data(reference), dm = data(deskMask), sm = data(seatMask)
    let b = data(body), d = data(table), s = data(stool)
    for i in 0..<w*h {
        let x = i%w, y = i/w
        if dm[i].w != 0 {
            d[i] = src[i]
            if x >= 208 && y >= 218 && y <= 244 {
                b[i] = src[y*w+241]
            }
        } else if sm[i].w != 0 {
            s[i] = src[i]
        } else {
            b[i] = src[i]
        }
    }
    // The underside of the seat is revealed before the hips arrive.
    for y in 295...320 {
        for x in 265...344 {
            let dx = Double(x-315)/50, dy = Double(y-308)/13
            if dx*dx + dy*dy < 1 && (s[y*w+x].w == 0 || y < 312) {
                s[y*w+x] = src[(307+(y-295)/2)*w+340]
            }
        }
    }
    // The front leg is mostly occluded in the seated photo. Give it a
    // continuous edge while it is visible sliding in behind the foot.
    for y in 312...358 {
        let x0 = 266-(y-312)/5
        for x in x0..<x0+13 { s[y*w+x] = src[(y+4)*w+(289-(y-312)/5)+(x-x0)] }
    }
    withExtendedLifetime((reference,deskMask,seatMask)) {}
    return (body,table.makeImage()!,stool.makeImage()!)
}

private func ramp(_ u: Float) -> Float {
    let t = min(1,max(0,u))
    return t*t*(3 - 2*t)
}

private func sitFrame(_ f: Float, _ idle: CGContext, _ pieces: (CGContext,CGImage,CGImage)) -> CGImage {
    let t = ramp(f)
    // Lift both hands above the leading edge of the desk on the way to
    // the keys. The same arc in reverse clears the laptop when getting up.
    let reach = 4*t*(1-t)
    let figure = inbetween(idle, pieces.0, first:standing,last:seated,t:t) { p in
        let hands = ramp((p.y-125)/65) * ramp((273-p.y)/55) * ramp((289-p.x)/90)
        return Point(-reach*hands*9,-reach*hands*12)
    }
    let c = surface()
    let chair = ramp(f/0.72), desk = ramp((f-0.04)/0.82)
    c.interpolationQuality = .high
    c.setAlpha(CGFloat(chair))
    c.draw(pieces.2,in:stage.offsetBy(dx:CGFloat((1-chair)*36),dy:0))
    c.setAlpha(1)
    c.draw(figure,in:stage)
    c.setAlpha(CGFloat(desk))
    c.draw(pieces.1,in:stage.offsetBy(dx:CGFloat((desk-1)*34),dy:0))
    return c.makeImage()!
}

@main
struct PrepareTyping {
    static func main() throws {
        let art = try Character(resources:root, originalsOnly:true)
        guard let source = CGImageSourceCreateWithURL(input as CFURL,nil),
              CGImageSourceGetCount(source) == Take.desk.count else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        for (index,key) in Take.desk.enumerated() {
            autoreleasepool { write(deskFrame(source,index).makeImage()!,key:key) }
        }
        let idle = surface()
        art.draw(Take.idle,in:stage,on:idle)
        let pieces = layers(deskFrame(source,0))
        for i in 1..<(Take.sit.count-1) {
            let fraction = Float(i)/Float(Take.sit.count-1)
            write(sitFrame(fraction,idle,pieces),key:Take.sit[i])
        }
        print("Prepared \(Take.desk.count) typing frames and \(Take.sit.count-2) reversible sit frames.")
    }
}
