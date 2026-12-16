import SwiftUI

#if SWIFT_PACKAGE
    import TrillCore
#endif

struct Preferences: Codable {
    var plan = Plan()
    var keys: [UInt16] = [3, 38, 49, 15, 53, 36, 123, 124]
    var names = ["F", "J", "Space", "R", "Esc", "Enter", "←", "→"]
    var sound = [true, true, false, true], stereo = true
    var level = [0.48, 0.62, 0.28, 0.45]
    var audio = 0.0, visual = 0.0, input = 0.0
    var devices: [String: [Double]] = [:]
    var tier = 1, custom = [15.0, 30, 45, 60]
    var goals = Plan.defaultGoals
    var windows: [Double] { tier == 3 ? custom : Plan.windows[tier] }
    var speed = 1.0, width = 236.0, line = 0.78, height = 17.0, radius = 5.0, fade = 0.12
    var travel: Double { 0.6 / speed }
    var circle = false, focus = false, leftInfo = false
    var font = 1.0
    var show = [true, true, true, true, true, true, true]
    var effects = [true, true, true, false, false, false, true]
    var colors = [0x48D6FF, 0xFFB454]
    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: "preferences"),
            let value = try? JSONDecoder().decode(Self.self, from: data)
        else { return Self() }
        return value
    }
}

enum Screen { case setup, play, paused, rest, result, waiting }

