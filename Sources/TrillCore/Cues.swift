/// The host chooses a buffer size and audio API. Times here use seconds from
/// the first note so the metronome and guide never depend on frame frequency.
public struct CueTrack {
    public enum Kind: Int { case beat, accent, guide }
    public struct Cue {
        public let kind: Kind
        public let time: Double
    }
    private var beat = 0, note = 0
    public init() {}
    public mutating func seek(_ round: Round, to time: Double) {
        beat = max(-round.plan.countIn, Int((time / round.beat).rounded(.up)))
        note = max(0, Int((time / round.interval).rounded(.up)))
    }
    public mutating func take(_ round: Round, before end: Double, accented: Bool, guide: Bool) -> [Cue] {
        guard !round.free else { return [] }
        var cues = [Cue]()
        while Double(beat) * round.beat < end {
            let index = beat * round.plan.division / 4
            if round.count > 0 && index >= round.count { break }
            if !round.plan.suppressed(index, audio: true) {
                cues.append(
                    Cue(kind: accented && beat % 4 == 0 ? .accent : .beat, time: Double(beat) * round.beat))
            }
            beat += 1
        }
        if guide {
            while Double(note) * round.interval < end && (round.count == 0 || note < round.count) {
                if !round.plan.suppressed(note, audio: true) {
                    cues.append(Cue(kind: .guide, time: Double(note) * round.interval))
                }
                note += 1
            }
        }
        return cues.sorted { $0.time < $1.time }
    }
}

extension Round {
    public func leadIn(travel: Double) -> Double {
        0.2 + max(Double(plan.countIn) * beat, travel)
    }
    public var restDuration: Double {
        plan.restStyle == 2 ? .infinity : Double(plan.rest) * (plan.restStyle == 0 ? beat : 1)
    }
    public var hasNextGroup: Bool { group + 1 < plan.groups && count > 0 }
}
