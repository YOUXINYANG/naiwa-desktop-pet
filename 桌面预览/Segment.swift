import CoreGraphics
import CoreVideo
import Foundation
import Vision

// Decode one take at a time in its own temporary work directory.
// The stance importer still uses the original 620 x 540 crop by default.
let dimensions = CommandLine.arguments.dropFirst().map { Int($0) ?? 0 }
precondition(dimensions.isEmpty || (dimensions.count == 3 && dimensions.allSatisfy { $0 > 0 }))
let w = dimensions.isEmpty ? 620 : dimensions[0]
let h = dimensions.isEmpty ? 540 : dimensions[1]
let frameCount = dimensions.isEmpty ? 335 : dimensions[2]
let src = try Data(contentsOf: URL(fileURLWithPath: "prep.rgb"), options: .mappedIfSafe)
precondition(src.count == w * h * 3 * frameCount)
try FileManager.default.createDirectory(atPath: "masks", withIntermediateDirectories: true)
for frame in 0..<frameCount {
  let out = URL(fileURLWithPath: "masks/\(frame).gray")
  if FileManager.default.fileExists(atPath: out.path) { continue }
  try autoreleasepool {
    let start = frame * w * h * 3
    let rgb = src.subdata(in: start..<(start + w * h * 3))
    let cg = CGImage(
      width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: w * 3,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: [],
      provider: CGDataProvider(data: rgb as CFData)!, decode: nil, shouldInterpolate: false,
      intent: .defaultIntent)!
    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
    let req = VNGenerateForegroundInstanceMaskRequest()
    try handler.perform([req])
    guard let result = req.results?.first else { throw CocoaError(.fileReadCorruptFile) }
    let label = result.instanceMask
    CVPixelBufferLockBaseAddress(label, .readOnly)
    let lptr = CVPixelBufferGetBaseAddress(label)!.assumingMemoryBound(to: UInt8.self)
    let id = Int(
      lptr[
        (CVPixelBufferGetHeight(label) / 2) * CVPixelBufferGetBytesPerRow(label)
          + CVPixelBufferGetWidth(label) / 2])
    CVPixelBufferUnlockBaseAddress(label, .readOnly)
    let mask = try result.generateScaledMaskForImage(
      forInstances: id > 0 ? IndexSet(integer: id) : result.allInstances, from: handler)
    CVPixelBufferLockBaseAddress(mask, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
    precondition(CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent32Float)
    let p = CVPixelBufferGetBaseAddress(mask)!.assumingMemoryBound(to: Float.self)
    var a = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h {
      for x in 0..<w {
        a[y * w + x] = UInt8(
          clamping: Int(p[y * (CVPixelBufferGetBytesPerRow(mask) / 4) + x] * 255 + 0.5))
      }
    }
    try Data(a).write(to: out, options: .atomic)
    if frame % 50 == 0 { print(frame, result.allInstances, id, a.filter { $0 > 127 }.count) }
  }
}
