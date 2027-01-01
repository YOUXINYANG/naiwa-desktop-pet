import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
guard let url = Bundle.main.resourceURL,
      let artwork = try? Character(resources: url) else {
    let alert = NSAlert()
    alert.messageText = "未能读取奶蛙形象或动画"
    alert.informativeText = "请重新安装奶蛙，或用 App/build.command 重新构建。"
    alert.runModal()
    exit(1)
}
let preview = Preview(artwork: artwork)
app.delegate = preview
app.run()
