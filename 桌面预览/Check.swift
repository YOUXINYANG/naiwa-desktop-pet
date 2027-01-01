import AppKit

@main
struct Checks {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let resources = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents/Resources")
        let art = try Character(resources:resources)
        verifyRandomActions()
        verifyClip(art,.dance,Take.danceClip,frames:213)
        verifyClip(art,.salute,Take.saluteClip,frames:40)
        verifyClip(art,.boxing,Take.boxingClip,frames:81)
        precondition(Take.boxingClip.time(1) == 0.03 && Take.boxingClip.time(2) == 0.07 &&
                     Take.boxingClip.time(80) == 2.67 && Take.boxingClip.seconds == 2.71)
        verifyThinking(art)
        verifyTyping(art)
        try verifyFrames(art)
        try verifyStance(art)
        let key = "local.naiwa.preview.check." + UUID().uuidString
        let store = UserDefaults(suiteName: key)!
        defer { store.removePersistentDomain(forName: key) }
        store.set(Expression.laugh.rawValue, forKey: "face")
        var time = 100.0
        var serial: UInt32 = 23
        var choices: [Expression] = [.stance,.laugh,.stance]
        let preview = Preview(artwork: art, settings: store, chooseClick: {
            precondition(!choices.isEmpty, "ignored click consumed a choice")
            return choices.removeFirst()
        }, keyCount: { serial }, clock: { time })
        func sample(_ t: TimeInterval) {
            time = t
            preview.update()
        }
        preview.show()
        let window = preview.window!
        defer { preview.stop() }
        let screen = window.screen!.visibleFrame
        precondition(window.isVisible && !window.isOpaque && window.level == .floating)
        precondition(!window.canBecomeKey && window.styleMask.contains(.nonactivatingPanel))
        precondition(preview.height == 128 && preview.face == .glance)
        precondition(screen.contains(window.frame))
        let initial = window.frame
        func choose(_ title: String) {
            let menu = preview.options()
            let index = menu.indexOfItem(withTitle: title)
            precondition(index >= 0 && menu.items[index].isEnabled)
            menu.performActionForItem(at: index)
        }
        func capture(_ name: String) throws -> Data {
            preview.displayIfNeeded()
            let rep = preview.bitmapImageRepForCachingDisplay(in: preview.bounds)!
            preview.cacheDisplay(in: preview.bounds, to: rep)
            let w = rep.pixelsWide, h = rep.pixelsHigh
            precondition(rep.hasAlpha && h >= preview.height)
            precondition(rep.colorAt(x: 0, y: 0)!.alphaComponent < 0.05)
            precondition(rep.colorAt(x: w/2, y: h/2)!.alphaComponent > 0.9)
            let data = rep.representation(using: .png, properties: [:])!
            try data.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
            return data
        }
        let first = try capture("Glance")
        guard case let .waiting(until) = preview.motion.phase else { fatalError() }
        sample(until)
        sample(until+0.01)
        precondition(preview.currentFrame == 51)
        let half = try capture("Half")
        sample(until+0.13)
        precondition(preview.currentFrame == 48)
        let shut = try capture("Closed")
        sample(until+Motion.blinkLength+0.01)
        precondition(preview.currentFrame == Take.idle)
        let eyesOpen = try capture("Open")
        precondition(first != half && half != shut && shut != first && first == eyesOpen)
        guard case let .waiting(next) = preview.motion.phase else { fatalError() }
        precondition((3.19...7.61).contains(next-time))
        print("PASS partial and complete blink frames, exact idle image, randomized reschedule")
        let center = CGPoint(x: initial.midX, y: initial.midY)
        let clickTime = time
        preview.begin(at: center)
        preview.move(to: CGPoint(x: center.x + 1, y: center.y))
        preview.end()
        precondition(preview.face == .stance && initial == window.frame)
        precondition(preview.currentFrame == Take.stance[0])
        let sequence = preview.motion.phase
        for (n,name) in [(36,"Bent"),(151,"LaughBack"),(166,"Focus"),(177,"Stepping"),
                         (189,"Guard"),(270,"Hold"),(324,"Lower"),(327,"Front"),(341,"Settle")] {
            sample(clickTime + Double(n)/30)
            precondition(preview.currentFrame == Take.stance[n] && window.frame == initial)
            _ = try capture(name)
            _ = preview.accessibilityPerformPress()
            precondition(preview.motion.phase == sequence)
        }
        sample(clickTime+Motion.stanceLength+0.01)
        let recovered = try capture("Recovered")
        precondition(first == recovered && preview.face == .glance && window.frame == initial)
        precondition(preview.options().item(withTitle: "侧眼发呆")!.state == .on)
        print("PASS single click plays the complete shot and returns to identical idle")
        let start = time
        preview.begin(at: center)
        preview.end()
        precondition(preview.face == .laugh && initial == window.frame)
        precondition(choices == [.stance])
        sample(start+Double(120-79)/30)
        precondition(preview.currentFrame == 120)
        let back = try capture("Back")
        let phase = preview.motion.phase
        _ = preview.accessibilityPerformPress()
        precondition(phase == preview.motion.phase)
        sample(start+Double(165-79)/30)
        precondition(preview.currentFrame == 165)
        let bow = try capture("Bow")
        sample(start+Double(195-79)/30)
        precondition(preview.currentFrame == 195)
        let rise = try capture("Rise")
        precondition(first != back && back != bow && bow != rise)
        sample(start+Double(220-79)/30)
        precondition(preview.currentFrame == 220)
        sample(start+142.1/30)
        precondition(preview.currentFrame == 87)
        sample(start+Motion.laughLength+0.01)
        let end = try capture("End")
        precondition(first == end && preview.face == .glance && window.frame == initial)
        print("PASS click, head and jaw movement, repeated clicks, exact automatic recovery")
        preview.begin(at: center)
        preview.move(to: CGPoint(x: center.x - 110, y: center.y + 56))
        preview.end()
        precondition(window.frame == initial.offsetBy(dx: -110, dy: 56) && preview.face == .glance)
        guard case let .waiting(blinkAt) = preview.motion.phase else { fatalError() }
        sample(blinkAt)
        sample(blinkAt+0.04)
        precondition(preview.currentFrame != Take.idle)
        _ = preview.accessibilityPerformPress()
        precondition(preview.face == .stance && preview.currentFrame == Take.stance[0])
        precondition(choices.isEmpty)
        let actionStart = time
        sample(actionStart+0.58)
        precondition(preview.currentFrame == Take.stance[17])
        sample(actionStart+6.42)
        precondition(preview.options().item(withTitle:"大笑接叶问起手式")!.state == .on)
        let bottom = window.frame.minY
        for size in [96, 128, 160] {
            choose("\(size) 点")
            precondition(preview.height == size && window.frame.minY == bottom)
            precondition(abs(window.frame.height - CGFloat(size) * Character.area.height / Character.standingHeight) < 1)
            precondition(preview.options().item(withTitle: "\(size) 点")!.state == .on)
            _ = try capture("Size\(size)")
        }
        let restored = Preview(artwork: art, settings: store, keyCount: { 0 })
        restored.show()
        precondition(restored.window!.frame == window.frame)
        precondition(restored.height == 160 && restored.face == .glance)
        restored.stop()
        print("PASS drag without laugh, blink interruption, three sizes, relaunch idle at saved position")
        choose("侧眼发呆")
        precondition(preview.face == .glance)
        choose("大笑接叶问起手式")
        sample(time+6.3)
        precondition(preview.currentFrame == Take.stance[189])
        choose("捧腹大笑")
        precondition(preview.face == .laugh && preview.currentFrame == Take.laugh[0])
        choose("侧眼发呆")
        precondition(preview.face == .glance && preview.currentFrame == Take.idle)
        choose("96 点")
        preview.begin(at: CGPoint(x: window.frame.midX, y: window.frame.midY))
        preview.move(to: CGPoint(x: screen.minX + 1, y: screen.maxY - 1))
        preview.end()
        choose("160 点")
        precondition(screen.contains(window.frame) && window.frame.maxY == screen.maxY)
        choose("128 点")
        choose("回到右下角")
        precondition(window.frame == initial)
        precondition(preview.options().item(withTitle: "退出奶蛙")?.isEnabled == true)
        print("PASS screen edges, reset and menu")
        precondition(preview.options().item(withTitle:"跟随打字")?.state == .on)
        preview.sampleTyping()
        precondition(preview.face == .glance)
        serial += 3
        preview.sampleTyping()
        precondition(preview.face == .typing && preview.currentFrame == Take.idle)
        let started = time
        sample(started + 0.21)
        _ = try capture("Sit")
        sample(started + 0.83)
        let typingImage = try capture("Typing")
        precondition(typingImage != first && window.frame == initial)
        let frame = preview.currentFrame
        serial += 1
        preview.sampleTyping()
        precondition(preview.currentFrame == frame)
        sample(started + 2.7)
        precondition(Take.desk.contains(preview.currentFrame))
        choose("跟随打字")
        precondition(preview.options().item(withTitle:"跟随打字")?.state == .off)
        serial += 1
        preview.sampleTyping()
        sample(started + 4.0)
        precondition(preview.face == .glance && store.bool(forKey:"typingDisabled"))
        let still = try capture("TypingEnd")
        precondition(still == first)
        choose("跟随打字")
        preview.sampleTyping()
        precondition(preview.face == .glance && !store.bool(forKey:"typingDisabled"))
        choose("敲键盘")
        sample(time + 1)
        precondition(Take.desk.contains(preview.currentFrame))
        choose("侧眼发呆")
        sample(time + 1.3)
        precondition(preview.face == .glance && preview.currentFrame == Take.idle)
        print("PASS counter baseline, typing, toggle, context preview and exact idle recovery")
        let due = preview.motion.thinkAt
        sample(due)
        precondition(preview.face == .thinking && preview.currentFrame == Take.idle)
        sample(due + 1.3)
        let thinking = try capture("Thinking")
        precondition(thinking != first && window.frame == initial)
        sample(due + Motion.thinkingLength + 0.01)
        let after = try capture("ThinkingEnd")
        precondition(preview.face == .glance && after == first)
        choose("托腮思考")
        sample(time+2)
        precondition(preview.face == .thinking && Take.thought.contains(preview.currentFrame))
        serial += 1
        preview.sampleTyping()
        sample(time+1.4)
        precondition(Take.desk.contains(preview.currentFrame))
        sample(time+2)
        precondition(preview.face == .glance && preview.currentFrame == Take.idle)
        print("PASS automatic and menu thought, exact idle recovery, handoff to typing")
        for (action,clip,label,frame) in [(Expression.dance,Take.danceClip,"Dance",39),
                                          (Expression.salute,Take.saluteClip,"Salute",8),
                                          (Expression.boxing,Take.boxingClip,"Boxing",15)] {
            choices = [action]
            preview.begin(at:center)
            preview.end()
            let began = time
            precondition(preview.face == action && preview.currentFrame == Take.idle)
            sample(began + clip.sourceStart + clip.time(frame) + 0.01)
            let image = try capture(label)
            precondition(image != first && preview.currentFrame == clip.source[frame] && window.frame == initial)
            preview.begin(at:center)
            preview.end()
            sample(began + clip.length + 0.01)
            let end = try capture(label+"End")
            precondition(preview.face == .glance && end == first && choices.isEmpty)
            choose(action.title)
            sample(time+1.1)
            precondition(preview.face == action && clip.source.contains(preview.currentFrame))
            sample(time+clip.length)
            precondition(preview.face == .glance)
            print("PASS click and menu \(label) previews, unchanged window and exact idle pixels")
        }
        preview.stop()

