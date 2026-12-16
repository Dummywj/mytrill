import Charts
import SwiftUI

#if SWIFT_PACKAGE
    import TrillCore
#endif

struct Results: View {
    @ObservedObject var s: Session
    @State private var point: Int?
    // Keep the finished session alive while SwiftUI removes the outgoing view.
    let reports: [Report]
    var a: Report { reports[reports.indices.contains(s.selected) ? s.selected : 0] }
    var r: Round { a.round }
    func num(_ v: Double?, _ suffix: String = "") -> String {
        guard let v else { return "—" }
        return String(format: "%.1f", v) + suffix
    }
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button("‹ 返回配置") { s.home() }
                Text("训练结算").font(.title.bold())
                Text(r.plan.mode.rawValue).foregroundStyle(Color.quiet)
                if !r.free { Text("\(r.bpm) BPM · \(r.plan.division) 分") }
                Spacer()
                if reports.count > 1 {
                    Picker("", selection: $s.selected) {
                        ForEach(reports.indices, id: \.self) { i in Text("第 \(i+1) 组") }
                    }.frame(width: 130)
                }
                Button("再练一次  ↵") { s.begin() }.buttonStyle(ActionStyle())
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    metrics
                    ForEach(a.findings, id: \.self) { Text($0).foregroundStyle(Color.quiet) }
                    if !a.speeds.isEmpty { pace }
                    if !r.free { accuracy }
                    hands
                    if reports.count > 1 { groups }
                    DisclosureGroup("逐击详情 · 时间相对第一拍，单位 ms") { details }
                        .card()
                }
            }
        }.padding(24).monospacedDigit()
    }
    func stat(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.caption).foregroundStyle(Color.quiet)
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    var metrics: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if !r.free {
                    stat("稳定性", a.score.map { "\($0) / 100" } ?? "—")
                    stat("PERFECT+", num(a.ratio * 100, "%"))
                    stat("目标", a.passed.map { $0 ? "达标" : "未达标" } ?? "样本少")
                }
                stat("平均 BPM", num(a.actual))
                stat("首尾变化", num(a.drift, "%"))
                stat(r.free ? "总击数" : "最高连击", "\(r.best)")
            }
            if !r.free {
                HStack {
                    ForEach(Grade.allCases.dropLast(), id: \.self) { g in
                        Text("\(g.rawValue)  \(a.bins[g,default:0])").foregroundStyle(g.tint)
                        Spacer()
                    }
                }.font(.caption.bold())
                DisclosureGroup("评分说明") {
                    Text(
                        "PERFECT+ 占 60 分，平均速度占 20 分（偏差达 25% 时为零），交替间隔标准差占 20 分（达目标间隔一半时为零），后两项线性扣分。双向各至少 3 个间隔才评分，首尾比较至少 13 击。"
                    ).foregroundStyle(Color.quiet)
                }.font(.caption)
            }
        }.card()
    }
    var pace: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("速度变化").font(.headline)
                Text("最近至多 8 个间隔 · 横轴为击键序号").foregroundStyle(Color.quiet)
                Spacer()
                if let point, let sample = a.speeds.first(where: { $0.id == point }) {
                    Text("第 \(point) 击   \(num(sample.bpm)) BPM").foregroundStyle(Color.ice)
                }
            }
            Chart {
                ForEach(a.speeds) { item in
                    LineMark(x: .value("击", item.id), y: .value("BPM", item.bpm)).foregroundStyle(Color.ice)
                }
                if !r.free {
                    RuleMark(y: .value("目标", r.bpm)).lineStyle(.init(dash: [5, 4])).foregroundStyle(
                        Color.amber)
                }
                if let point { RuleMark(x: .value("击", point)).foregroundStyle(Color.quiet) }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartOverlay { chart in
                GeometryReader { geo in
                    Rectangle().fill(.clear).contentShape(Rectangle()).onContinuousHover { phase in
                        if case .active(let pos) = phase, let frame = chart.plotFrame {
                            point = chart.value(atX: pos.x - geo[frame].minX, as: Int.self)
                        } else {
                            point = nil
                        }
                    }
                }
            }.frame(height: 156)
        }.card()
    }
    var accuracy: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading) {
                Text(
                    "击键偏差 · ms    FAST \(a.errors.filter{$0<0}.count)    LATE \(a.errors.filter{$0>0}.count)"
                ).bold()
                Chart {
                    RuleMark(y: .value("准点", 0)).foregroundStyle(Color.quiet)
                    ForEach(a.hits) { hit in
                        if let err = hit.error, let i = hit.index {
                            PointMark(x: .value("音符", i + 1), y: .value("ms", err)).foregroundStyle(
                                Color(hex: s.prefs.colors[hit.side]))
                        }
                    }
                }
            }
            VStack(alignment: .leading) {
                Text("偏差分布 · 每格 5 ms").bold()
                let counts = Dictionary(grouping: a.errors, by: { Int(floor($0 / 5)) * 5 }).mapValues(\.count)
                Chart(counts.keys.sorted(), id: \.self) { x in
                    BarMark(x: .value("ms", x), y: .value("次数", counts[x] ?? 0)).foregroundStyle(
                        x < 0 ? Color.ice : Color.amber)
                }
            }
        }.frame(height: 160).card()
    }
    var hands: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                stat("左 → 右", num(a.gaps[0].isEmpty ? nil : a.gaps[0].mean, " ms"))
                stat("右 → 左", num(a.gaps[1].isEmpty ? nil : a.gaps[1].mean, " ms"))
                stat("间隔标准差", num((a.gaps[0] + a.gaps[1]).spread, " ms"))
                stat("同手连按", "\(a.repeats)")
                stat("接近同时", "\(a.together)")
            }
            if !r.free {
                ForEach(0..<2, id: \.self) { i in
                    let errors = a.hits.filter { $0.side == i }.compactMap(\.error)
                    Text(
                        "\(i == 0 ? "左手" : "右手")    FAST \(errors.filter{$0<0}.count)    LATE \(errors.filter{$0>0}.count)    平均偏差 \(num(errors.isEmpty ? nil : errors.mean," ms"))"
                    )
                    .foregroundStyle(Color(hex: s.prefs.colors[i]))
                }
            }
        }.card()
    }
    var groups: some View {
        VStack(alignment: .leading) {
            Text("各组表现").font(.headline)
            if let pool = BurstSummary(reports, matching: r, goals: s.prefs.goals) {
                Text(
                    "同速同长度共 \(pool.groups) 组 · \(pool.passed ? "达标" : "未达标")    \(num(pool.bpm)) BPM    组内首尾变化 \(num(pool.drift,"%"))"
                ).foregroundStyle(Color.ice)
            }
            ForEach(reports.indices, id: \.self) { i in
                let v = reports[i]
                HStack {
                    Button("第 \(i+1) 组") { s.selected = i }
                    Text(
                        "目标 \(v.round.bpm) BPM    实际 \(num(v.actual)) BPM    PERFECT+ \(num(v.ratio*100,"%"))    速度变化 \(num(v.drift,"%"))"
                    )
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }
    var details: some View {
        var last: Double?
        let gaps = r.events.map { e -> Double? in
            guard let t = e.time else { return nil }
            defer { last = t }
            return last.map { (t - $0) * 1000 }
        }
        return LazyVStack {
            row(["序号", "手", "目标", "实际", "偏差", "距上次击键", "判定"])
            ForEach(r.events) { e in
                row([
                    e.index.map { String($0 + 1) } ?? "—", e.side == 0 ? "左" : "右",
                    num(e.target.map { $0 * 1000 }), num(e.time.map { $0 * 1000 }), num(e.error),
                    num(gaps[e.id]), e.grade.rawValue,
                ])
            }
        }
    }
    func row(_ cells: [String]) -> some View {
        HStack {
            ForEach(cells.indices, id: \.self) { i in Text(cells[i]).font(.caption).frame(maxWidth: .infinity)
            }
        }
    }
}
