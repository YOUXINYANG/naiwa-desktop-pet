import Foundation

extension Expression {
    var clip: Take.GIFClip? {
        switch self {
        case .dance: return Take.danceClip
        case .salute: return Take.saluteClip
        case .boxing: return Take.boxingClip
        default: return nil
        }
    }
}

/// Use presentation time for every take. A delayed timer callback must not
/// stall an action, queue repeated clicks or restart the typing loop.
struct Motion {
    static let blinkLength = Double(Take.blink.count)/Double(Take.fps)
    static let laughLength = Double(Take.laugh.count)/Double(Take.fps)
    static let stanceLength = Double(Take.stance.count)/Double(Take.fps)
    static func clickLength(_ action: Expression) -> TimeInterval {
        if let clip = action.clip { return clip.length }
        switch action {
        case .laugh: return laughLength
        case .stance: return stanceLength
        default: preconditionFailure("unexpected click action")
        }
    }
    static let typingPause = 2.0
    static let thinkInterval = 30.0...60.0
    static let reachLength = Double(Take.reachTicks)/Double(Take.fps)
    static let contactEnd = reachLength + Double(Take.thought.count)*Take.exposure
    static let thinkingLength = contactEnd + reachLength
    enum Phase: Equatable {
        case waiting(until: TimeInterval)
        case blinking(start: TimeInterval)
        case thinking(start: TimeInterval)
        case lowering(start: TimeInterval, frames: [Int])
        case playing(Expression, start: TimeInterval)
        case sitting(start: TimeInterval)
        case typing(start: TimeInterval)
        case lifting(start: TimeInterval, from: Int)
        case rising(start: TimeInterval)
    }
    private(set) var phase: Phase
    private(set) var thinkAt: TimeInterval
    private var afterThought: Expression?
    private var typeUntil = -TimeInterval.infinity
    private var afterDesk: Expression?
    var expression: Expression {
        switch phase {
        case .waiting, .blinking: return .glance
        case .thinking, .lowering: return .thinking
        case let .playing(action,_): return action
        case .sitting, .typing, .lifting, .rising: return .typing
        }
    }

    init(now: TimeInterval) {
        phase = .waiting(until: now + Double.random(in: 2.0...4.2))
        thinkAt = now + Double.random(in: Self.thinkInterval)
    }

    private mutating func rest(at now: TimeInterval, afterBlink: Bool = false) {
        if !afterBlink { thinkAt = now + Double.random(in: Self.thinkInterval) }
        phase = .waiting(until: now + Double.random(in: 3.2...7.6))
    }

    private static func thoughtIndex(_ elapsed: TimeInterval) -> Int {
        min(Take.thought.count-1, max(0,Int((elapsed-reachLength)/Take.exposure+1e-8)))
    }

    // Reverse a partial reach in place. During the GIF, follow contiguous
    // frames to the closest matched release, then lower that same hand.
    private mutating func lowerHand(at now: TimeInterval, next: Expression?) {
        afterThought = next
        guard case let .thinking(start) = phase else { return }
        let elapsed = now-start
        let frames: [Int]
        if elapsed < Self.reachLength {
            let tick = min(Take.reachTicks,Int(max(0,elapsed)*Double(Take.fps)+1e-8))
            frames = Array(Take.reaches[0][0...tick].reversed())
        } else {
            let current = Self.thoughtIndex(elapsed)
            let index = Take.contacts.indices.min {
                abs(Take.contacts[$0]-current) < abs(Take.contacts[$1]-current)
            }!
            let contact = Take.contacts[index]
            let approach = stride(from:current,to:contact,by:current < contact ? 1 : -1)
            frames = approach.map { Take.thought[$0] } + Take.reaches[index].reversed()
        }
        phase = .lowering(start:now,frames:frames)
    }

    private static func deskIndex(_ elapsed: TimeInterval) -> Int {
        Int(max(0,elapsed) * Take.deskRate + 1e-8) % Take.desk.count
    }
    private static func liftDuration(_ from: Int) -> TimeInterval {
        Double(112-from)/Take.deskRate
    }

    mutating func advance(to now: TimeInterval) {
        // Carry the exact transition times through consecutive phases, even
        // after a delayed callback. An uninterrupted click retains priority.
        while true {
            switch phase {
            case let .waiting(until):
                if typeUntil > now + Self.typingPause - 0.65 {
                    phase = .sitting(start: now)
                } else if now >= thinkAt {
                    phase = .thinking(start:now)
                } else if now >= until {
                    phase = .blinking(start: now)
                }
                return
            case let .blinking(start) where now >= start + Self.blinkLength:
                rest(at:now,afterBlink:true)
            case let .thinking(start) where now >= start + Self.contactEnd:
                // The final source frame already received its full 60 ms.
                let frames = Array(Take.reaches.last!.dropLast().reversed())
                phase = .lowering(start:start+Self.contactEnd,frames:frames)
            case let .lowering(start,frames):
                let end = start + Double(frames.count)/Double(Take.fps)
                guard now >= end else { return }
                rest(at:now)
                if let next = afterThought {
                    afterThought = nil
                    if next == .typing {
                        phase = .sitting(start:end)
                        typeUntil = end + Take.sitLength + Take.deskLength
                    } else {
                        phase = .playing(next,start:end)
                    }
                } else if typeUntil > now {
                    phase = .sitting(start:end)
                }
            case let .playing(action,start):
                let duration = Self.clickLength(action)
                guard now >= start + duration else { return }
                rest(at: now)
            case let .sitting(start) where now >= start + Take.sitLength:
                phase = .typing(start: start + Take.sitLength)
            case let .typing(start) where now >= typeUntil:
                let end = max(typeUntil,start)
                let index = Self.deskIndex(end-start)
                phase = .lifting(start:end, from:Take.liftFrame(for:index))
            case let .lifting(start,from):
                let end = start + Self.liftDuration(from)
                guard now >= end else { return }
                phase = .rising(start:end)
            case let .rising(start) where now >= start + Take.sitLength:
                if let next = afterDesk {
                    afterDesk = nil
                    phase = next == .thinking ? .thinking(start:now) : .playing(next,start:now)
                } else {
                    rest(at:now)
                }
            default: return
            }
        }
    }