        // Exercise actual timer callbacks separately from the deterministic clock.
        var liveChoices: [Expression] = [.stance,.dance,.salute,.boxing]
        let live = Preview(artwork:art,settings:store,chooseClick: { liveChoices.removeFirst() },keyCount: { serial })
        live.show()
        defer { live.stop() }
        let began = ProcessInfo.processInfo.systemUptime
        var sawBlink = false, reopened = false, played = Set<Int>()
        while ProcessInfo.processInfo.systemUptime - began < 5.1 {
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.012))
            if (47...49).contains(live.currentFrame) { sawBlink = true }
            if sawBlink && live.currentFrame == Take.idle { reopened = true; break }
        }
        precondition(sawBlink && reopened)
        live.begin(at:center)
        live.end()
        let click = ProcessInfo.processInfo.systemUptime
        while ProcessInfo.processInfo.systemUptime - click < Motion.stanceLength + 0.45 {
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.012))
            played.insert(live.currentFrame)
            if live.face == .glance { break }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - click
        precondition(played.count >= 300 && elapsed >= Motion.stanceLength && elapsed < Motion.stanceLength+0.40)
        precondition(live.face == .glance && live.currentFrame == Take.idle)
        print("PASS live timer blink, \(played.count) distinct frame numbers, recovered in \(elapsed) seconds")
        serial += 1
        let tick = ProcessInfo.processInfo.systemUptime
        var atDesk = Set<Int>()
        while ProcessInfo.processInfo.systemUptime - tick < 3.6 {
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.01))
            if Take.desk.contains(live.currentFrame) { atDesk.insert(live.currentFrame) }
            if !atDesk.isEmpty && live.face == .glance { break }
        }
        precondition(atDesk.count >= 30 && live.face == .glance && live.currentFrame == Take.idle)
        print("PASS live counter polling, desk loop and automatic recovery")
        for (action,clip,minimum) in [(Expression.dance,Take.danceClip,205),
                                      (Expression.salute,Take.saluteClip,39),
                                      (Expression.boxing,Take.boxingClip,76)] {
            live.begin(at:center)
            live.end()
            let started = ProcessInfo.processInfo.systemUptime
            var exposures = Set<Int>()
            while ProcessInfo.processInfo.systemUptime - started < clip.length + 0.45 {
                RunLoop.main.run(until:Date(timeIntervalSinceNow:0.012))
                if clip.source.contains(live.currentFrame) { exposures.insert(live.currentFrame) }
                if live.face == .glance { break }
            }
            let duration = ProcessInfo.processInfo.systemUptime - started
            precondition(exposures.count >= minimum && abs(duration-clip.length)<0.4)
            precondition(live.face == .glance && live.currentFrame == Take.idle)
            print("PASS live \(action), \(exposures.count) poses, recovered in \(duration) seconds")
        }
    }

    static func verifyThinking(_ art: Character) {
        // A blink reschedules only the eyelids. Continuous idle must still
        // trigger exactly one thought, even with many intervening blinks.
        var waiting = Motion(now:0)
        let due = waiting.thinkAt
        precondition(Motion.thinkInterval.contains(due))
        var t = 0.0
        while waiting.expression == .glance && t < due + 0.5 {
            t += 1/60.0
            waiting.advance(to:t)
            precondition(waiting.thinkAt == due)
        }
        precondition(waiting.expression == .thinking && t >= due && t < due + 0.4)
        waiting.advance(to:t + Motion.thinkingLength + 0.01)
        precondition(waiting.expression == .glance && Motion.thinkInterval.contains(
            waiting.thinkAt - (t + Motion.thinkingLength + 0.01)))

        let w = Take.stanceWidth, h = Take.stanceHeight
        let box = CGRect(x:0,y:0,width:w,height:h)
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                          space:CGColorSpace(name:CGColorSpace.sRGB)!,
                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        func feet() -> Data {
            Data(bytes:c.data!.advanced(by:260*w*4),count:(h-260)*w*4)
        }
        art.draw(Take.idle,in:box,on:c)
        let planted = feet()
        var masks = [Int:[UInt8]]()
        for key in Take.thinkingFrames {
            art.draw(key,in:box,on:c)
            let p = c.data!.assumingMemoryBound(to:UInt8.self)
            let a = (0..<(w*h)).map { p[4*$0+3] }
            precondition(a[188*w+220] > 240 && feet() == planted, "unstable body \(key)")
            precondition((0..<w).allSatisfy { a[$0] < 12 && a[(h-1)*w+$0] < 12 })
            precondition((0..<h).allSatisfy { a[$0*w] < 12 && a[$0*w+w-1] < 12 })
            masks[key] = a
        }
        var peak = 0
        for path in Take.reaches + [Take.thought] {
            for (a,b) in zip(path,path.dropFirst()) {
                let m = masks[a]!, n = masks[b]!
                var sum = 0
                for i in m.indices { sum += abs(Int(m[i])-Int(n[i])) }
                peak = max(peak,sum/255)
            }
        }
        precondition(peak < 3200, "silhouette discontinuity \(peak)")

        var motion = Motion(now:0)
        motion.play(.thinking,at:0)
        func exercise(_ time: TimeInterval, _ key: Int) {
            motion.advance(to:time)
            precondition(motion.frame(at:time) == key, "unexpected pose at \(time)")
            var typing = motion
            typing.typed(at:time)
            precondition(typing.frame(at:time) == key)
            typing.typed(at:time+0.03)
            typing.advance(to:time+1.45)
            precondition(typing.expression == .typing && Take.desk.contains(typing.frame(at:time+1.45)))
            var click = motion
            let choice = Expression.clickActions[key % Expression.clickActions.count]
            click.click(at:time,choose:{choice})
            precondition(click.frame(at:time) == key)
            click.click(at:time+0.01,choose:{fatalError("extra choice")})
            click.advance(to:time+1)
            precondition(click.expression == choice)
        }
        for i in 0..<Take.reachTicks {
            exercise((Double(i)+0.2)/Double(Take.fps), Take.reaches[0][i])
        }
        for i in Take.thought.indices {
            exercise(Motion.reachLength + (Double(i)+0.2)*Take.exposure,Take.thought[i])
        }
        for i in 0..<Take.reachTicks {
            exercise(Motion.contactEnd + (Double(i)+0.2)/Double(Take.fps),
                     Take.reaches.last![Take.reachTicks-i-1])
        }
        motion.advance(to:Motion.thinkingLength+0.001)
        precondition(motion.expression == .glance && motion.frame(at:Motion.thinkingLength+0.001) == Take.idle)
        var desk = Motion(now:0)
        desk.typed(at:0)
        desk.play(.thinking, at:1)
        desk.advance(to:2.2)
        precondition(desk.expression == .thinking)
        desk.play(.typing, at:2.4)
        desk.advance(to:3.4)
        desk.advance(to:4.4)
        precondition(Take.desk.contains(desk.frame(at:4.4)))
        print("PASS idle scheduling, 97 exposures + both transitions, fixed feet, typing/click release at all 127 poses. Peak silhouette change \(peak)")
    }

    static func verifyTyping(_ art: Character) {
        // Releasing any of the 121 frames must not cause a discontinuity.
        let w = Take.stanceWidth, h = Take.stanceHeight
        let box = CGRect(x:0,y:0,width:w,height:h)
        let context = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                               space:CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        var masks = [Int:[UInt8]]()
        for key in Set(Take.sit + Take.desk) {
            art.draw(key,in:box,on:context)
            let bytes = context.data!.assumingMemoryBound(to:UInt8.self)
            let mask = (0..<(w*h)).map { bytes[4*$0+3] }
            precondition(mask[215*w+253] > 125, "missing body \(key)")
            precondition((0..<w).allSatisfy { mask[$0] < 12 && mask[(h-1)*w+$0] < 12 })
            precondition((0..<h).allSatisfy { mask[$0*w] < 12 && mask[$0*w+w-1] < 12 })
            if Take.desk.contains(key) {
                precondition(mask[186*w+100] > 125 && mask[316*w+316] > 125, "missing props \(key)")
            }
            masks[key] = mask
        }
        func delta(_ a: Int, _ b: Int) -> Int {
            let m = masks[a]!, n = masks[b]!
            var sum = 0
            for i in m.indices { sum += abs(Int(m[i])-Int(n[i])) }
            return sum/255
        }
        let sitPeak = zip(Take.sit,Take.sit.dropFirst()).map { delta($0,$1) }.max()!
        let liftPeak = Take.desk.indices.map { delta(Take.desk[$0],Take.desk[Take.liftFrame(for:$0)]) }.max()!
        precondition(sitPeak < 9500 && liftPeak < 2000 && delta(Take.desk.last!,Take.desk[0]) < 500)
        var loop = Motion(now:0)
        loop.typed(at:0)
        for i in 0..<360 {
            let t = Take.sitLength + Double(i)/Take.deskRate
            if i%19 == 0 { loop.typed(at:t) }
            loop.advance(to:t)
            precondition(loop.frame(at:t) == Take.desk[i%121])
        }
        for index in Take.desk.indices {
            let stop = Take.sitLength + (Double(index+121)+0.2)/Take.deskRate
            var motion = Motion(now:0)
            for t in stride(from:0.0,to:stop-Motion.typingPause,by:0.5) { motion.typed(at:t) }
            motion.typed(at:stop-Motion.typingPause)
            motion.advance(to:stop-0.001)
            precondition(motion.frame(at:stop-0.001) == Take.desk[index])
            motion.advance(to:stop+0.001)
            let rise = stop + Double(112-Take.liftFrame(for:index))/Take.deskRate
            var resume = motion
            let t = rise + 0.21
            resume.advance(to:t)
            let same = resume.frame(at:t)
            resume.typed(at:t)
            precondition(resume.frame(at:t) == same && Take.sit.contains(same))
            resume.advance(to:t+0.4)
            precondition(Take.desk.contains(resume.frame(at:t+0.4)))
            motion.advance(to:stop+1.1)
            precondition(motion.expression == .glance && motion.frame(at:stop+1.1) == Take.idle)
        }
        var busy = Motion(now:0)
        busy.typed(at:0)
        busy.click(at:1.1,choose:{.stance})
        busy.click(at:1.15,choose:{fatalError("second choice while standing")})
        busy.advance(to:2.3)
        precondition(busy.expression == .stance)
        let phase = busy.phase
        busy.typed(at:2.5)
        precondition(busy.phase == phase)
        busy.typed(at:2.3+Motion.stanceLength-0.1)
        busy.advance(to:2.3+Motion.stanceLength+0.02)
        precondition(busy.expression == .typing)
        print("PASS typing across 121 release points, re-entry, loops and click priority. Peak silhouette changes \(sitPeak), \(liftPeak)")
    }

    static func verifyRandomActions() {
        let actions = Expression.clickActions
        precondition(actions == [.laugh,.stance,.dance,.salute,.boxing])
        for first in actions {
            for second in actions {
                var m = Motion(now:0)
                var t = 0.0
                for choice in [first,second] {
                    m.click(at:t,choose:{choice})
                    precondition(m.expression == choice)
                    let phase = m.phase
                    m.click(at:t+1,choose:{fatalError("busy click drew another choice")})
                    precondition(m.phase == phase)
                    t += Motion.clickLength(choice)
                }
                m.advance(to:t)
                precondition(m.expression == .glance)
            }
        }
        print("PASS five equally weighted click choices, all 25 pairs and ignored clicks")
    }

    static func verifyClip(_ art:Character, _ action:Expression, _ clip:Take.GIFClip, frames:Int) {
        let w = Take.stanceWidth, h = Take.stanceHeight
        let box = CGRect(x:0,y:0,width:w,height:h)
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                          space:CGColorSpace(name:CGColorSpace.sRGB)!,
                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        var m = Motion(now:0)
        m.click(at:0,choose:{action})
        let start = clip.sourceStart
        let rate = Double(Take.fps)
        let times = clip.entry.indices.map { Double($0)/rate } +
            clip.source.indices.map { start + clip.time($0) } +
            clip.exit.indices.map { clip.exitStart + Double($0)/rate }
        let all = clip.entry + clip.source + clip.exit
        precondition(all.first==Take.idle && all.last==Take.idle && clip.source.count == frames)
        var prior = [UInt8](), peak = 0
        let fixedRow = 345
        art.draw(Take.idle,in:box,on:c)
        func feet() -> Data {
            Data(bytes:c.data!.advanced(by:fixedRow*w*4),count:(h-fixedRow)*w*4)
        }
        let idleFeet = feet()
        // Reference beats, in stage coordinates. Guard against a short
        // cross, a clipped uppercut, or a head that stays up during the roll.
        let boxingHits: [Int:(Int,Int)] = [15:(49,170),19:(397,176),24:(207,31),
            35:(46,209),39:(248,31),43:(44,231),50:(395,227),57:(198,32),
            75:(78,125),80:(374,242)]
        var boxingFeet: Data?
        for (i,key) in all.enumerated() {
            let t = times[i]
            if i>0 {
                m.advance(to:t-0.0001)
                precondition(m.frame(at:t-0.0001)==all[i-1])
            }
            m.advance(to:t)
            precondition(m.frame(at:t)==key && m.expression == action,"wrong \(action) frame at \(t)")
            art.draw(key,in:box,on:c)
            if action == .salute { precondition(feet()==idleFeet,"sliding feet at \(key)") }
            if action == .boxing && clip.source.contains(key) {
                if boxingFeet == nil { boxingFeet = feet() }
                precondition(feet()==boxingFeet,"sliding feet at \(key)")
            }
            let p = c.data!.assumingMemoryBound(to:UInt8.self)
            let mask = (0..<(w*h)).map { p[4*$0+3] }
            if action == .boxing, let tick = clip.source.firstIndex(of:key) {
                if let (x,y) = boxingHits[tick] {
                    let offset = 4*(y*w+x)
                    precondition(mask[y*w+x]>160 && p[offset]<175, "missing punch at \(tick)")
                }
                if tick==63 || tick==64 {
                    precondition(mask.prefix(w*130).allSatisfy { $0<12 }, "incomplete duck")
                    precondition(mask[w*197+224]>245, "missing back on the duck")
                }
            }
            precondition((0..<w).allSatisfy { mask[$0]<12 && mask[(h-1)*w+$0]<12 } &&
                         (0..<h).allSatisfy { mask[$0*w]<12 && mask[$0*w+w-1]<12 }, "crop \(key)")
            if i>0 && (i<=clip.entry.count || i>=clip.entry.count+clip.source.count) {
                var sum = 0
                for j in mask.indices { sum += abs(Int(mask[j])-Int(prior[j])) }
                peak = max(peak,sum/255)
            }
            prior = mask
        }
        precondition(peak<6500,"\(action) transition change \(peak)")
        m.advance(to:clip.length)
        precondition(m.expression == .glance && m.frame(at:clip.length)==Take.idle)
        var handoff = Motion(now:0)
        handoff.typed(at:0)
        handoff.click(at:1,choose:{action})
        handoff.advance(to:2.2)
        precondition(handoff.expression == action)
        let finish = 2.2 + clip.length
        handoff.typed(at:finish-0.1)
        precondition(handoff.expression == action)
        handoff.advance(to:finish+0.02)
        precondition(handoff.expression == .typing)
        print("PASS \(clip.source.count) \(action) exposures, transition timing, transparent margins and typing handoff. Peak change \(peak)")
    }

    static func verifyFrames(_ art: Character) throws {
        let w = Int(Character.area.width), h = Int(Character.area.height)
        func surface() -> CGContext {
            CGContext(data:nil, width:w, height:h, bitsPerComponent:8, bytesPerRow:w*4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        }
        var motion = Motion(now:0)
        motion.play(.laugh, at:0)
        let target = surface(), reference = surface()
        let box = CGRect(x:0,y:0,width:w,height:h)
        let expected = Array(79...220) + Array((79...87).reversed())
        precondition(Take.fps == 30 && Take.laugh == expected)
        var tops = [Int:Int]()
        for (index, n) in expected.enumerated() {
            let time = (Double(index)+0.5)/30
            motion.advance(to:time)
            let frame = motion.frame(at:time)
            precondition(frame == n && motion.expression == .laugh)
            art.draw(frame, in:box, on:target)
            reference.clear(box)
            reference.draw(art.picture(n)!, in:CGRect(x:(w-Take.width)/2,y:0,width:Take.width,height:Take.height))
            precondition(memcmp(target.data!,reference.data!,4*w*h)==0, "repainted frame \(n)")
            let bytes = target.data!.assumingMemoryBound(to:UInt8.self)
            func solid(_ x:Int, _ y:Int) -> Bool { bytes[4*(y*w+x)+3] > 96 }
            precondition(!(0..<h).contains { solid(1,$0) || solid(w-2,$0) })
            precondition(!(0..<w).contains { solid($0,1) || solid($0,h-2) })
            precondition(solid(w/2,h/2))
            tops[n] = (0..<h).first { y in (0..<w).contains { x in solid(x,y) } }
        }
        precondition(tops[165]! - tops[120]! > 85 && tops[165]! - tops[195]! > 80)
        motion.advance(to:Motion.laughLength)
        precondition(motion.expression == .glance && motion.frame(at:Motion.laughLength) == Take.idle)
        print("PASS 142 consecutive source frames plus 9 closing frames, exact 1:1 pixels, clear edges")
    }

    static func verifyStance(_ art: Character) throws {
        let w = Take.stanceWidth, h = Take.stanceHeight
        let box = CGRect(x:0,y:0,width:w,height:h)
        func surface() -> CGContext {
            CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                      space:CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        }
        let output = surface(), reference = surface()
        let expected = Take.stance
        precondition(expected.count == 344 && Take.fps == 30)
        precondition(expected.first == Take.idle && expected.last == Take.idle)
        precondition(Array(expected.prefix(9)) == Array(79...87))
        // Every source frame must still occupy its original time slot, even
        // if two consecutive frames look alike. Only edit the two ends.
        precondition(Array(expected[23...325]) == Array(1023...1325))
        precondition(expected[326] >= 2000 && expected[327] == 1327)
        precondition(expected[328...342].filter { $0 < 2000 } ==
                     [1177,1175,1174,1172,1169,1167])
        precondition(expected.filter { $0 >= 2000 } == Array(2000..<(2000+Take.tweens.count)))
        var previous = [UInt8](repeating:0, count:w*h)
        var maxChange = 0
        reference.interpolationQuality = .high
        let scale = CGFloat(h) / Character.area.height
        let original = CGRect(x:box.midX-CGFloat(Take.width)*scale/2,y:0,
                              width:CGFloat(Take.width)*scale,height:CGFloat(Take.height)*scale)
        var motion = Motion(now:0)
        motion.play(.stance,at:0)
        for (i,key) in expected.enumerated() {
            let t = Double(i)/30
            motion.advance(to:t)
            precondition(motion.expression == .stance && motion.frame(at:t) == key)
            art.draw(key, in:box, on:output)
            reference.clear(box)
            reference.draw(art.picture(key)!,in:key >= 1000 ? box : original)
            precondition(memcmp(output.data!,reference.data!,4*w*h) == 0,"modified pose at frame \(i)")
            let bytes = output.data!.assumingMemoryBound(to:UInt8.self)
            func solid(_ x:Int,_ y:Int) -> Bool { bytes[4*(y*w+x)+3] > 96 }
            precondition(solid(w/2,h/2))
            precondition(!(0..<h).contains { solid(1,$0) || solid(w-2,$0) })
            precondition(!(0..<w).contains { solid($0,1) || solid($0,h-2) })
            // Both feet in the lower half, and a full open palm during the hold.
            func exists(in xs:Range<Int>,_ ys:Range<Int>) -> Bool {
                for y in ys { for x in xs where solid(x,y) {return true} }
                return false
            }
            precondition(exists(in:35..<224,307..<396) && exists(in:224..<420,334..<396),
                         "missing foot at frame \(i)")
            if (187...313).contains(i) {
                precondition(exists(in:15..<90,65..<170),"missing palm at frame \(i)")
            }
            // Count the area gained or lost at the silhouette in one tick.
            // Check the two joins, leaving the source action at its own speed.
            if i <= 23 || i >= 325 {
                var change = 0
                for j in previous.indices {
                    let next = bytes[4*j+3]
                    change += abs(Int(next)-Int(previous[j]))
                    previous[j] = next
                }
                if i != 0 && i != 325 {
                    maxChange = max(maxChange,(change+254)/255)
                    let limit = i <= 23 ? 5100 : 6900
                    precondition(change < limit * 255,"silhouette jump at tick \(i)")
                }
            }
        }
        motion.advance(to: Motion.stanceLength)
        precondition(motion.expression == .glance && motion.frame(at:Motion.stanceLength)==Take.idle)
        print("PASS 344 ticks, original timing at 23...325, \(Take.tweens.count) end transition frames, peak change at joins \(maxChange) px")
    }
}
