#if SWIFT_PACKAGE
    import TrillCore
#endif
extension Mode {
    var symbol: String {
        switch self {
        case .fixed: "metronome"
        case .bursts: "repeat"
        case .long: "infinity"
        case .stairs: "chart.bar.fill"
        case .free: "speedometer"
        case .fade: "eye.slash"
        case .endurance: "bolt.fill"
        }
    }
}
