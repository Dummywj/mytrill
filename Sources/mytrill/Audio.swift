import AVFoundation

#if SWIFT_PACKAGE
    import TrillCore
#endif

// Schedule ahead in audio samples. Screen refresh never drives the beat.
final class AudioClock {
    private let engine = AVAudioEngine()
    private let nodes = (0..<5).map { _ in AVAudioPlayerNode() }
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
    private var tones = [AVAudioPCMBuffer]()
    private var anchor = 0.0
    private var beat = 0, note = 0
    private var running = false

    init() {
        for node in nodes {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        for frequency in [1160.0, 1750, 830, 540, 690] {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 768)!
            buffer.frameLength = 768
            for i in 0..<768 {
                let t = Double(i) / 48000
                let phase = 2 * Double.pi * frequency * t
                buffer.floatChannelData![0][i] = Float(
                    0.55 * exp(-345 * t) * (sin(phase) + 0.24 * sin(2.04 * phase)))
            }
            tones.append(buffer)
        }
    }
    func start() throws {
        stop()
        try engine.start()
        anchor = ProcessInfo.processInfo.systemUptime + 0.035
        let stamp = AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: anchor))
        for node in nodes { node.play(at: stamp) }
        running = true
    }
    func stop() {
        running = false
        nodes.forEach { $0.stop() }
        engine.pause()
        anchor = 0
        beat = 0
        note = 0
    }
    func tap(_ side: Int, _ settings: Preferences) {
        guard running, settings.sound[3] else { return }
        let node = nodes[side + 2]
        node.volume = Float(settings.level[3])
        node.pan = settings.stereo ? (side == 0 ? -0.38 : 0.38) : 0
        node.scheduleBuffer(tones[settings.stereo ? 3 + side : 3], at: nil, options: .interrupts)
    }
    func reset(_ round: Round, at t: Double) {
        beat = max(-round.plan.countIn, Int(ceil(t / round.beat)))
        note = max(0, Int(ceil(t / round.interval)))
    }
    func fill(_ round: Round, _ settings: Preferences, zero: Double, now: Double) {
        guard running, !round.free else { return }
        let base = zero + settings.audio / 1000
        func schedule(_ channel: Int, _ tone: Int, _ stamp: Double) {
            guard stamp >= anchor, stamp >= now - 0.005 else { return }
            let sample = Int64(((stamp - anchor) * format.sampleRate).rounded())
            let time = AVAudioTime(sampleTime: sample, atRate: format.sampleRate)
            nodes[channel].scheduleBuffer(tones[tone], at: time)
        }
        while base + Double(beat) * round.beat < now + 0.32 {
            defer { beat += 1 }
            let i = beat * round.plan.division / 4
            if round.count > 0 && i >= round.count { break }
            if round.plan.suppressed(i, audio: true) { continue }
            let accent = beat % 4 == 0 && settings.sound[1]
            let tone = accent ? 1 : 0
            if settings.sound[tone] {
                nodes[accent ? 4 : 0].volume = Float(settings.level[tone])
                schedule(accent ? 4 : 0, tone, base + Double(beat) * round.beat)
            }
        }
        guard settings.sound[2] else { return }
        nodes[1].volume = Float(settings.level[2])
        while base + Double(note) * round.interval < now + 0.32 {
            if round.count > 0 && note >= round.count { break }
            if !round.plan.suppressed(note, audio: true) {
                schedule(1, 2, base + Double(note) * round.interval)
            }
            note += 1
        }
    }
}