final class Session: ObservableObject {
    @Published var prefs: Preferences {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(prefs), forKey: "preferences") }
    }
    @Published var screen = Screen.setup
    @Published var settings = false
    @Published var capture: Int?
    @Published var warning = ""
    @Published var selected = 0
    @Published var calibration = false
    @Published var offsets = [Double]()
    @Published var pressed = Set<Int>()
    private(set) var flashes = [-10.0, -10.0]
    private(set) var round = Round(Plan())
    private(set) var reports: [Report] = []
    let audio = AudioClock()
    var now: Double { ProcessInfo.processInfo.systemUptime }
    private(set) var zero = 0.0, frozen = 0.0, deadline = 0.0
    var time: Double { screen == .paused ? frozen : now - zero }
    private var monitor: Any?
    private var pulse: Timer?
    private var calibrationRound = Round(Plan(bpm: 120, division: 4, length: 0, countIn: 0))
    private var lastTap = -1
    var correction: Double { offsets.sorted().dropFirst(offsets.count / 2).first ?? 0 }

    init(preferences: Preferences = .load()) { prefs = preferences }

    func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            self?.key(e) == true ? nil : e
        }
    }
    func shutdown() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        stop()
    }
    func stop() {
        pulse?.invalidate()
        pulse = nil
        audio.stop()
        pressed.removeAll()
    }
    private func engage() {
        stop()
        warning = ""
        do { try audio.start() } catch { warning = "音频不可用，请检查输出设备。 " + error.localizedDescription }
        let timer = Timer(timeInterval: 1 / 120, repeats: true) { [weak self] _ in self?.tick() }
        pulse = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func calibrate() {
        if calibration {
            stop()
            calibration = false
            return
        }
        offsets = []
        lastTap = -1
        engage()
        zero = now + 0.5
        calibration = true
    }
    func begin(_ group: Int = 0) {
        NSApp?.keyWindow?.makeFirstResponder(nil)
        if group == 0 {
            reports.removeAll()
            selected = 0
        }
        round = Round(prefs.plan, group: group, limits: prefs.windows)
        flashes = [-10, -10]
        engage()
        if round.free {
            screen = .waiting
        } else {
            zero = now + 0.2 + max(Double(prefs.plan.countIn) * round.beat, prefs.travel)
            audio.reset(round, at: now - zero - prefs.audio / 1000)
            screen = .play
            tick()
        }
    }
    func pause() {
        guard screen == .play else { return }
        frozen = time
        screen = .paused
        stop()
    }
    func blur() {
        pressed.removeAll()
        if calibration { calibrate() }
        if screen == .rest { deadline = .infinity }
        pause()
    }
    func space() {
        switch screen {
        case .setup, .result: begin()
        case .play: pause()
        case .paused:
            engage()
            zero = now - frozen
            audio.reset(round, at: frozen - prefs.audio / 1000)
            screen = .play
        case .rest: begin(round.group + 1)
        case .waiting: break
        }
    }
    func home() {
        stop()
        reports.removeAll()
        round = Round(prefs.plan)
        screen = .setup
    }
    func finish(early: Bool = false) {
        stop()
        reports.append(Report(round, goals: prefs.goals))
        selected = reports.count - 1
        if early || round.group + 1 >= round.plan.groups || round.count == 0 {
            screen = .result
        } else {
            let plan = round.plan
            deadline =
                plan.restStyle == 2
                ? .infinity : now + Double(plan.rest) * (plan.restStyle == 0 ? round.beat : 1)
            screen = .rest
            let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
                guard let self, self.screen == .rest, self.now >= self.deadline else { return }
                self.space()
            }
            pulse = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }
    func tick() {
        if calibration {
            var p = prefs
            p.sound = [true, false, false, false]
            p.level[0] = 0.55
            audio.fill(calibrationRound, p, zero: zero, now: now)
        } else if screen == .play {
            audio.fill(round, prefs, zero: zero, now: now)
            // Allow queued timestamped key events to arrive before expiring a target.
            round.advance(time - prefs.input / 1000 - 0.015)
            if round.complete { finish() }
        }
    }
    func strike(_ side: Int, stamp: Double) {
        if calibration {
            let t = stamp - zero
            let i = Int((t / 0.5).rounded())
            if i >= 0 && i > lastTap {
                offsets.append((t - Double(i) * 0.5) * 1000)
                lastTap = i
            }
            return
        }
        pressed.insert(side)
        if screen == .setup && pressed.count == 2 {
            begin()
            return
        }
        if screen == .waiting {
            zero = stamp
            screen = .play
        }
        guard screen == .play else { return }
        flashes[side] = stamp
        audio.tap(side, prefs)
        round.hit(side, at: stamp - zero - (round.free ? 0 : prefs.input / 1000))
        if round.complete { finish() }
    }
    func key(_ e: NSEvent) -> Bool {
        guard e.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        let down = e.type == .keyDown
        if let i = capture, down {
            if e.keyCode == 53 {
                capture = nil
                return true
            }
            if let other = prefs.keys.firstIndex(of: e.keyCode), other != i {
                warning = "快捷键已占用，请换一个键。"
                return true
            }
            let label = [49: "Space", 36: "Enter", 123: "←", 124: "→", 125: "↓", 126: "↑"][Int(e.keyCode)]
            prefs.keys[i] = e.keyCode
            prefs.names[i] = label ?? e.charactersIgnoringModifiers?.uppercased() ?? "?"
            capture = nil
            warning = ""
            return true
        }
        guard let k = prefs.keys.firstIndex(of: e.keyCode) else { return false }
        if !down {
            pressed.remove(k)
            return false
        }
        if settings && !(calibration && k < 2) { return false }
        if screen == .setup && !calibration && NSApp?.keyWindow?.firstResponder is NSTextView { return false }
        if e.isARepeat { return true }
        switch k {
        case 0, 1: strike(k, stamp: e.timestamp)
        case 2: space()
        case 3 where [.play, .paused, .waiting].contains(screen): begin(round.group)
        case 4: home()
        case 5 where screen == .result: begin()
        case 6 where screen == .setup, 7 where screen == .setup:
            let step = e.modifierFlags.contains(.shift) ? 5 : 1
            prefs.plan.bpm = min(400, max(30, prefs.plan.bpm + (k == 6 ? -step : step)))
        default: return false
        }
        return true
    }
}
