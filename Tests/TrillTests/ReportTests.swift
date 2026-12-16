import XCTest

@testable import mytrill

final class ReportTests: XCTestCase {
    func testBurstAggregation() {
        let r = Round(Plan(bpm: 160, length: 5))
        for i in 0..<5 { r.hit(i % 2, at: Double(i) * r.interval) }
        r.advance(1)
        let pool = BurstSummary(
            Array(repeating: Report(r), count: 4), matching: r, goals: Preferences().goals)
        XCTAssertEqual(pool?.passed, true)
        XCTAssertEqual(pool?.bpm ?? 0, 160, accuracy: 0.001)
    }
    func testSteady() {
        let r = Round(Plan())
        for i in 0..<32 { r.hit(i % 2, at: Double(i) * r.interval) }
        let report = Report(r)
        XCTAssertEqual(report.score, 100)
        XCTAssertEqual(report.passed, true)
        XCTAssertEqual(report.actual ?? 0, 160, accuracy: 0.0001)
    }
    func testUneven() {
        let r = Round(Plan(bpm: 150))
        for i in 0..<32 { r.hit(i % 2, at: Double(i) * 0.1 - Double(i % 2) * 0.03) }
        let report = Report(r)
        XCTAssertEqual(report.gaps[0].mean, 70, accuracy: 0.001)
        XCTAssertEqual(report.gaps[1].mean, 130, accuracy: 0.001)
        XCTAssertTrue(report.findings.joined().contains("不均"))
    }
    func testDrift() {
        for sign in [-1.0, 1.0] {
            let r = Round(Plan(mode: .free))
            for i in 0..<32 {
                let x = Double(i)
                r.hit(i % 2, at: x * 0.1 + sign * x * x * 0.00045)
            }
            XCTAssertLessThan((Report(r).drift ?? 0) * sign, -10)
        }
        XCTAssertNil(Report(Round(Plan())).score)
    }
}