    /// One pulse for any number of key-downs between two samples. A pulse
    /// renews the deadline and never seeks an active animation back to zero.
    mutating func typed(at now: TimeInterval) {
        advance(to:now)
        typeUntil = max(typeUntil, now+Self.typingPause)
        guard afterDesk == nil else { return }
        switch phase {
        case .waiting:
            phase = .sitting(start:now)
        case .thinking:
            lowerHand(at:now,next:nil)
        case let .lifting(start,from):
            phase = .typing(start:start-Double(from)/Take.deskRate)
        case let .rising(start):
            phase = .sitting(start:now-(Take.sitLength-(now-start)))
        default: break // finish a blink or an existing click first
        }
    }

    // Manual requests while seated go through the same stand-up motion.
    private mutating func leaveDesk(at now: TimeInterval, next: Expression?) {
        afterDesk = next
        typeUntil = -.infinity
        switch phase {
        case let .sitting(start):
            phase = .rising(start:now-(Take.sitLength-(now-start)))
        case let .typing(start):
            let from = Take.liftFrame(for:Self.deskIndex(now-start))
            phase = .lifting(start:now,from:from)
        default: break
        }
        advance(to:now)
    }

    mutating func stopFollowing(at now: TimeInterval) {
        advance(to:now)
        leaveDesk(at:now,next:afterDesk)
    }

    mutating func click(at now: TimeInterval, choose: () -> Expression = Expression.randomClick) {
        advance(to:now)
        guard !Expression.clickActions.contains(expression),
              afterDesk == nil && afterThought == nil else { return }
        let next = choose()
        if expression == .thinking {
            typeUntil = -.infinity
            lowerHand(at:now,next:next)
        } else if expression == .typing {
            leaveDesk(at:now,next:next)
        } else {
            typeUntil = -.infinity
            phase = .playing(next, start:now)
        }
    }

    mutating func play(_ action: Expression, at now: TimeInterval) {
        advance(to:now)
        if expression == .thinking {
            guard action != .thinking else { return }
            typeUntil = -.infinity
            lowerHand(at:now,next:action == .glance ? nil : action)
        } else if action == .typing {
            // Right-click preview plays a complete loop without needing input.
            afterDesk = nil
            if case .playing = phase { rest(at:now) }
            if case .blinking = phase { rest(at:now) }
            typed(at:now)
            let remaining: Double
            if case let .sitting(start) = phase { remaining = start+Take.sitLength-now }
            else { remaining = 0 }
            typeUntil = now+remaining+Take.deskLength
        } else if expression == .typing {
            leaveDesk(at:now,next:action == .glance ? nil : action)
        } else if action == .thinking {
            typeUntil = -.infinity
            phase = .thinking(start:now)
        } else if action == .glance {
            typeUntil = -.infinity
            rest(at:now)
        } else if action != expression {
            phase = .playing(action, start:now)
        }
    }

    private func sittingFrame(_ position: TimeInterval) -> Int {
        let n = Int((position*Double(Take.fps)).rounded())
        return Take.sit[min(Take.sit.count-1,max(0,n))]
    }

    func frame(at now: TimeInterval) -> Int {
        switch phase {
        case .waiting: return Take.idle
        case let .blinking(start): return Self.sample(Take.blink, elapsed: now-start)
        case let .thinking(start):
            let elapsed = now-start
            if elapsed < Self.reachLength { return Self.sample(Take.reaches[0],elapsed:elapsed) }
            return Take.thought[Self.thoughtIndex(elapsed)]
        case let .lowering(start,frames): return Self.sample(frames,elapsed:now-start)
        case let .playing(action,start):
            if let clip = action.clip {
                let t = now-start
                if t+1e-8 < clip.sourceStart { return Self.sample(clip.entry,elapsed:t) }
                if t+1e-8 < clip.exitStart { return clip.sourceFrame(t-clip.sourceStart) }
                return Self.sample(clip.exit,elapsed:max(0,t-clip.exitStart))
            }
            return Self.sample(action == .stance ? Take.stance : Take.laugh, elapsed:now-start)
        case let .sitting(start): return sittingFrame(now-start)
        case let .typing(start): return Take.desk[Self.deskIndex(now-start)]
        case let .lifting(start,from): return Take.desk[min(112,from+Self.deskIndex(now-start))]
        case let .rising(start): return sittingFrame(Take.sitLength-(now-start))
        }
    }

    static func sample(_ frames: [Int], elapsed: TimeInterval) -> Int {
        guard elapsed >= 0, elapsed < Double(frames.count)/Double(Take.fps) else { return Take.idle }
        let index = min(Int(elapsed * Double(Take.fps) + 1e-8), frames.count-1)
        return frames[index]
    }
}
