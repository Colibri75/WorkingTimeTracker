import XCTest
@testable import ZeitkontoCore

final class WeekAndStatsTests: XCTestCase {
    let today = d("2026-11-26") // Donnerstag, KW 48

    func makeKonto() -> Zeitkonto {
        Zeitkonto(settings: settings(), entries: [
            work("2026-11-23", presence: 510, pause: 30),
            absence(.sick, "2026-11-24"),
            absence(.vacation, "2026-11-27"), // geplant
        ], today: today)
    }

    func testWeekSummary() {
        let week = makeKonto().week(containing: today)
        XCTAssertEqual(week.start, d("2026-11-23"))
        XCTAssertEqual(week.isoWeek, 48)
        XCTAssertEqual(week.days.map(\.status),
                       [.recorded, .recorded, .missing, .open, .recorded, .future, .future])
        XCTAssertEqual(week.worked, 480 + 480 + 480)
        XCTAssertEqual(week.target, 468 * 5)
        XCTAssertEqual(week.saldo, 12 + 12 - 468 + 0 + 12)
    }

    func testDayStatusFreeAndBeforeTracking() {
        let konto = makeKonto()
        XCTAssertEqual(konto.daySummary(on: d("2026-11-22")).status, .free)
        XCTAssertEqual(konto.daySummary(on: d("2026-10-30")).status, .beforeTracking)
    }

    func testWeeklyTotals() {
        let totals = makeKonto().weeklyTotals(count: 2)
        XCTAssertEqual(totals.map(\.isoWeek), [47, 48])
        XCTAssertEqual(totals[0].target, 468 * 5)
        XCTAssertEqual(totals[0].worked, 0)
        XCTAssertEqual(totals[1].target, 468 * 4, "Laufende Woche nur bis heute")
        XCTAssertEqual(totals[1].worked, 960, "Geplanter Urlaub am Freitag zählt noch nicht")
    }

    func testStats() {
        let konto = Zeitkonto(settings: settings(), entries: [
            work("2026-11-23", start: 480, presence: 510, pause: 30),
            work("2026-11-24", start: 450, presence: 540, pause: 60),
            absence(.vacation, "2026-11-25"),
        ], today: today)
        let stats = konto.stats(lastDays: 30)
        XCTAssertEqual(stats.workDays, 2)
        XCTAssertEqual(stats.averageNetMinutes, 480)
        XCTAssertEqual(stats.averagePauseMinutes, 45)
        XCTAssertEqual(stats.averageStartMinutes, 465)
        XCTAssertEqual(stats.averageEndMinutes, 990)
        XCTAssertEqual(stats.vacationDays, 1)
        // Arbeitstage 2.–25.11. = 18, davon 3 erfasst.
        XCTAssertEqual(stats.missingDays, 15)
    }

    func testStatsWithoutEntries() {
        let stats = Zeitkonto(settings: settings(trackingStart: "2026-11-26"), today: today).stats()
        XCTAssertEqual(stats.workDays, 0)
        XCTAssertEqual(stats.averageNetMinutes, 0)
        XCTAssertEqual(stats.missingDays, 0)
    }
}
