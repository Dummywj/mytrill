import Foundation
import TrillCore
import TrillHost

private let white = 0xF3F5FF
private let muted = 0xA0ABBC
private let ice = 0x61DCFF
private let gold = 0xFFB454
private let panel = 0x1A1D26
private let dark = 0x101218
private let chip = 0x292E3A
private func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int, _ r: Int = 10) {
    box(Int32(x), Int32(y), Int32(w), Int32(h), Int32(color), Int32(r))
}
private func text(
    _ value: String, _ x: Int, _ y: Int, _ w: Int, _ size: Int = 16, _ color: Int = white,
    _ middle: Bool = false
) {
    label(value, Int32(x), Int32(y), Int32(w), Int32(size), Int32(color), middle ? 1 : 0)
}
private func fmt(_ n: Double?) -> String {
    n.map { String(format: "%.1f", $0) } ?? "—"
}
extension Game {
    func button(
        _ name: String, _ x: Int, _ y: Int, _ w: Int, _ active: Bool = false, _ action: @escaping () -> Void
    ) {
        buttons.append((x, y, w, 36, action))
        rect(x, y, w, 36, active ? ice : chip, 8)
        text(name, x, y + 4, w, 16, active ? dark : white, true)
    }
    func row(_ name: String, _ value: String, _ x: Int, _ y: Int, _ change: @escaping (Int) -> Void) {
        text(name, x, y + 4, 174, 16, muted)
        button("−", x + 182, y, 40) { change(-1) }
        text(value, x + 222, y + 2, 136, 18, white, true)
        button("+", x + 358, y, 40) { change(1) }
    }
    func keyName(_ side: Int) -> String {
        String(UnicodeScalar(opts.keys[side])!)
    }
    func draw(_ now: Double) {
        tick(now)
        buttons.removeAll(keepingCapacity: true)
        rect(0, 0, 1001, 681, dark, 0)
        switch page {
        case .setup: setup(now)
        case .settings: settings()
        case .results: result()
        case .play, .wait, .pause: play(now)
        case .rest:
            text("第 \(round.group+1) 组完成", 0, 176, 1000, 32, white, true)
            text(reports.last?.findings.first ?? "", 50, 250, 900, 16, muted, true)
            text(
                deadline.isFinite ? "休息   \(fmt(max(0,deadline-now))) s" : "手动休息", 0, 320, 1000, 24, ice, true
            )
            button("结束并结算", 308, 408, 180) { self.page = .results }
            button("继续    Space", 512, 408, 180, true) { self.toggle() }
        }
    }
    func setup(_ now: Double) {
        rect(0, 0, 190, 680, 0x151820, 0)
        rect(24, 36, 16, 9, ice, 4)
        rect(44, 47, 16, 9, gold, 4)
        text("mytrill", 70, 24, 110, 26)
        text("训练模式", 26, 106, 130, 14, muted)
        for (i, mode) in Mode.allCases.enumerated() {
            button(mode.rawValue, 18, 150 + 56 * i, 154, p.mode == mode) { self.opts.plan.preset(mode) }
        }
        button("偏好设置", 18, 604, 154) { self.page = .settings }
        text(p.mode.rawValue, 224, 20, 440, 29)
        text(p.mode.hint, 224, 68, 460, 16, muted)
        rect(220, 116, 460, 168, panel)
        text(p.mode == .free ? "自由测速" : "\(p.bpm) BPM", 230, 132, 440, 36, ice, true)
        if p.mode != .free {
            button("−", 248, 138, 54) { self.opts.plan.bpm = max(30, self.p.bpm - 1) }
            button("+", 598, 138, 54) { self.opts.plan.bpm = min(400, self.p.bpm + 1) }
        }
        for (i, d) in Plan.divisions.enumerated() {
            button("\(d) 分", 240 + i * 86, 201, 76, p.division == d) { self.opts.plan.division = d }
        }
        let gap = 240000 / Double(p.bpm * p.division)
        text(
            p.mode == .free ? "第一击开始测速" : "间隔 \(fmt(gap)) ms   ·   每秒 \(fmt(1000/gap)) 击", 220, 246, 460, 15,
            muted, true)
        rect(220, 300, 460, 280, panel)
        row("交互长度", p.length == 0 ? "无限" : "\(p.length) 击", 250, 316) { delta in
            let sizes =
                (self.p.mode == .endurance ? Plan.ladder : Plan.lengths)
                + ([.long, .fixed, .free].contains(self.p.mode) ? [0] : [])
            let i = sizes.firstIndex(of: self.p.length) ?? 0
            self.opts.plan.length = sizes[(i + delta + sizes.count) % sizes.count]
        }
        row("流速", "\(fmt(Double(opts.speed)/10)) ×", 250, 359) {
            self.opts.speed = min(30, max(3, self.opts.speed + $0))
        }
        if p.mode != .free {
            row("起手", ["左手", "右手", "随机", "轮换"][p.start], 250, 402) {
                self.opts.plan.start = (self.p.start + $0 + 4) % 4
            }
            if p.length > 0 {
                row("组数", "\(p.groups)", 250, 445) {
                    self.opts.plan.groups = min(100, max(1, self.p.groups + $0))
                }
            }
            if p.mode == .stairs {
                row("每组增减", "\(p.step) BPM", 250, 488) {
                    self.opts.plan.step = max(-100, min(100, self.p.step + $0))
                }
            } else {
                row("预备", "\(p.countIn) 拍", 250, 488) { delta in
                    let choices = [2, 4, 8]
                    self.opts.plan.countIn =
                        choices[((choices.firstIndex(of: self.p.countIn) ?? 1) + delta + 3) % 3]
                }
            }
            if p.groups > 1 && p.length > 0 {
                row("组间休息", p.restStyle == 2 ? "手动" : "\(p.rest) 拍", 250, 531) { delta in
                    let next = ((self.p.restStyle == 2 ? 17 : self.p.rest) + delta + 18) % 18
                    self.opts.plan.restStyle = next == 17 ? 2 : 0
                    self.opts.plan.rest = min(16, next)
                }
            }
        }
        text("← → 调速    Shift 加速调整", 224, 610, 260, 15, muted)
        button("开始练习    Space", 480, 602, 200, true) { self.begin() }
        rect(710, 32, 258, 608, panel)
        text("轨道预览", 730, 50, 120, 18)
        text("\(Int(opts.travel*1000)) ms", 872, 52, 80, 15, muted)
        let preview = Round(p, first: p.start == 1 ? 1 : 0)
        lanes(preview, now.truncatingRemainder(dividingBy: 64 * preview.interval), 730, 100, 218, 468, true)
        button(opts.focus ? "专注模式   开" : "专注模式   关", 730, 582, 218, opts.focus) { self.opts.focus.toggle() }
        if audioReady() == 0 { text("未找到音频输出设备", 732, 644, 245, 14, gold) }
    }
    func lanes(_ r: Round, _ t: Double, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ preview: Bool = false) {
        let line = y + h - 70
        let half = w / 2
        rect(x, y, half, h, 0x101D28)
        rect(x + half, y, half, h, 0x211D1D)
        let start = max(0, Int(floor(t / r.interval)))
        if !r.free {
            for i in start...max(start, Int(ceil((t + opts.travel) / r.interval))) {
                if !preview
                    && ((r.count > 0 && i >= r.count) || r.filled.contains(i)
                        || r.plan.suppressed(i, audio: false))
                {
                    continue
                }
                let pos = line + Int((t - Double(i) * r.interval) / opts.travel * Double(line - y))
                if pos < y + 4 || pos > line + 12 { continue }
                let side = r.side(i)
                rect(
                    x + side * half + 5, max(y, pos - 16), half - 10, min(16, pos - y),
                    side == 0 ? ice : gold, 5)
            }
        }
        rect(x, line, w, 2, white, 0)
        for side in 0..<2 {
            let lit = !preview && (hostTime() - flash[side] < 0.1 || held.contains(opts.keys[side]))
            let c = side == 0 ? ice : gold
            rect(x + side * half + 5, line + 10, half - 10, 46, lit ? c : chip)
            text(keyName(side), x + side * half, line + 16, half, 21, lit ? dark : c, true)
        }
    }
    func play(_ now: Double) {
        let t = page == .pause ? frozen : now - zero
        lanes(round, t - Double(opts.visual) / 1000, 372, 50, 256, 540)
        if page == .wait {
            text("按任一训练键开始", 0, 286, 1000, 22, white, true)
            return
        }
        if page == .pause {
            rect(322, 218, 356, 250, panel)
            text("已暂停", 322, 234, 356, 24, white, true)
            button("继续   Space", 362, 295, 276, true) { self.toggle() }
            button("重新开始   R", 362, 345, 276) { self.begin(self.round.group) }
            button("返回配置   Esc", 362, 395, 276) { self.home() }
            return
        }
        if t < 0 { text("\(min(p.countIn,Int(ceil(-t/round.beat))))", 141, 252, 162, 54, white, true) }
        if opts.focus { return }
        text(p.mode.rawValue, 40, 40, 250, 24)
        if !round.free { text("\(round.bpm) BPM  ·  \(p.division) 分", 40, 86, 260, 18, ice) }
        text("第 \(round.group+1) / \(p.groups) 组", 40, 126, 270, 16, muted)
        text("\(round.combo)", 672, 184, 280, 60, white, true)
        text(round.free ? "TAPS" : "COMBO", 672, 260, 280, 16, muted, true)
        if !round.free {
            if let e = round.events.last {
                text(e.grade.rawValue, 662, 338, 300, 22, gold, true)
                if let d = e.error {
                    text((d < 0 ? "FAST " : "LATE ") + fmt(abs(d)) + " ms", 672, 380, 280, 18, white, true)
                }
            }
            rect(348, 624, 304, 2, muted)
            rect(499, 610, 2, 30, white)
            for hit in round.events.suffix(32) {
                if let d = hit.error {
                    rect(500 + Int(150 * d / round.window / 1000), 616, 3, 16, hit.side == 0 ? ice : gold)
                }
            }
            text("FAST", 282, 610, 65, 14, muted)
            text("LATE", 668, 610, 60, 14, muted)
        }
        button("暂停   Space", 40, 512, 180) { self.toggle() }
        button("结束结算   Enter", 40, 560, 180) { self.finish(early: true) }
    }
    func settings() {
        text("偏好设置", 48, 36, 500, 30)
        button("返回   Esc", 792, 42, 152, true) { self.home() }
        rect(44, 122, 448, 486, panel)
        rect(510, 122, 448, 486, panel)
        text("按键与音频", 68, 148, 380, 20)
        for side in 0..<2 {
            let y = 210 + side * 52
            text(side == 0 ? "左手" : "右手", 72, y, 180)
            button(capture == side ? "按字母键…" : keyName(side), 308, y, 148, capture == side) {
                self.capture = side
            }
        }
        text("可绑定 A–Z，R 保留用于重开", 72, 310, 380, 14, muted)
        for i in 0..<4 {
            let y = 368 + i * 52
            text(["节拍器", "重拍", "引导音", "击键音"][i], 72, y, 172)
            button(opts.sound[i] ? "开启" : "关闭", 308, y, 148, opts.sound[i]) { self.opts.sound[i].toggle() }
        }
        text("判定与偏移", 536, 148, 380, 20)
        row("判定范围", ["宽松", "标准", "严格"][opts.tier], 536, 210) {
            self.opts.tier = (self.opts.tier + $0 + 3) % 3
        }
        text(
            Plan.windows[opts.tier].map { "±\(Int($0))" }.joined(separator: "     ") + " ms", 536, 262, 400,
            15, muted)
        row("击键判定", "\(opts.input) ms", 536, 332) {
            self.opts.input = max(-200, min(200, self.opts.input + $0 * 5))
        }
        row("音频", "\(opts.audio) ms", 536, 390) {
            self.opts.audio = max(-200, min(200, self.opts.audio + $0 * 5))
        }
        row("画面", "\(opts.visual) ms", 536, 448) {
            self.opts.visual = max(-200, min(200, self.opts.visual + $0 * 5))
        }
        text("正值延后对应提示或判定中心。", 536, 532, 388, 15, muted)
    }
    func result() {
        let a = reports[selected]
        let r = a.round
        text("训练结算    /    " + r.plan.mode.rawValue, 44, 25, 520, 25)
        button("返回   Esc", 632, 27, 134) { self.home() }
        button("再练一次   Enter", 784, 27, 168, true) { self.begin() }
        rect(42, 92, 916, 112, panel)
        let values = [
            fmt(a.actual), fmt(a.drift), r.free ? "—" : fmt(a.ratio * 100), String(r.best),
            a.score.map(String.init) ?? "—",
        ]
        for i in 0..<5 {
            text(["平均 BPM", "首尾变化 %", "PERFECT+ %", "最高连击", "稳定性"][i], 68 + i * 180, 106, 172, 15, muted)
            text(values[i], 68 + i * 180, 136, 172, 28, ice)
        }
        text("速度曲线   ·   BPM", 54, 220, 420, 18)
        if reports.count > 1 {
            row("切换组别", "\(selected+1) / \(reports.count)", 548, 218) {
                self.selected = (self.selected + $0 + self.reports.count) % self.reports.count
            }
        }
        rect(42, 268, 916, 168, panel)
        let range = a.speeds.map(\.bpm) + (r.free ? [] : [Double(r.bpm)])
        let lo = (range.min() ?? 0) - 4
        let hi = (range.max() ?? 0) + 4
        func py(_ value: Double) -> Int32 { Int32(418 - (value - lo) / (hi - lo) * 134) }
        if !r.free {
            let y = py(Double(r.bpm))
            stroke(120, y, 936, y, Int32(gold), 1)
            text("\(r.bpm)", 56, Int(y) - 14, 62, 14, gold)
        }
        var prev: (Int32, Int32)?
        for sample in a.speeds {
            let x = Int32(120 + 812 * sample.id / max(1, a.hits.count))
            let y = py(sample.bpm)
            if let prev { stroke(prev.0, prev.1, x, y, Int32(ice), 2) }
            prev = (x, y)
        }
        let lr = a.gaps[0]
        let rl = a.gaps[1]
        text(
            "左 → 右   \(fmt(lr.isEmpty ? nil:lr.mean)) ms      右 → 左   \(fmt(rl.isEmpty ? nil:rl.mean)) ms      同手连按   \(a.repeats)      近同时   \(a.together)",
            54, 450, 894, 17)
        text(
            "FAST   \(a.errors.filter{$0<0}.count)      LATE   \(a.errors.filter{$0>0}.count)      MISS   \(a.bins[.miss,default:0])      EXTRA   \(a.bins[.extra,default:0])",
            54, 490, 892, 16, gold)
        for (i, note) in a.findings.prefix(3).enumerated() { text(note, 54, 544 + i * 34, 896, 16, muted) }
    }
}
