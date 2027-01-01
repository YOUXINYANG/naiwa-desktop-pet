import Foundation

// Swap entire bundles on the same volume. The old running process keeps its
// original executable until it exits, and a failed build never touches it.
let files = FileManager.default
let stage = ".build/奶蛙.app", product = "../奶蛙.app"
if files.fileExists(atPath: product) {
    guard renamex_np(stage, product, UInt32(RENAME_SWAP)) == 0 else {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
    try files.moveItem(atPath: stage, toPath: ".build/previous-" + UUID().uuidString)
} else {
    try files.moveItem(atPath: stage, toPath: product)
}
