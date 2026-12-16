import Foundation

extension Array where Element == Double {
    public var mean: Double { isEmpty ? 0 : reduce(0, +) / Double(count) }
    public var spread: Double {
        let m = mean
        return sqrt(map { ($0 - m) * ($0 - m) }.mean)
    }
}

public struct Pace: Identifiable {
    public let id: Int
    public let bpm: Double
}

public struct Report {
    public let round: Round
    public let hits: [Strike]
    public let errors: [Double]
    public let gaps: [[Double]]
    public let speeds: [Pace]
    public let repeats, together: Int
    public let bins: [Grade: Int]
    public let actual: Double?
    public let drift: Double?
    public let score: Int?
    public let findings: [String]
    public let passed: Bool?
    public var ratio: Double {
        Double((bins[.critical] ?? 0) + (bins[.perfect] ?? 0)) / Double(max(round.events.count, 1))
    }

    public init(_ round: Round, goals: [Double] = Plan.defaultGoals) {
        self.round = round
        hits = round.events.filter { $0.time != nil }
        errors = hits.compactMap(\.error)
        bins = Dictionary(grouping: round.events, by: \.grade).mapValues(\.count)
        let scale = 240.0 / Double(round.plan.division)
        let times = hits.compactMap(\.time)
        let span = (times.last ?? 0) - (times.first ?? 0)
        actual = span > 0 ? Double(times.count - 1) * scale / span : nil
        var samples: [Pace] = []
        var same = 0
        var simultaneous = 0
        var byLane = [[Double](), [Double]()]
        let reference = round.free ? scale / max(1, actual ?? 1) : round.interval
        for i in times.indices.dropFirst() {
            let gap = times[i] - times[i - 1]
            if hits[i].side == hits[i - 1].side {
                same += 1
            } else {
                byLane[hits[i - 1].side].append(gap * 1000)
                if gap < min(0.02, reference * 0.32) { simultaneous += 1 }
            }
            let begin = max(i - 8, 0)
            let duration = times[i] - times[begin]
            if duration > 0 && (i >= 4 || i == times.count - 1) {
                samples.append(Pace(id: i + 1, bpm: Double(i - begin) * scale / duration))
            }
        }
        gaps = byLane
        speeds = samples
        repeats = same
        together = simultaneous
        let n = (times.count - 1) / 3
        if n >= 4, let last = times.last, last > times[times.count - n - 1] {
            drift = 100 * ((times[n] - times[0]) / (last - times[times.count - n - 1]) - 1)
        } else {
            drift = nil
        }
        let skew = abs(gaps[0].mean - gaps[1].mean) / (reference * 10)
        let enough = gaps.allSatisfy { $0.count >= 3 }
        var notes: [String] = []
        if let d = drift, abs(d) > goals[2] {
            let trend = d > 0 ? "加速" : "掉速"
            var detail = "尾段比起始段" + (d > 0 ? "快 " : "慢 ") + String(format: "%.1f%%", abs(d))
            if !round.free,
                let start = samples.indices.first(where: { i in
                    let slice = samples[i...].prefix(4)
                    return slice.count == 4
                        && slice.allSatisfy {
                            ($0.bpm / Double(round.bpm) - 1) * (d > 0 ? 100 : -100) > goals[2]
                        }
                })
            {
                detail += "，第 \(samples[start].id) 击起出现持续偏离"
            }
            notes.append("\(trend)趋势 · \(detail)。" + (d > 0 ? "试着跟住重拍，放松起手。" : "缩短一组的长度，稳住后再加长。"))
        }
        if enough && skew > goals[3] {
            notes.append(
                String(format: "左右间隔不均 · 两个方向相差 %.1f ms。降低速度，听清两击之间的空隙。", abs(gaps[0].mean - gaps[1].mean)))
        }
        if simultaneous > 0 { notes.append("有 \(simultaneous) 次接近同时按下，留意双手分离。") }
        if same > 0 { notes.append("有 \(same) 次同手连按，试着放慢并轮换起手。") }
        if errors.count >= 4 && Array(errors.prefix(4)).mean < -15 { notes.append("起手偏早，等预备拍结束再落键。") }
        if enough && (gaps[0] + gaps[1]).spread > reference * 180 { notes.append("交替间隔波动较大，试着打开引导音。") }
        let misses = bins[.miss, default: 0]
        let extras = bins[.extra, default: 0]
        if misses + extras > 0 { notes.append("漏击 \(misses) 次，多击 \(extras) 次。速度曲线按实际按键计算，可能受漏击与多击影响。") }
        if !round.free, !round.events.isEmpty {
            let precision =
                Double(bins[.critical, default: 0] + bins[.perfect, default: 0]) / Double(round.events.count)
            let delta = abs((actual ?? 0) / Double(round.bpm) - 1) * 100
            let stability = max(0, 1 - (gaps[0] + gaps[1]).spread / (reference * 500))
            let value = precision * 60 + max(0, 1 - delta / 25) * 20 + stability * 20
            score = enough ? Int(value.rounded()) : nil
            if let drift, enough {
                passed =
                    delta <= goals[0] && precision * 100 >= goals[1] && misses + extras == 0
                    && abs(drift) <= goals[2] && skew <= goals[3] && same == 0
            } else {
                passed = nil
            }
        } else {
            score = nil
            passed = nil
        }
        findings = notes.isEmpty ? [drift == nil ? "样本较短，至少需要 13 击来比较首尾速度。" : "首尾速度与左右间隔均未出现明显变化。"] : notes
    }
}

// Pool short bursts without including rest time in any interval.
public struct BurstSummary {
    public let groups: Int
    public let bpm, drift: Double
    public let passed: Bool
    public init?(_ reports: [Report], matching round: Round, goals: [Double]) {
        guard !round.free, (3...12).contains(round.count) else { return nil }
        let matching = reports.filter {
            $0.round.bpm == round.bpm && $0.round.count == round.count && $0.round.complete
        }
        guard matching.count >= 2 else { return nil }
        let left = matching.flatMap { $0.gaps[0] }
        let right = matching.flatMap { $0.gaps[1] }
        var start = [Double]()
        var end = [Double]()
        for item in matching {
            let t = item.hits.compactMap(\.time)
            let gaps = zip(t.dropFirst(), t).map(-)
            let n = max(1, gaps.count / 3)
            if gaps.count >= 2 {
                start += gaps.prefix(n)
                end += gaps.suffix(n)
            }
        }
        guard min(left.count, right.count, start.count, end.count) >= 3, end.mean > 0, (left + right).mean > 0
        else { return nil }
        groups = matching.count
        bpm = 240000 / Double(round.plan.division) / (left + right).mean
        drift = (start.mean / end.mean - 1) * 100
        let clean = matching.allSatisfy { $0.repeats == 0 && $0.bins[.miss] == nil && $0.bins[.extra] == nil }
        passed =
            clean && abs(bpm / Double(round.bpm) - 1) * 100 <= goals[0]
            && matching.map(\.ratio).mean * 100 >= goals[1] && abs(drift) <= goals[2]
            && abs(left.mean - right.mean) / (round.interval * 10) <= goals[3]
    }
}
