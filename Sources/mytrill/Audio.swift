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
    private var track = CueTrack()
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
        track = CueTrack()
    }
    func tap(_ side: Int, _ settings: Preferences) {
        guard running, settings.sound[3] else { return }
        let node = nodes[side + 2]
        node.volume = Float(settings.level[3])
        node.pan = settings.stereo ? (side == 0 ? -0.38 : 0.38) : 0
        node.scheduleBuffer(tones[settings.stereo ? 3 + side : 3], at: nil, options: .interrupts)
    }
    func reset(_ round: Round, at t: Double) {
        track.seek(round, to: t)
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
        let cues = track.take(
            round, before: now + 0.32 - base, accented: settings.sound[1], guide: settings.sound[2])
        for cue in cues where settings.sound[cue.kind.rawValue] {
            let channel = [0, 4, 1][cue.kind.rawValue]
            nodes[channel].volume = Float(settings.level[cue.kind.rawValue])
            schedule(channel, cue.kind.rawValue, base + cue.time)
        }
    }
}
