import Foundation

// Only the verified bundle is installed. After a swap the old copy lives in
// the temporary build directory, which the build script cleans up on exit.
let files = FileManager.default
let stage = CommandLine.arguments[1]
let product = CommandLine.arguments[2]
if files.fileExists(atPath: product) {
    guard renamex_np(stage, product, UInt32(RENAME_SWAP)) == 0 else {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
} else {
    try files.moveItem(atPath: stage, toPath: product)
}
