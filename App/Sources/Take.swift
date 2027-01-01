import Foundation
import CoreGraphics

/// Native clip timings and the transition frames used by the desktop player.
enum Take {
    static let fps = 30
    static let main = 79...220
    static let idle = main.lowerBound
    static let blink = [51,50,49,48,47,48,49,50,51,52]
    static let closing = Array((idle...87).reversed())
    static let laugh = Array(main) + closing
    static let resources = Set(blink + Array(main))
    static let width = 388, height = 554

    // The second sequence uses disjoint identifiers so a timer tick can select
    // a frame without rebuilding an image source or switching the view.
    static let stanceSource = Array(1000...1334)
    // Additional frames are prepared offline from the two neighbouring poses.
    // Store their recipe here so the player and offline renderer use one edit.
    struct Tween {
        let from, to: Int
        let fraction: Double
    }
    private struct Timeline {
        var frames = Array(idle...87)
        var tweens = [Tween]()
        mutating func move(to key: Int, over ticks: Int, ease: Double = 0) {
            let from = frames.last!
            for step in 1..<ticks {
                let t = Double(step) / Double(ticks)
                let fraction = t + ease * (t * t * (3 - 2 * t) - t)
                frames.append(2000 + tweens.count)
                tweens.append(Tween(from: from, to: key, fraction: fraction))
            }
            frames.append(key)
        }
    }
    private static let edit: Timeline = {
        var take = Timeline()
        // Start with the usual smile. Join at the original timestamp of the
        // first hands-on-belly pose. The entire middle, including duplicates,
        // must play one source frame per tick at its original time.
        take.move(to: 1023, over: 15)
        take.frames += 1024...1325

        // Fill the duplicate at 326 without moving either side of the drop.
        // Turn and step in over the remaining ticks and land on idle at 343.
        take.move(to: 1327, over: 2)
        take.move(to: 1177, over: 6, ease: 0.15)
        take.move(to: 1175, over: 2)
        take.frames += [1174,1172,1169,1167]
        take.move(to: idle, over: 4, ease: 0.4)
        return take
    }()
    static let stance = edit.frames
    static let tweens = edit.tweens
    // The desk loop runs at the original WebP rate, independently of the
    // 30 fps stand/sit transition. Both directions share the same frames.
    static let desk = Array(3000...3120)
    static let sit = [idle] + Array(3201...3213) + [desk[0]]
    static let deskRate = 24.0
    static let deskLength = Double(desk.count) / deskRate
    static let sitLength = Double(sit.count-1) / Double(fps)
    // The last head lift in the original clip runs from 98 to 112. Match
    // the current eye and shoulder position to that movement on release.
    // This avoids jumping from a deep forward lean to the upright first pose.
    static func liftFrame(for index: Int) -> Int {
        switch index {
        case 0...10: return min(112,118-index)
        case 11...14: return 117-index
        case 15...27: return 102
        case 28...35: return 103
        case 36...39: return [104,104,105,106][index-36]
        case 40...51: return (44...47).contains(index) ? 108 : 107
        case 52...69: return 106
        case 70...76: return [105,105,104,103,102,102,101][index-70]
        default: return min(112,max(98,index))
        }
    }
    // The 05 GIF has a 60 ms exposure per frame. Each selected contact
    // pose has its own route back to idle, also used in reverse for entry.
    static let thought = Array(4000...4096)
    static let exposure = 0.06
    static let contacts = [0,17,39,61,80,96]
    static let reachTicks = 15
    static let reaches: [[Int]] = contacts.enumerated().map { index, contact in
        let start = 4101 + index*20
        return [idle] + Array(start..<(start+reachTicks-1)) + [thought[contact]]
    }
    static let thinkingFrames = Set(thought + reaches.flatMap { $0 })
    // The GIF alternates 70/60/70 ms frames, with a 60 ms final hold.
    // Enter through its forward-facing pose and leave through the bent arm.
    static let dance = Array(5000...5212)
    static let turn = [idle] + Array(5301...5310) + [dance[50]] + Array(5312...5319)
    static let settle = Array(5321...5326) + [dance[186]] + Array(5328...5337) + [idle]
    // GIF exposure boundaries are rounded to centiseconds. The 30 fps lead-in
    // and release each omit their adjoining exposure, avoiding duplicates.
    struct GIFClip {
        let entry, source, exit: [Int]
        let seconds: Double
        var rate: Int = 15
        var frames: Set<Int> { Set(entry + source + exit) }
        var sourceStart: Double { Double(entry.count)/Double(fps) }
        var exitStart: Double { sourceStart + seconds }
        var length: Double { exitStart + Double(exit.count)/Double(fps) }
        func time(_ index: Int) -> Double { Double((index*100+rate/2)/rate)/100 }
        func sourceFrame(_ elapsed:Double) -> Int {
            var index = min(source.count-1,max(0,Int(elapsed*Double(rate))))
            if index+1 < source.count && elapsed+1e-8 >= time(index+1) { index += 1 }
            if index>0 && elapsed+1e-8 < time(index) { index -= 1 }
            return source[index]
        }
    }
    static let danceClip = GIFClip(entry:turn,source:dance,exit:settle,seconds:14.19)
    static let saluteClip = GIFClip(entry:[idle]+Array(6101...6119),source:Array(6000...6039),
                                    exit:Array(6121...6139)+[idle],seconds:2.67)
    // Share the wide step and footwork from the end of the martial arts take.
    // Both paths meet at the relaxed, wide-legged pose before raising the guard.
    static let stepBack = Array(stance[stance.lastIndex(of:1327)!...])
    static let boxingClip = GIFClip(entry:Array(stepBack.reversed()) + Array(7101...7115),
                                    source:Array(7000...7080),
                                    exit:Array(7121...7140) + stepBack,seconds:2.71,rate:30)
    static let stanceWidth = 448, stanceHeight = 400
    static let stageHeight: CGFloat = 600
    static func isStance(_ frame: Int) -> Bool { frame >= stanceSource[0] }
    static func folder(_ frame: Int) -> String {
        if frame >= 7000 { return "Boxing" }
        if frame >= 6000 { return "Salute" }
        if frame >= 5000 { return "Dance" }
        if frame >= 4000 { return "Thinking" }
        if frame >= 3000 { return "Typing" }
        return frame >= 2000 ? "Bridges" : (isStance(frame) ? "Stance" : "Laugh")
    }
    static func name(_ frame: Int) -> String {
        String(format: "%03d.png", frame % 1000)
    }
}
