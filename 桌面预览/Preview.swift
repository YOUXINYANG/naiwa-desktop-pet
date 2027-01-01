import AppKit

final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class Preview: NSView, NSApplicationDelegate {
    static let heights = [96, 128, 160]
    private let artwork: Character
    private let settings: UserDefaults
    private let clock: () -> TimeInterval
    private let chooseClick: () -> Expression
    private let keyCount: () -> UInt32
    private var typingTimer: Timer?
    private var previousCount: UInt32 = 0
    private var followsTyping: Bool { !settings.bool(forKey:"typingDisabled") }
    private var timer: Timer?
    private var drawingFrames = false
    private(set) var motion: Motion
    private(set) var currentFrame = Take.idle
    var face: Expression { motion.expression }
    private(set) var height: Int
    private var drag: (start: CGPoint, origin: CGPoint, moved: Bool)?
    private let panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(artwork: Character, settings: UserDefaults = .standard,
         chooseClick: @escaping () -> Expression = Expression.randomClick,
         keyCount: @escaping () -> UInt32 = {
             CGEventSource.counterForEventType(.combinedSessionState, eventType:.keyDown)
         },
         clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.artwork = artwork
        self.settings = settings
        self.chooseClick = chooseClick
        self.keyCount = keyCount
        self.clock = clock
        motion = Motion(now: clock())
        let savedHeight = settings.integer(forKey: "height")
        height = Self.heights.contains(savedHeight) ? savedHeight : 128
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("奶蛙，" + face.title)
        let actions = Expression.clickActions.map { $0.title }.joined(separator:"、")
        setAccessibilityHelp("单击随机播放" + actions + "，拖动调整位置，右键选择动作或切换跟随打字")
        panel.title = "奶蛙"
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.contentView = self
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        artwork.draw(currentFrame, in: bounds, on: context)
    }

    func applicationDidFinishLaunching(_ notification: Notification) { show() }
    func applicationWillTerminate(_ notification: Notification) { stop() }
    func applicationDidChangeScreenParameters(_ notification: Notification) { show() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return true
    }
    func show() {
        let saved = settings.string(forKey: "anchor").map(NSPointFromString)
        place(at: saved, screenPoint: saved)
        panel.orderFrontRegardless()
        if typingTimer == nil && followsTyping { startFollowing() }
        update()
    }

    func stop() {
        typingTimer?.invalidate()
        typingTimer = nil
        timer?.invalidate()
        timer = nil
        drawingFrames = false
        panel.orderOut(nil)
    }

    // The event counter never gives us text, key codes, or the target app.
    // The initial sample is a baseline, so launches and re-enables stay idle.
    private func startFollowing() {
        previousCount = keyCount()
        let t = Timer(timeInterval:0.08, repeats:true) { [weak self] _ in
            self?.sampleTyping()
        }
        t.tolerance = 0.015
        t.fireDate = Date(timeIntervalSinceNow:0.08)
        typingTimer = t
        RunLoop.main.add(t, forMode:.common)
    }

    func sampleTyping() {
        guard typingTimer != nil else { return }
        let count = keyCount()
        guard count != previousCount else { return }
        previousCount = count
        let before = face
        motion.typed(at:clock())
        if before != face { setAccessibilityLabel("奶蛙，" + face.title) }
        update()
    }

    @objc private func toggleTyping() {
        let wasOn = followsTyping
        settings.set(wasOn,forKey:"typingDisabled")
        if wasOn {
            typingTimer?.invalidate()
            typingTimer = nil
            motion.stopFollowing(at:clock())
            setAccessibilityLabel("奶蛙，" + face.title)
            update()
        } else {
            startFollowing()
        }
    }

    // Only active animations need a frame clock.
    func update() {
        let now = clock()
        let before = face
        motion.advance(to: now)
        if before != face { setAccessibilityLabel("奶蛙，" + face.title) }
        let nextFrame = motion.frame(at: now)
        if nextFrame != currentFrame {
            currentFrame = nextFrame
            needsDisplay = true
        }
        let repeating: Bool
        let delay: TimeInterval
        switch motion.phase {
        case let .waiting(until):
            repeating = false
            delay = max(0.001, min(until,motion.thinkAt) - now)
        default:
            if drawingFrames { return }
            repeating = true
            // Sample twice per source frame to tolerate timer jitter. Only redraw on frame changes.
            delay = 1.0 / (2 * Double(Take.fps))
        }
        timer?.invalidate()
        let next = Timer(timeInterval: delay, repeats: repeating) { [weak self] _ in
            self?.update()
        }
        next.fireDate = Date(timeIntervalSinceNow: delay)
        next.tolerance = repeating ? 0.002 : 0.05
        drawingFrames = repeating
        timer = next
        RunLoop.main.add(next, forMode: .common)
    }

    // Keep the foot position fixed across size changes, including on external displays.
    private var anchor: CGPoint { CGPoint(x: panel.frame.midX, y: panel.frame.minY) }
    private func place(at desired: CGPoint?, screenPoint: CGPoint?) {
        let target = screenPoint.flatMap { p in NSScreen.screens.first { $0.frame.contains(p) } }
        guard let frame = (target ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let scale = CGFloat(height) / Character.standingHeight
        let w = ceil(Character.area.width * scale), h = ceil(Character.area.height * scale)
        let point = desired ?? CGPoint(x: frame.maxX - w/2 - 32, y: frame.minY + 24)
        let x = min(max(frame.minX, (point.x - w/2).rounded()), frame.maxX - w)
        let y = min(max(frame.minY, point.y.rounded()), frame.maxY - h)
        panel.setFrame(CGRect(x: x, y: y, width: w, height: h), display: true)
        needsDisplay = true
    }
    private func remember() { settings.set(NSStringFromPoint(anchor), forKey: "anchor") }

    func begin(at point: CGPoint) {
        drag = (point, anchor, false)
    }
    func move(to point: CGPoint) {
        guard let current = drag else { return }
        let dx = point.x - current.start.x, dy = point.y - current.start.y
        guard current.moved || hypot(dx, dy) >= 3 else { return }
        drag?.moved = true
        place(at: CGPoint(x: current.origin.x + dx, y: current.origin.y + dy), screenPoint: point)
    }
    func end() {
        guard let current = drag else { return }
        drag = nil
        if current.moved { remember() } else { triggerRandomAction() }
    }
    private func triggerRandomAction() {
        motion.click(at: clock(), choose: chooseClick)
        setAccessibilityLabel("奶蛙，" + face.title)
        update()
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event) }
        else { begin(at: NSEvent.mouseLocation) }
    }
    override func mouseDragged(with event: NSEvent) { move(to: NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { end() }
    override func accessibilityPerformPress() -> Bool {
        triggerRandomAction()
        return true
    }
    override func rightMouseDown(with event: NSEvent) {
        NSMenu.popUpContextMenu(options(), with: event, for: self)
    }

    func options() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, value: Int = 0, checked: Bool = false) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.tag = value
            item.state = checked ? .on : .off
        }
        menu.addItem(withTitle: "奶蛙 · 经典侧眼", action: nil, keyEquivalent: "").isEnabled = false
        for item in Expression.allCases {
            add(item.title, #selector(chooseFace(_:)), value: item.rawValue, checked: face == item)
        }
        add("跟随打字", #selector(toggleTyping), checked:followsTyping)
        menu.addItem(.separator())
        for size in Self.heights {
            add("\(size) 点", #selector(resizePet(_:)), value: size, checked: height == size)
        }
        menu.addItem(.separator())
        add("回到右下角", #selector(resetPosition))
        add("退出奶蛙", #selector(quit))
        return menu
    }
    @objc private func chooseFace(_ item: NSMenuItem) {
        guard let action = Expression(rawValue: item.tag) else { return }
        motion.play(action, at: clock())
        setAccessibilityLabel("奶蛙，" + face.title)
        update()
    }
    @objc private func resizePet(_ item: NSMenuItem) {
        guard Self.heights.contains(item.tag) else { return }
        height = item.tag
        settings.set(height, forKey: "height")
        place(at: anchor, screenPoint: anchor)
        remember()
    }
    @objc private func resetPosition() {
        place(at: nil, screenPoint: nil)
        remember()
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
