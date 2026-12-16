import XCTest

@testable import mytrill

final class SessionTests: XCTestCase {
    func testLeavingResultsRetainsLastFrame() {
        let session = Session()
        session.round.hit(session.round.first, at: 0)
        session.finish(early: true)
        let view = Results(s: session, reports: session.reports)
        session.home()
        XCTAssertTrue(session.reports.isEmpty)
        XCTAssertTrue(session.round.events.isEmpty)
        XCTAssertEqual(view.a.hits.count, 1)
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
