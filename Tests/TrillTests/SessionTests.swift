import XCTest

@testable import mytrill

#if SWIFT_PACKAGE
    import TrillCore
#endif

final class SessionTests: XCTestCase {
    func testLeavingResultsRetainsLastFrame() {
        let session = Session(preferences: Preferences())
        session.round.hit(session.round.first, at: 0)
        session.finish(early: true)
        let view = Results(s: session, reports: session.reports)
        session.home()
        XCTAssertTrue(session.reports.isEmpty)
        XCTAssertTrue(session.round.events.isEmpty)
        XCTAssertEqual(view.a.hits.count, 1)
    }
    func testRestartAndPause() {
        let session = Session(preferences: Preferences())
        defer { session.shutdown() }
        for _ in 0..<3 {
            session.space()
            XCTAssertEqual(session.screen, .play)
            XCTAssertTrue(session.reports.isEmpty)
            session.pause()
            XCTAssertEqual(session.screen, .paused)
            session.space()
            XCTAssertEqual(session.screen, .play)
            for i in 0..<32 {
                let stamp = session.zero + Double(i) * session.round.interval
                session.strike(i % 2, stamp: stamp)
            }
            session.tick()
            if session.screen == .play { session.finish(early: true) }
            XCTAssertEqual(session.screen, .result)
            XCTAssertEqual(session.reports.last?.score, 100)
        }
        session.home()
        XCTAssertEqual(session.screen, .setup)
    }
    func testSkippedAndIncompleteRounds() {
        let r = Round(Plan(length: 32))
        r.advance(30)
        XCTAssertTrue(r.complete)
        XCTAssertEqual(Report(r).bins[.miss], 32)
        XCTAssertNil(Report(r).actual)
        let free = Round(Plan(mode: .free, length: 3))
        free.hit(1, at: 0)
        free.hit(0, at: 0.1)
        free.hit(1, at: 0.2)
        XCTAssertTrue(free.complete)
        XCTAssertEqual(Report(free).actual ?? 0, 150, accuracy: 0.01)
    }
}
