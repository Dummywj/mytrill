import Foundation
import TrillCore
import TrillHost

enum Page { case setup, play, wait, pause, rest, results, settings }
struct Options: Codable {
    var plan = Plan()
    var speed = 10, tier = 1, input = 0, visual = 0, audio = 0
    var keys = [70, 74]
    var sound = [true, true, false, true]
    var focus = false
    var travel: Double { 6 / Double(speed) }
    static var file: URL? {
        guard let base = ProcessInfo.processInfo.environment["LOCALAPPDATA"] else { return nil }
        return URL(fileURLWithPath: base).appendingPathComponent("mytrill/preferences.json")
    }
    static func read() -> Options {
        guard let file, let data = try? Data(contentsOf: file),
            let v = try? JSONDecoder().decode(Options.self, from: data),
            (30...400).contains(v.plan.bpm), Plan.divisions.contains(v.plan.division),
            (0...9999).contains(v.plan.length), (1...100).contains(v.plan.groups),
            (0...3).contains(v.plan.start), (0...2).contains(v.plan.restStyle),
            (0...300).contains(v.plan.rest), (-100...100).contains(v.plan.step),
            [2, 4, 8].contains(v.plan.countIn), (3...30).contains(v.speed),
            v.keys.count == 2, v.keys.allSatisfy({ (65...90).contains($0) }), v.keys[0] != v.keys[1],
            (0...2).contains(v.tier), v.sound.count == 4,
            [v.input, v.visual, v.audio].allSatisfy({ (-200...200).contains($0) })
        else { return Options() }
        return v
    }
    func save() {
        guard let url = Self.file else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

final class Game {
    var opts = Options.read()
    var page: Page = .setup
    var round = Round(Plan())
    var track = CueTrack()
    var reports = [Report]()
    var selected = 0, capture: Int?
    var zero = 0.0, frozen = 0.0, deadline = 0.0
    var held = Set<Int>()
    var flash = [-1.0, -1.0]
    var buttons = [(Int, Int, Int, Int, () -> Void)]()
    var p: Plan { opts.plan }
    var testing = false
    func save() { if !testing { opts.save() } }
    func begin(_ group: Int = 0) {
        silence()
        if group == 0 {
            reports = []
            selected = 0
        }
        round = Round(p, group: group, limits: Plan.windows[opts.tier])
        zero = hostTime() + round.leadIn(travel: opts.travel)
        flash = [-1, -1]
        track.seek(round, to: -round.leadIn(travel: opts.travel) - Double(opts.audio) / 1000)
        page = round.free ? .wait : .play
        held.removeAll()
    }
    func home() {
        silence()
        page = .setup
        round = Round(p)
        reports = []
        held = []
        capture = nil
    }
    func finish(early: Bool = false) {
        silence()
        reports.append(Report(round))
        selected = reports.count - 1
        deadline = hostTime() + round.restDuration
        page = round.hasNextGroup && !early ? .rest : .results
    }
    func toggle() {
        switch page {
        case .setup, .results: begin()
        case .play:
            frozen = hostTime() - zero
            silence()
            page = .pause
        case .pause:
            zero = hostTime() - frozen
            track.seek(round, to: frozen - Double(opts.audio) / 1000)
            page = .play
        case .rest: begin(round.group + 1)
        default: break
        }
    }
    func tick(_ now: Double) {
        if page == .rest && now >= deadline { toggle() }
        guard page == .play else { return }
        let base = zero + Double(opts.audio) / 1000
        for cue in track.take(round, before: now + 0.16 - base, accented: opts.sound[1], guide: opts.sound[2])
        {
            let index = cue.kind.rawValue
            if opts.sound[index], base + cue.time >= now - 0.005 {
                playTone(base + cue.time, Int32(index), [0.48, 0.65, 0.28][index])
            }
        }
        round.advance(now - zero - Double(opts.input) / 1000 - 0.015)
        if round.complete { finish() }
    }
    func input(_ kind: Int, _ x: Int, _ y: Int, _ stamp: Double) {
        if kind == 4 {
            held = []
            if page == .play { toggle() }
            if page == .rest { deadline = .infinity }
            return
        }
        if kind == 3 {
            if let b = buttons.last(where: { x >= $0.0 && x < $0.0 + $0.2 && y >= $0.1 && y < $0.1 + $0.3 }) {
                b.4()
                buttons.removeAll()
                if page == .setup || page == .settings { save() }
            }
            return
        }
        if kind == 2 {
            held.remove(x)
            return
        }
        if let i = capture {
            if x == 27 {
                capture = nil
            } else if (65...90).contains(x), x != 82, x != opts.keys[1 - i] {
                opts.keys[i] = x
                capture = nil
                save()
            }
            return
        }
        if x == 27 {
            home()
            return
        }
        if x == 32 {
            toggle()
            return
        }
        if page == .settings { return }
        if page == .results && x == 13 {
            begin()
            return
        }
        if page == .rest && x == 13 {
            page = .results
            return
        }
        if page == .setup && (x == 37 || x == 39) {
            opts.plan.bpm = min(400, max(30, p.bpm + (x == 37 ? -1 : 1) * (y == 0 ? 1 : 5)))
            save()
            return
        }
        if [.play, .wait, .pause].contains(page) {
            if x == 82 {
                begin(round.group)
                return
            }
            if x == 13 && !round.events.isEmpty {
                finish(early: true)
                return
            }
        }
        guard let side = opts.keys.firstIndex(of: x), held.insert(x).inserted else { return }
        if page == .setup && held.count == 2 {
            begin()
            return
        }
        if page == .wait {
            zero = stamp
            page = .play
        }
        guard page == .play else { return }
        flash[side] = stamp
        if opts.sound[3] { playTone(stamp, Int32(3 + side), 0.42) }
        round.hit(side, at: stamp - zero - (round.free ? 0 : Double(opts.input) / 1000))
        if round.complete { finish() }
    }
}
