import Foundation

public enum Mode: String, CaseIterable, Codable {
    case fixed = "定速练习"
    case bursts = "短组重复"
    case long = "长交互"
    case stairs = "阶梯练习"
    case free = "自由测速"
    case fade = "节拍消隐"
    case endurance = "高速耐力"
    public var hint: String {
        switch self {
        case .fixed: "保持均匀的左右交替，听准每一拍。"
        case .bursts: "分组练习短交互，留意起手与收尾。"
        case .long: "拉长连续交替，感受速度是否漂移。"
        case .stairs: "每组调整一次速度，步幅可正可负。"
        case .free: "第一击开始计时，按自己的节奏交替。"
        case .fade: "提示逐段消失，再恢复，尝试维持原速。"
        case .endurance: "保持速度，每两组增加一次交互长度。"
        }
    }
}

public struct Plan: Codable {
    public init(
        mode: Mode = .fixed, bpm: Int = 160, division: Int = 16, length: Int = 32, groups: Int = 1,
        start: Int = 0, countIn: Int = 4
    ) {
        self.mode = mode
        self.bpm = bpm
        self.division = division
        self.length = length
        self.groups = groups
        self.start = start
        self.countIn = countIn
    }
    public static let defaultGoals = [3.0, 90, 5, 10]
    public static let windows = [[22.0, 45, 65, 90], [15, 30, 45, 60], [10, 20, 30, 45]]
    public static let divisions = [8, 12, 16, 24, 32]
    public var mode = Mode.fixed
    public var bpm = 160, division = 16, length = 32, groups = 1, step = 5
    public var start = 0, restStyle = 0, rest = 4, countIn = 4
    public var muteAt = 25, hideAt = 50, restore = 75
    public static let lengths = [3, 5, 7, 9, 11, 13, 16, 17, 24, 25, 32, 33, 48, 64, 96, 128, 256]
    public static let ladder = [8, 12, 16, 24, 32, 48, 64, 96, 128, 192, 256, 384, 512]
    public mutating func preset(_ value: Mode) {
        mode = value
        (bpm, length, groups) =
            switch value {
            case .fixed: (160, 32, 1)
            case .bursts: (180, 9, 8)
            case .long: (160, 128, 1)
            case .stairs: (160, 32, 6)
            case .free: (160, 64, 1)
            case .fade: (160, 64, 3)
            case .endurance: (210, 8, 10)
            }
    }
    public func speed(_ group: Int) -> Int {
        min(400, max(30, bpm + (mode == .stairs ? step * group : 0)))
    }
    public func count(_ group: Int) -> Int {
        guard mode == .endurance, length > 0 else { return length }
        let sizes = [length] + Self.ladder.filter { $0 > length }
        return sizes[min(group / 2, sizes.count - 1)]
    }
    public func suppressed(_ index: Int, audio: Bool) -> Bool {
        guard mode == .fade, index >= 0 else { return false }
        let progress = (index % max(1, length)) * 100 / max(1, length)
        return progress >= (audio ? muteAt : hideAt) && progress < restore
    }
}

public enum Grade: String, CaseIterable {
    case critical = "CRITICAL PERFECT"
    case perfect = "PERFECT"
    case great = "GREAT"
    case good = "GOOD"
    case miss = "MISS"
    case extra = "EXTRA"
    case free = "TAP"
}

public struct Strike: Identifiable {
    public let id: Int
    public let index: Int?
    public let side: Int
    public let target: Double?
    public let time: Double?
    public let grade: Grade
    public var error: Double? {
        guard let target, let time else { return nil }
        return (time - target) * 1000
    }
}

// All times are seconds relative to the first target. Match only the nearest
// slot on this lane, so a duplicate cannot consume the next alternating pair.
public final class Round {
    public let plan: Plan
    public let group, first: Int
    public let limits: [Double]
    public var bpm: Int { plan.speed(group) }
    public var count: Int { plan.count(group) }
    public var beat: Double { 60 / Double(bpm) }
    public var interval: Double { beat * 4 / Double(plan.division) }
    public var window: Double { min(limits[3] / 1000, interval) }
    public var free: Bool { plan.mode == .free }
    public private(set) var events: [Strike] = []
    public private(set) var filled = Set<Int>()
    public private(set) var cursor = 0, combo = 0, best = 0
    public var complete: Bool { count > 0 && (free ? events.count : cursor) >= count }

    public init(_ plan: Plan, group: Int = 0, limits: [Double] = Plan.windows[1], first: Int? = nil) {
        self.plan = plan
        self.group = group
        self.limits = limits
        self.first =
            first ?? (plan.start == 2 ? Int.random(in: 0...1) : plan.start == 3 ? group % 2 : plan.start)
    }
    public func side(_ i: Int) -> Int { (first + i) % 2 }
    private func record(_ index: Int?, _ lane: Int, _ time: Double?, _ grade: Grade) {
        events.append(
            Strike(
                id: events.count, index: index, side: lane,
                target: free ? nil : index.map { Double($0) * interval }, time: time, grade: grade))
        combo = grade == .miss || grade == .extra ? 0 : combo + 1
        best = max(best, combo)
    }
    public func advance(_ time: Double) {
        guard !free else { return }
        while !complete && Double(cursor) * interval + window < time {
            if !filled.contains(cursor) { record(cursor, side(cursor), nil, .miss) }
            cursor += 1
        }
    }
    public func hit(_ lane: Int, at time: Double) {
        guard !complete else { return }
        if free {
            record(events.count, lane, time, .free)
            return
        }
        advance(time)
        guard time >= -window, !complete else { return }
        let parity = lane == first ? 0 : 1
        let index = max(0, Int(((time / interval - Double(parity)) / 2).rounded())) * 2 + parity
        let distance = abs(time - Double(index) * interval)
        guard count == 0 || index < count, distance <= window + 1e-9,
            index >= cursor, filled.insert(index).inserted
        else {
            record(nil, lane, time, .extra)
            return
        }
        let rank = limits.firstIndex { distance * 1000 <= $0 + 1e-6 } ?? 3
        record(index, lane, time, Grade.allCases[rank])
    }
}
