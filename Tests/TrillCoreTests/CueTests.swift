import TrillCore
import XCTest

final class CueTests: XCTestCase {
    func testBufferSizeDoesNotChangeTimes() {
        let r = Round(Plan(mode: .fade, bpm: 120, length: 16))
        var track = CueTrack()
        track.seek(r, to: -3)
        let first = track.take(r, before: 0, accented: true, guide: true)
        XCTAssertEqual(first.map(\.time), [-2, -1.5, -1, -0.5])
        XCTAssertEqual(first.first?.kind, .accent)
        let next = (1...100).flatMap {
            track.take(r, before: Double($0) * 0.031, accented: true, guide: true)
        }
        XCTAssertEqual(
            next.filter { $0.kind == .guide }.map(\.time), [0, 0.125, 0.25, 0.375, 1.5, 1.625, 1.75, 1.875])
        XCTAssertEqual(next.filter { $0.kind != .guide }.map(\.time), [0, 1.5])
        track.seek(r, to: 1.61)
        XCTAssertEqual(track.take(r, before: 1.64, accented: true, guide: true).first?.time, 1.625)
    }
    func testFreeHasNoCues() {
        var track = CueTrack()
        XCTAssertTrue(track.take(Round(Plan(mode: .free)), before: 4, accented: true, guide: true).isEmpty)
    }
}
