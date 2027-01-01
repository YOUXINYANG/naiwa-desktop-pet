import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Offline video preparation. Read only the video track, with one fixed crop
// for the entire shot. No optical flow, joint rig, geometry changes or retiming.
@main struct Prepare {
    static func main() async throws {
        guard CommandLine.arguments.count == 3 else { throw CocoaError(.fileReadInvalidFileName) }
        let movie = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
        let dst = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory:true)
        let tracks = try await movie.loadTracks(withMediaType:.video)
        guard let track = tracks.first, try await track.load(.naturalSize) == CGSize(width:480,height:600),
              try await track.load(.nominalFrameRate) == Float(Take.fps) else { throw CocoaError(.fileReadCorruptFile) }
        let reader = try AVAssetReader(asset:movie)
        let output = AVAssetReaderTrackOutput(track:track,
            outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        try FileManager.default.createDirectory(at:dst,withIntermediateDirectories:true)
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
        var remaining = Take.resources
        while let sample = output.copyNextSampleBuffer() {
            let n = Int((sample.presentationTimeStamp.seconds * Double(Take.fps)).rounded())
            if n > Take.main.upperBound { break }
            guard Take.resources.contains(n) else { continue }
            guard remaining.remove(n) != nil, let im = CMSampleBufferGetImageBuffer(sample) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try autoreleasepool {
                CVPixelBufferLockBaseAddress(im,.readOnly)
                defer { CVPixelBufferUnlockBaseAddress(im,.readOnly) }
                let data = CVPixelBufferGetBaseAddress(im)!.assumingMemoryBound(to:UInt8.self)
                let frame = matte(data, stride: CVPixelBufferGetBytesPerRow(im))
                let url = dst.appendingPathComponent(Take.name(n))
                guard let encoder = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)
                    else { throw CocoaError(.fileWriteUnknown) }
                CGImageDestinationAddImage(encoder,frame,nil)
                guard CGImageDestinationFinalize(encoder) else { throw CocoaError(.fileWriteUnknown) }
            }
        }
        reader.cancelReading()
        guard remaining.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        print("Decoded \(Take.resources.count) original frames at \(Take.fps) fps")
    }

    // Key the near-white studio backdrop from the exterior only. This keeps
    // teeth and eye highlights opaque even when brighter than the backdrop.
    static func matte(_ src: UnsafePointer<UInt8>, stride: Int) -> CGImage {
        let w = Take.width, h = Take.height, count = w*h
        var background = [Bool](repeating:false,count:count)
        var blue = [Int](repeating:0,count:count)
        var queue = [Int]()
        queue.reserveCapacity(count)
        let context = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
            space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        let rgba = context.data!.assumingMemoryBound(to:UInt8.self)
        for y in 0..<h {
            let row = src.advanced(by:(y+27)*stride + 48*4)
            for x in 0..<w {
                let i = x+y*w, p = 4*i
                let r = Int(row[4*x+2]), g = Int(row[4*x+1]), b = Int(row[4*x])
                rgba[p] = UInt8(r)
                rgba[p+1] = UInt8(g)
                rgba[p+2] = UInt8(b)
                rgba[p+3] = 255
                blue[i] = b
                let ground = y > 475
                let pale = b > (ground ? 137 : 180) && max(r,g)-b < (ground ? 42 : 19)
                background[i] = pale || (ground && b > 164) || b > 227
            }
        }
        var outside = [Bool](repeating:false,count:count)
        func visit(_ j:Int) {
            if !outside[j] && background[j] { outside[j] = true; queue.append(j) }
        }
        visit(0)
        var k = 0
        while k < queue.count {
            let i = queue[k]; k += 1
            if i%w > 0 { visit(i-1) }
            if i%w < w-1 { visit(i+1) }
            if i >= w { visit(i-w) }
            if i < count-w { visit(i+w) }
        }
        // Drop isolated flecks of the floor shadow and compression noise.
        // The torso, head and both feet are one connected foreground object.
        queue.removeAll(keepingCapacity:true)
        var figure = [Bool](repeating:false,count:count)
        func connect(_ j:Int) {
            if !outside[j] && !figure[j] { figure[j] = true; queue.append(j) }
        }
        connect(h/2*w + w/2)
        k = 0
        while k < queue.count {
            let i = queue[k]; k += 1
            if i%w > 0 { connect(i-1) }
            if i%w < w-1 { connect(i+1) }
            if i >= w { connect(i-w) }
            if i < count-w { connect(i+w) }
        }
        precondition(queue.count > 70000 && queue.count < count*3/4)
        for i in 0..<count { outside[i] = !figure[i] }
        // Refine a narrow border using the local foreground and white point.
        // Interior pixels retain their original decoded RGB triplets.
        for i in 0..<count {
            let p = i*4
            if outside[i] || i < 3*w || i >= count-3*w || i%w < 3 || i%w >= w-3 {
                rgba[p] = 0; rgba[p+1] = 0; rgba[p+2] = 0; rgba[p+3] = 0
                continue
            }
            let floor = i/w > 475
            let white = floor ? 200 : 247
            var minB = blue[i], edge = false
            for dy in -3...3 {
                for dx in -3...3 where dx*dx+dy*dy <= 10 {
                    let j = i+dy*w+dx
                    if outside[j] { edge = true } else { minB = min(minB,blue[j]) }
                }
            }
            if edge {
                let value = Double(white-blue[i]) / Double(max(white-minB,1))
                let alpha = max(0, min(1, (value-0.10)/0.84))
                let spill = Int((1-alpha)*Double(white))
                let a = Int((alpha*255).rounded())
                for j in 0...2 { rgba[p+j] = UInt8(min(a,max(0,Int(rgba[p+j])-spill))) }
                rgba[p+3] = UInt8(a)
            }
        }
        return context.makeImage()!
    }
}
