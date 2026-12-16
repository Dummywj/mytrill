import SwiftUI

#if SWIFT_PACKAGE
    import TrillCore
#endif

struct Options: View {
    @ObservedObject var s: Session
    @State private var tab = 0
    @State private var device = ""
    var p: Preferences { s.prefs }
    var body: some View {
        VStack {
            HStack {
                Text("偏好设置").font(.title2.bold())
                Spacer()
                Button("完成") { s.settings = false }.keyboardShortcut(.defaultAction)
            }
            Picker("", selection: $tab) {
                ForEach(["键位", "轨道", "反馈", "音频", "判定", "延迟校准"].indices, id: \.self) { i in
                    Text(["键位", "轨道", "反馈", "音频", "判定", "延迟校准"][i])
                }
            }.pickerStyle(.segmented).labelsHidden()
                .onChange(of: tab) { _, _ in
                    if s.calibration { s.calibrate() }
                    s.capture = nil
                    s.warning = ""
                }
            if !s.warning.isEmpty { Text(s.warning).foregroundStyle(.orange) }
            Form {
                switch tab {
                case 0: keys
                case 1: lanes
                case 2: feedback
                case 3: sounds
                case 4: judging
                default: calibration
                }
            }.formStyle(.grouped)
        }.padding(20).frame(width: 640, height: 560)
    }
    var keys: some View {
        Group {
            Section("点击后按下新键，Esc 取消。训练按键不支持组合键。") {
                ForEach(0..<8, id: \.self) { i in
                    LabeledContent(["左手", "右手", "开始 / 暂停", "重开当前组", "返回配置", "再练一次", "降低 BPM", "提高 BPM"][i]) {
                        Button(s.capture == i ? "请按键…" : p.names[i]) { s.capture = i }
                    }
                }
            }
            Button("恢复默认键位") {
                s.capture = nil
                s.prefs.names = Preferences().names
                s.prefs.keys = Preferences().keys
            }
        }
    }
    func slider(_ label: String, _ v: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double = 1)
        -> some View
    {
        LabeledContent(label) {
            Slider(value: v, in: range, step: step).frame(width: 185)
            Text(v.wrappedValue.formatted(.number.precision(.fractionLength(0...2)))).monospacedDigit().frame(
                width: 54)
        }
    }
    func color(_ i: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: p.colors[i]) },
            set: { value in
                if let c = NSColor(value).usingColorSpace(.sRGB) {
                    s.prefs.colors[i] =
                        Int(c.redComponent * 255) * 65536 + Int(c.greenComponent * 255) * 256
                        + Int(c.blueComponent * 255)
                }
            })
    }
    var lanes: some View {
        Group {
            Section("轨道与音符") {
                slider("宽度 · pt", $s.prefs.width, 140...380, 5)
                slider("判定线高度比例", $s.prefs.line, 0.55...0.85, 0.01)
                slider("顶部渐隐比例", $s.prefs.fade, 0...0.5, 0.01)
                Toggle("圆形音符", isOn: $s.prefs.circle)
                if !p.circle {
                    slider("厚度", $s.prefs.height, 6...34)
                    slider("圆角", $s.prefs.radius, 0...17)
                }
                ColorPicker("左手", selection: color(0), supportsOpacity: false)
                ColorPicker("右手", selection: color(1), supportsOpacity: false)
            }
            Section("判定反馈") {
                Toggle("反馈放在左侧", isOn: $s.prefs.leftInfo)
                slider("字号倍率", $s.prefs.font, 0.7...1.3, 0.1)
            }
        }
    }
    var feedback: some View {
        Group {
            Section("常规模式显示项") {
                ForEach(0..<7, id: \.self) { i in
                    Toggle(
                        ["Combo", "判定", "FAST / LATE", "偏差条", "进度", "目标速度和模式", "偏差毫秒数"][i],
                        isOn: $s.prefs.show[i])
                }
            }
            Section("打击效果") {
                HStack {
                    Button("极简") { s.prefs.effects = [true, false, false, false, false, false, true] }
                    Button("标准") { s.prefs.effects = Preferences().effects }
                    Button("华丽") { s.prefs.effects = Array(repeating: true, count: 7) }
                }
                ForEach(0..<7, id: \.self) { i in
                    Toggle(
                        ["按键点亮", "命中光效", "文字动画", "粒子", "轨道震动", "轨道闪烁", "红色 MISS"][i],
                        isOn: $s.prefs.effects[i])
                }
            }
        }
    }
    var sounds: some View {
        Section("音量") {
            ForEach(0..<4, id: \.self) { i in
                HStack {
                    Toggle(["节拍器", "重拍音", "交互引导音", "实际击键音"][i], isOn: $s.prefs.sound[i]).toggleStyle(
                        .checkbox)
                    Spacer()
                    Slider(value: $s.prefs.level[i], in: 0...1).frame(width: 240)
                }
            }
            Toggle("左右击键区分音高与声像", isOn: $s.prefs.stereo)
        }
    }
    var judging: some View {
        Group {
            Section("判定范围 · ± ms，最大值受相邻音符间隔限制") {
                Picker("档位", selection: $s.prefs.tier) {
                    Text("宽松").tag(0)
                    Text("标准").tag(1)
                    Text("严格").tag(2)
                    Text("自定义").tag(3)
                }.pickerStyle(.segmented)
                ForEach(0..<4, id: \.self) { i in
                    let name = Grade.allCases[i].rawValue
                    if p.tier == 3 {
                        let low = i == 0 ? 1 : p.custom[i - 1] + 1
                        let high = i == 3 ? 150 : p.custom[i + 1] - 1
                        Stepper("\(name)    \(Int(p.custom[i]))", value: $s.prefs.custom[i], in: low...high)
                    } else {
                        LabeledContent(name, value: "\(Int(p.windows[i]))")
                    }
                }
            }
            Section("达标条件 · 无漏击、多击或同手连按") {
                slider("速度偏差上限 %", $s.prefs.goals[0], 1...25)
                slider("PERFECT+ 下限 %", $s.prefs.goals[1], 50...100)
                slider("首尾速度变化上限 %", $s.prefs.goals[2], 1...30)
                slider("双手间隔差上限 %", $s.prefs.goals[3], 1...50)
            }
        }
    }
    var calibration: some View {
        Group {
            Section("偏移 · ms，正值延后对应的提示或判定中心") {
                slider("音频", $s.prefs.audio, -200...200)
                slider("视觉", $s.prefs.visual, -200...200)
                slider("击键判定", $s.prefs.input, -250...250)
            }
            Section("120 BPM · 跟随提示音按训练键，结果包含你的击键习惯") {
                Button(s.calibration ? "停止校准" : "开始校准") { s.calibrate() }
                if let last = s.offsets.last {
                    Text(
                        String(
                            format: "已采集 %d 击   最近 %+.1f ms   建议 %+.1f ms", s.offsets.count, last,
                            s.correction))
                    Button("应用建议值") { s.prefs.input = s.correction.rounded() }.disabled(s.offsets.count < 6)
                }
            }
            Section("设备预设") {
                HStack {
                    TextField("输入设备名称", text: $device)
                    Button("保存当前偏移") { s.prefs.devices[device] = [p.audio, p.visual, p.input] }.disabled(
                        device.isEmpty)
                }
                ForEach(p.devices.keys.sorted(), id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        Button("应用") {
                            if let v = p.devices[name] {
                                s.prefs.audio = v[0]
                                s.prefs.visual = v[1]
                                s.prefs.input = v[2]
                            }
                        }
                        Button("删除") { s.prefs.devices[name] = nil }
                    }
                }
            }
        }
    }
}
