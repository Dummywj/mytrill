import SwiftUI

#if SWIFT_PACKAGE
    import TrillCore
#endif

@main
struct MyTrillApp: App {
    @StateObject var session = Session()
    var body: some Scene {
        Window("mytrill", id: "main") {
            Root(s: session)
                .frame(minWidth: 940, minHeight: 630)
                .preferredColorScheme(.dark).tint(.ice)
                .onAppear { session.install() }
                .onDisappear { session.shutdown() }
                .onReceive(
                    NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
                ) { _ in session.blur() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1040, height: 690)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { session.settings = true }.keyboardShortcut(",").disabled(
                    session.screen != .setup)
            }
        }
    }
}

struct ActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(Color.base)
            .padding(.horizontal, 20).frame(height: 44).background(
                Color.ice.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}
extension View {
    func card() -> some View {
        padding(18).background(Color.panel, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct Root: View {
    @ObservedObject var s: Session
    var body: some View {
        Group {
            switch s.screen {
            case .setup: Setup(s: s)
            case .play, .paused, .waiting: PlayView(s: s)
            case .rest:
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    VStack(spacing: 20) {
                        Text("第 \(s.round.group+1) 组完成").font(.title.bold())
                        if let report = s.reports.last {
                            Text("最高连击  \(s.round.best)     ·     左右连按错误  \(report.repeats)")
                            Text(report.findings[0]).foregroundStyle(Color.quiet)
                        }
                        if s.deadline.isFinite {
                            Text(String(format: "休息  %.1f s", max(0, s.deadline - s.now))).monospacedDigit()
                        }
                        Button("开始下一组") { s.space() }.buttonStyle(ActionStyle())
                        Button("提前结算") {
                            s.selected = s.reports.count - 1
                            s.stop()
                            s.screen = .result
                        }
                    }
                }
            case .result:
                if !s.reports.isEmpty { Results(s: s, reports: s.reports) }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.base.ignoresSafeArea())
            .sheet(
                isPresented: $s.settings,
                onDismiss: {
                    s.capture = nil
                    if s.calibration { s.calibrate() }
                    s.warning = ""
                }
            ) {
                Options(s: s)
            }
    }
}

struct Setup: View {
    @ObservedObject var s: Session
    var p: Plan { s.prefs.plan }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    HStack(alignment: .top, spacing: 3) {
                        Capsule().fill(Color.ice).frame(width: 13, height: 8)
                        Capsule().fill(Color.amber).frame(width: 13, height: 8).offset(y: 9)
                    }.frame(height: 26).offset(y: -4)
                    Text("mytrill").font(.system(size: 24, weight: .black, design: .rounded))
                }.padding(.bottom, 30).padding(.leading, 10)
                Text("训练模式").font(.caption.bold()).foregroundStyle(Color.quiet).padding(.leading, 12).padding(
                    .bottom, 6)
                ForEach(Mode.allCases, id: \.self) { mode in
                    Button {
                        s.prefs.plan.preset(mode)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: mode.symbol).frame(width: 20)
                            Text(mode.rawValue)
                            Spacer()
                        }.padding(12).contentShape(Rectangle())
                            .background(
                                p.mode == mode ? Color.ice.opacity(0.13) : .clear,
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                            .foregroundStyle(p.mode == mode ? Color.ice : .white.opacity(0.8))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Button {
                    s.settings = true
                } label: {
                    Label("偏好设置", systemImage: "slider.horizontal.3")
                    Spacer()
                    Text("⌘ ,").foregroundStyle(Color.quiet)
                }.buttonStyle(.plain).padding(12)
            }.padding(16).frame(width: 186).background(Color(hex: 0x151820).ignoresSafeArea())
            VStack(alignment: .leading, spacing: 18) {
                Text(p.mode.rawValue).font(.largeTitle.bold())
                Text(p.mode.hint).foregroundStyle(Color.quiet).padding(.top, -12)
                ScrollView {
                    VStack(spacing: 14) {
                        tempo
                        controls
                    }
                }.scrollIndicators(.hidden)
                HStack {
                    Text("\(s.prefs.names[0]) + \(s.prefs.names[1])  双键就绪").foregroundStyle(Color.quiet)
                    Spacer()
                    Button {
                        s.begin()
                    } label: {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("开始练习")
                            Text(s.prefs.names[2]).font(.caption.bold()).opacity(0.65)
                        }
                    }.buttonStyle(ActionStyle())
                }
            }.padding(26)
            preview.frame(width: 260).padding(.vertical, 26).padding(.trailing, 24)
        }
    }
    var tempo: some View {
        VStack(spacing: 12) {
            if p.mode != .free {
                HStack {
                    Button {
                        s.prefs.plan.bpm = max(30, p.bpm - 1)
                    } label: {
                        Image(systemName: "minus")
                    }
                    Spacer()
                    TextField("BPM", value: $s.prefs.plan.bpm, formatter: number(30, 400))
                        .frame(width: 118).multilineTextAlignment(.center).textFieldStyle(.plain)
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                    Text("BPM").bold().foregroundStyle(Color.ice)
                    Spacer()
                    Button {
                        s.prefs.plan.bpm = min(400, p.bpm + 1)
                    } label: {
                        Image(systemName: "plus")
                    }
                }.controlSize(.large)
                Slider(
                    value: Binding(get: { Double(p.bpm) }, set: { s.prefs.plan.bpm = Int($0) }), in: 30...400,
                    step: 1)
            }
            Picker("细分", selection: $s.prefs.plan.division) {
                ForEach(Plan.divisions, id: \.self) { Text("\($0) 分") }
            }.pickerStyle(.segmented).labelsHidden()
            if p.mode == .free {
                Text("细分仅用于结算时换算等效 BPM").foregroundStyle(Color.quiet)
            } else {
                let nps = Double(p.bpm * p.division) / 240
                Text(String(format: "每秒 %.2f 击     ·     间隔 %.1f ms", nps, 1000 / nps)).monospacedDigit()
                    .foregroundStyle(Color.quiet)
            }
        }.card()
    }
    var controls: some View {
        VStack(spacing: 13) {
            HStack {
                Text("交互长度")
                Spacer()
                Menu(p.length == 0 ? "无限" : "\(p.length) 击") {
                    ForEach(Plan.lengths, id: \.self) { n in Button("\(n)") { s.prefs.plan.length = n } }
                    if ![.stairs, .fade, .endurance].contains(p.mode) {
                        Button("无限") { s.prefs.plan.length = 0 }
                    }
                }.frame(width: 90)
                if p.length > 0 { field($s.prefs.plan.length, 1, 9999) }
            }
            if p.mode != .free {
                Picker("起手", selection: $s.prefs.plan.start) {
                    Text("左手").tag(0)
                    Text("右手").tag(1)
                    Text("随机").tag(2)
                    Text("轮换").tag(3)
                }.pickerStyle(.segmented)
                HStack {
                    Picker("预备", selection: $s.prefs.plan.countIn) {
                        ForEach([2, 4, 8], id: \.self) { Text("\($0) 拍") }
                    }.frame(width: 120)
                    Spacer()
                    if p.length > 0 {
                        Text("组数")
                        field($s.prefs.plan.groups, 1, 100)
                    }
                }
                if p.mode == .stairs {
                    HStack {
                        Text("每组增减 BPM")
                        Spacer()
                        field($s.prefs.plan.step, -100, 100)
                    }
                }
                if p.mode == .fade {
                    HStack {
                        Text("静音 / 隐轨 / 恢复 (%)")
                        Spacer()
                        field($s.prefs.plan.muteAt, 0, p.restore - 1)
                        field($s.prefs.plan.hideAt, 0, p.restore - 1)
                        field($s.prefs.plan.restore, max(p.hideAt, p.muteAt) + 1, 100)
                    }
                }
                if p.groups > 1 && p.length > 0 {
                    HStack {
                        Picker("组间", selection: $s.prefs.plan.restStyle) {
                            Text("按拍休息").tag(0)
                            Text("按秒休息").tag(1)
                            Text("手动继续").tag(2)
                        }
                        if p.restStyle != 2 { field($s.prefs.plan.rest, 0, 300) }
                    }
                }
            }
        }.card()
    }
    func number(_ min: Int, _ max: Int) -> NumberFormatter {
        let fmt = NumberFormatter()
        fmt.allowsFloats = false
        fmt.minimum = NSNumber(value: min)
        fmt.maximum = NSNumber(value: max)
        return fmt
    }
    func field(_ b: Binding<Int>, _ low: Int, _ high: Int) -> some View {
        HStack(spacing: 3) {
            TextField("", value: b, formatter: number(low, high)).frame(width: 46).multilineTextAlignment(
                .center)
            Stepper("", value: b, in: low...high).labelsHidden()
        }
    }
    var preview: some View {
        let r = Round(p, first: p.start == 1 ? 1 : 0)
        return VStack(spacing: 14) {
            HStack {
                Text("轨道预览").bold()
                Spacer()
                Text(String(format: "%.0f ms", s.prefs.travel * 1000)).foregroundStyle(Color.quiet)
            }
            TimelineView(.animation) { _ in
                Lanes(
                    p: s.prefs, round: r, time: s.now.truncatingRemainder(dividingBy: r.interval * 64),
                    preview: true)
            }
            HStack {
                Text("流速")
                Spacer()
                Text(String(format: "%.1f ×", s.prefs.speed)).bold()
            }
            Slider(value: $s.prefs.speed, in: 0.3...3, step: 0.1)
            Toggle("专注模式", isOn: $s.prefs.focus).toggleStyle(.switch).frame(
                maxWidth: .infinity, alignment: .leading)
        }.card()
    }
}
