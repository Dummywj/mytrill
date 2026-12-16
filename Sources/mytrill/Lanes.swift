import SwiftUI

#if SWIFT_PACKAGE
    import TrillCore
#endif

extension Color {
    init(hex: Int) {
        self.init(
            red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255)
    }
    static let ice = Color(hex: 0x61DCFF), base = Color(hex: 0x101218), panel = Color(hex: 0x1A1D26)
    static let quiet = Color(hex: 0x9FA9BB), amber = Color(hex: 0xFFB454)
}

extension Grade {
    var tint: Color {
        switch self {
        case .critical: .amber
        case .perfect: .yellow
        case .great: .pink
        case .good: .mint
        case .extra, .miss: .red
        case .free: .ice
        }
    }
}

struct Lanes: View {
    let p: Preferences
    let round: Round
    let time: Double
    var flashes = [0.0, 0.0]
    var preview = false
    var body: some View {
        Canvas { ctx, size in
            let w = size.width / 2
            let y = size.height * p.line
            let dt = round.interval
            let t = time - p.visual / 1000
            let h = p.circle ? min(44, w * 0.65) : p.height
            let colors = p.colors.map(Color.init(hex:))
            func rect(
                _ x: Double, _ top: Double, _ width: Double, _ height: Double, _ color: Color,
                _ radius: Double = 0
            ) {
                ctx.fill(
                    Path(
                        roundedRect: CGRect(x: x, y: top, width: width, height: height), cornerRadius: radius),
                    with: .color(color))
            }
            for side in 0..<2 {
                let x = Double(side) * w
                let c = colors[side]
                let f = flashes[side]
                let bg = Gradient(colors: [
                    c.opacity(0.015), c.opacity(0.09 + ((p.effects[5] ? f : 0) * 0.24)),
                ])
                ctx.fill(
                    Path(CGRect(x: x, y: 0, width: w, height: size.height)),
                    with: .linearGradient(bg, startPoint: .zero, endPoint: CGPoint(x: 0, y: y)))
                rect(x, 0, 1, size.height, .white.opacity(0.08))
                rect(
                    x + 4, y + 7, w - 8, min(50, size.height - y - 10),
                    c.opacity(0.12 + (p.effects[0] ? f * 0.72 : 0)), 8)
                let label = Text(p.names[side]).font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(c)
                ctx.draw(label, at: CGPoint(x: x + w / 2, y: y + 7 + min(50, size.height - y - 10) / 2))
                if f > 0 && p.effects[1] {
                    let glow = Gradient(colors: [.clear, c.opacity(f * 0.6)])
                    ctx.fill(
                        Path(CGRect(x: x, y: y - 90, width: w, height: 90)),
                        with: .linearGradient(
                            glow, startPoint: CGPoint(x: 0, y: y - 90), endPoint: CGPoint(x: 0, y: y)))
                }
                if f > 0 && p.effects[3] {
                    for j in 0..<9 {
                        let top = y - (1 - f) * Double((j * 47) % 83 + 18)
                        rect(x + w * Double(j + 1) / 10, top, 3, 4, c.opacity(f), 2)
                    }
                }
            }
            if !round.free {
                let first = max(0, Int(floor((t - 0.15) / dt)))
                let last = max(first, Int(ceil((t + p.travel) / dt)))
                for i in first...last {
                    if !preview && ((round.count > 0 && i >= round.count) || round.filled.contains(i)) {
                        continue
                    }
                    if !preview && round.plan.suppressed(i, audio: false) { continue }
                    let bottom = y * (1 + (t - Double(i) * dt) / p.travel)
                    guard bottom > 0 && bottom <= y + h else { continue }
                    let side = round.side(i)
                    let nw = p.circle ? h : w - 10
                    let x = Double(side) * w + (w - nw) / 2
                    let alpha = min(1, bottom / max(1, p.fade * y))
                    rect(x, bottom - h, nw, h, colors[side].opacity(alpha), p.circle ? h / 2 : p.radius)
                    if !p.circle { rect(x + 3, bottom - h + 1, nw - 6, 2, .white.opacity(0.35 * alpha), 1) }
                }
            }
            rect(0, y - 1, w * 2, 2, .white)
        }
        .background(Color(hex: 0x090B11))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.08)))
    }
}

