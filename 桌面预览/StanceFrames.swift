import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Video-only preparation. Coordinates refer to the 620 x 540 crop in
// prepare-stance.command. Every pose is a single complete frame.
private let w = 620
private let h = 540
private let padded = 584
private let pixels = w * h
private struct Foot {
  let donor, dx, dy: Int
}

// Only the very bottom of the picture is missing. Continue the toe silhouettes
// from the closest complete foot. The donors move by whole pixels, never warp.
private func rightFoot(_ n: Int) -> Foot? {
  if n < 10 {
    let steps = [(5, 4), (5, 4), (5, 3), (5, 3), (4, 3), (4, 3), (4, 2), (4, 2), (3, 2), (3, 2)]
    let p = steps[n]
    return Foot(donor: 14, dx: p.0, dy: p.1)
  }
  if n >= 323 {
    let steps = [(2, 3), (5, 7), (7, 10), (7, 10), (9, 14), (9, 18), (10, 22), (11, 26)]
    let p = steps[min(7, n - 323)]
    return Foot(donor: 322, dx: p.0, dy: p.1)
  }
  return nil
}

// Anchor to the floor, correcting for the slight camera approach at the end.
// The same uniform scale and translation applies to the entire subject.
private func framing(_ frame: Int) -> (CGFloat, CGFloat) {
  let markers: [(Int, CGFloat, CGFloat)] = [
    (0, 541, 1.096), (15, 537, 1.096), (50, 535, 1.096), (120, 530, 1.096),
    (169, 529, 1.096), (175, 529, 1.096), (182, 531, 1.096), (260, 529, 1.096),
    (300, 532, 1.096), (316, 530, 1.096), (320, 535, 1.09), (322, 538, 1.08),
    (323, 541, 1.073), (324, 545, 1.066), (325, 548, 1.057), (326, 548, 1.057),
    (327, 552, 1.048), (328, 556, 1.037), (329, 560, 1.026), (330, 564, 1.015),
  ]
  for (a, b) in zip(markers, markers.dropFirst()) where frame <= b.0 {
    let t = CGFloat(frame - a.0) / CGFloat(b.0 - a.0)
    return (a.1 + t * (b.1 - a.1), a.2 + t * (b.2 - a.2))
  }
  let last = markers.last!
  return (last.1, last.2)
}

// Match the daylight shot to the warmer studio palette of the idle and short
// laugh. Use one continuous transform for the entire take, so a change of pose
// cannot shift the white point. Work in straight sRGB and leave alpha intact.
private func matchStudioColors(_ image: CGContext) {
  let pixels = image.data!.assumingMemoryBound(to: UInt8.self)
  func ramp(_ value: Double, _ low: Double, _ high: Double) -> Double {
    let t = max(0, min(1, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)
  }
  for y in 0..<image.height {
    for x in 0..<image.width {
      let i = y * image.bytesPerRow + x * 4
      let alpha = Double(pixels[i + 3]) / 255
      guard alpha > 0 else { continue }
      let r = Double(pixels[i]) / alpha
      let g = Double(pixels[i + 1]) / alpha
      let b = Double(pixels[i + 2]) / alpha
      // The green eyes, teeth, cream belly and yellow skin have different
      // red/blue separation. Ease between them instead of thresholding edges.
      let yellow = r - b
      let warm = ramp(yellow, 8, 52) * ramp(r - g, -16, 0)
      let skin = ramp(yellow, 50, 99)
      let lift = warm * ramp(r, 74, 173) * (0.115 + 0.305 * skin)
      let red = r + (255 - r) * lift
      let green = g - max(0, g - 111) * warm * (0.06 + 0.12 * skin)
      let blue = max(0, b - yellow * warm * (0.28 + 0.08 * skin))
      pixels[i] = UInt8(clamping: Int((red * alpha).rounded()))
      pixels[i + 1] = UInt8(clamping: Int((green * alpha).rounded()))
      pixels[i + 2] = UInt8(clamping: Int((blue * alpha).rounded()))
    }
  }
}

@main
struct StanceFrames {
  static func main() throws {
    let rgb = try Data(contentsOf: URL(fileURLWithPath: "prep.rgb"), options: .mappedIfSafe)
    let path = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    precondition(rgb.count == Take.stanceSource.count * pixels * 3)
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    nonisolated func mask(_ n: Int) throws -> [UInt8] {
      let d = try Data(contentsOf: URL(fileURLWithPath: "masks/\(n).gray"))
      guard d.count == pixels else { throw CocoaError(.fileReadCorruptFile) }
      return Array(d)
    }
    func surface(_ width: Int, _ height: Int) -> CGContext {
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    try rgb.withUnsafeBytes { buffer in
      let bytes = buffer.bindMemory(to: UInt8.self)
      for (n, key) in Take.stanceSource.enumerated() {
        try autoreleasepool {
          let alpha = try mask(n)
          let canvas = surface(w, padded)
          let rgba = canvas.data!.assumingMemoryBound(to: UInt8.self)
          for i in 0..<pixels {
            let a = Int(alpha[i])
            if a == 0 { continue }
            let start = (pixels * n + i) * 3
            for c in 0..<3 { rgba[i * 4 + c] = UInt8((Int(bytes[start + c]) * a + 127) / 255) }
            rgba[i * 4 + 3] = UInt8(a)
          }
          func continueToes(_ foot: Foot, _ xs: Range<Int>) throws {
            let donor = try mask(foot.donor)
            let start = foot.dy < 6 ? 535 : 526
            for y in start..<(h + foot.dy) {
              let blend = min(1, Double(y - start + 1) / Double(h - start))
              for x in xs {
                let q = (y - foot.dy) * w + x - foot.dx
                let p = (y * w + x) * 4
                let a = Int(donor[q])
                for c in 0..<4 {
                  let v =
                    c == 3 ? a : (Int(bytes[3 * (pixels * foot.donor + q) + c]) * a + 127) / 255
                  rgba[p + c] = UInt8(
                    clamping: Int((Double(rgba[p + c]) * (1 - blend) + Double(v) * blend).rounded())
                  )
                }
              }
            }
          }
          if let foot = rightFoot(n) { try continueToes(foot, 330..<574) }
          if n >= 330 { try continueToes(Foot(donor: 328, dx: -9, dy: 12), 82..<244) }
          let (floor, zoom) = framing(n)
          let target = surface(Take.stanceWidth, Take.stanceHeight)
          target.interpolationQuality = .high
          let k = CGFloat(Take.stanceHeight) / Take.stageHeight
          target.draw(
            canvas.makeImage()!,
            in: CGRect(
              x: CGFloat(Take.stanceWidth) * 0.5 - 324 * zoom * k,
              y: (11 - (CGFloat(padded) - floor) * zoom) * k,
              width: CGFloat(w) * zoom * k, height: CGFloat(padded) * zoom * k))
          matchStudioColors(target)
          let file = path.appendingPathComponent(Take.name(key))
          guard
            let dest = CGImageDestinationCreateWithURL(
              file as CFURL, UTType.png.identifier as CFString, 1, nil)
          else { throw CocoaError(.fileWriteUnknown) }
          CGImageDestinationAddImage(dest, target.makeImage()!, nil)
          guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        }
      }
    }
    print("Prepared \(Take.stanceSource.count) transparent frames at \(Take.fps) fps")
  }
}
