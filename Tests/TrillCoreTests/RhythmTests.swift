import XCTest

@testable import TrillCore

final class RhythmTests: XCTestCase {
    func testRecover() {
        let r = Round(Plan(bpm: 150, length: 5))
        r.hit(0, at: 0)
        r.hit(0, at: 0.02)
        r.hit(0, at: 0.2)
        r.hit(1, at: 0.33)
        r.hit(0, at: 0.4)
        r.advance(1)
        XCTAssertEqual(r.events.map(\.grade), [.critical, .extra, .miss, .critical, .perfect, .critical])
        XCTAssertEqual(r.best, 3)
        XCTAssertTrue(r.complete)
    }
    func testFast() {
        let r = Round(Plan(bpm: 300, division: 32, length: 128, start: 1))
        for i in 0..<128 { r.hit((i + 1) % 2, at: Double(i) * 0.025 - 0.01) }
        r.advance(4)
        XCTAssertEqual(r.best, 128)
        XCTAssertEqual(r.events.count, 128)
    }
    func testModes() {
        var p = Plan()
        p.preset(.endurance)
        XCTAssertEqual((0..<6).map(p.count), [8, 8, 12, 12, 16, 16])
        p.preset(.stairs)
        p.step = -5
        XCTAssertEqual(p.speed(2), 150)
        p.preset(.fade)
        XCTAssertTrue(p.suppressed(16, audio: true))
        XCTAssertFalse(p.suppressed(16, audio: false))
        XCTAssertTrue(p.suppressed(32, audio: false))
        XCTAssertFalse(p.suppressed(48, audio: true))
    }
}