struct ErrorStrip: View {
    let events: ArraySlice<Strike>
    let p: Preferences
    var body: some View {
        HStack(spacing: 12) {
            Text("FAST")
            Canvas { ctx, size in
                let w = size.width
                let scale = w / 2 / p.windows[3]
                let errors = events.suffix(32).compactMap(\.error)
                func mark(_ x: Double, _ width: Double, _ y: Double, _ height: Double, _ c: Color) {
                    ctx.fill(
                        Path(CGRect(x: x - width / 2, y: y, width: width, height: height)), with: .color(c))
                }
                mark(w / 2, w, 12, 2, .white.opacity(0.25))
                mark(w / 2, 1, 2, 22, .white)
                for (i, e) in events.suffix(32).enumerated() {
                    if let value = e.error {
                        mark(
                            w / 2 + value * scale, 2, 6, 14,
                            Color(hex: p.colors[e.side]).opacity(0.35 + Double(i) / 50))
                    }
                }
                if !errors.isEmpty { mark(w / 2 + errors.mean * scale, 6, 0, 4, .white) }
            }.frame(width: 252, height: 26)
            Text("LATE")
        }.font(.caption.bold()).foregroundStyle(Color.quiet)
    }
}

struct PlayView: View {
    @ObservedObject var s: Session
    var p: Preferences { s.prefs }
    var r: Round { s.round }
    var body: some View {
        TimelineView(.animation) { _ in
            let t = s.time
            let flashes = s.flashes.map { max(0, 1 - (s.now - $0) / 0.16) }
            let focus = p.focus && t >= 0
            ZStack {
                VStack {
                    HStack {
                        Button {
                            s.home()
                        } label: {
                            Label("退出", systemImage: "chevron.left")
                        }
                        if !focus && p.show[5] {
                            Text(r.plan.mode.rawValue)
                            if !r.free { Text("\(r.bpm) BPM  ·  \(r.plan.division) 分") }
                        }
                        Spacer()
                        if !focus && p.show[4] {
                            Text("第 \(r.group+1) / \(r.plan.groups) 组")
                            Text(
                                "\(r.free ? r.events.count : r.cursor) / \(r.count == 0 ? "∞" : String(r.count))"
                            )
                        }
                        if s.screen == .play { Button("暂停") { s.pause() } }
                        if !r.events.isEmpty { Button("结束并结算") { s.finish(early: true) } }
                    }
                    .opacity(focus && s.screen == .play ? 0.12 : 1)
                    .padding(.horizontal, 24).frame(height: 40)
                    ProgressView(value: Double(r.free ? r.events.count : r.cursor) / Double(max(1, r.count)))
                        .opacity(!focus && p.show[4] && r.count > 0 ? 1 : 0)
                    Spacer()
                    if !s.warning.isEmpty { Text(s.warning).foregroundStyle(.orange) }
                    ErrorStrip(events: r.events.suffix(96), p: p).opacity(
                        focus || !p.show[3] || r.free ? 0 : 1)
                }
                Lanes(p: p, round: r, time: t, flashes: flashes)
                    .frame(width: p.width).padding(.vertical, 62)
                    .offset(x: p.effects[4] ? (flashes[0] - flashes[1]) * 3 : 0)
                if !focus {
                    feedback.scaleEffect(p.font).offset(x: (p.width / 2 + 130) * (p.leftInfo ? -1 : 1))
                }
                if s.screen == .paused {
                    Color.black.opacity(0.76)
                    VStack(spacing: 20) {
                        Text("已暂停").font(.title.bold())
                        Button("继续练习") { s.space() }.buttonStyle(ActionStyle())
                        Button("重新开始本组") { s.begin(r.group) }
                        if !r.events.isEmpty { Button("结束并结算") { s.finish(early: true) } }
                        Button("返回配置") { s.home() }
                    }
                } else if s.screen == .waiting {
                    Text("敲击任一训练键开始").font(.headline)
                } else if t < 0 {
                    Text("\(Int(ceil(-t/r.beat)) > r.plan.countIn ? "准备" : String(Int(ceil(-t/r.beat))))")
                        .font(.system(size: 48, weight: .black, design: .rounded))
                        .offset(x: (p.width / 2 + 110) * (p.leftInfo ? 1 : -1))
                }
            }
        }
    }
    var feedback: some View {
        VStack(spacing: 8) {
            if p.show[0] {
                Text("\(r.combo)").font(.system(size: 52, weight: .heavy, design: .rounded))
                Text(r.free ? "TAPS" : "COMBO").tracking(2).foregroundStyle(Color.quiet)
            }
            if let e = r.events.last, !r.free {
                if p.show[1] {
                    Text(e.grade.rawValue).bold().foregroundStyle(
                        e.grade == .miss && !p.effects[6] ? Color.gray : e.grade.tint
                    )
                    .scaleEffect(p.effects[2] ? 1 + max(0, 1 - (s.now - s.flashes[e.side]) / 0.12) * 0.14 : 1)
                }
                if let error = e.error, p.show[2] {
                    Text(
                        (error < 0 ? "FAST " : "LATE ")
                            + (p.show[6] ? String(format: "%.0f ms", abs(error)) : "")
                    )
                    .foregroundStyle(error < 0 ? Color.ice : Color.amber)
                }
            }
        }.monospacedDigit()
    }
}
