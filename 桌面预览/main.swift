import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
guard let url = Bundle.main.resourceURL,
      let artwork = try? Character(resources: url) else {
    let alert = NSAlert()
    alert.messageText = "未能读取奶蛙形象或动画"
    alert.informativeText = "请用桌面预览目录中的 build.command 重新构建。"
    alert.runModal()
    exit(1)
}
let preview = Preview(artwork: artwork)
app.delegate = preview
app.run()
