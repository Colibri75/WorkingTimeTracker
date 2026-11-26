import XCTest
@testable import ZeitkontoCore

final class VacationTests: XCTestCase {
    /// Erfassung seit 1.10.2026 mit 14 Tagen Resturlaub, 30 Tage pro Jahr.
    func entries2026() -> [DayEntry] {
        [
            absence(.vacation, "2026-11-02"),
            absence(.vacation, "2026-11-03"),
            work("2026-11-04", presence: 230, pause: 0, partial: PartialAbsence(kind: .vacation, minutes: 240)), // 0,5
            absence(.sick, "2026-11-05"),                                                                        // kein Urlaub
            work("2026-11-06", presence: 360, pause: 0, partial: PartialAbsence(kind: .vacation, minutes: 120)), // 0,25
            absence(.vacation, "2026-11-07"),                                                                    // Samstag, zählt nicht
            work("2026-11-09", presence: 300, pause: 0, partial: PartialAbsence(kind: .sick, minutes: 180)),     // kein Urlaub
            absence(.vacation, "2026-12-21"),                                                                    // geplant
        ]
    }

    func konto(today: String, extra: [DayEntry] = [], credit: AbsenceCredit = .fixed(minutes: 480)) -> Zeitkonto {
        Zeitkonto(settings: settings(trackingStart: "2026-10-01", credit: credit, vacationPerYear: 30, vacationStart: 14),
                  entries: entries2026() + extra, today: d(today))
    }

    func testFirstYear() {
        let v = konto(today: "2026-11-26").vacation()
        XCTAssertEqual(v.year, 2026)
        XCTAssertTrue(v.isFirstYear)
        XCTAssertEqual(v.carryOver, 14)
        XCTAssertEqual(v.entitlement, 0)
        XCTAssertEqual(v.taken, 2.75)
        XCTAssertEqual(v.planned, 1)
        XCTAssertEqual(v.remaining, 10.25)
    }

    func testRemainingVacationCarriesIntoNextYear() {
        let v = konto(today: "2027-01-15", extra: [
            absence(.vacation, "2027-01-04"),
            absence(.vacation, "2027-02-01"),
        ]).vacation()
        XCTAssertFalse(v.isFirstYear)
        XCTAssertEqual(v.carryOver, 10.25, "14 − 3,75 aus 2026")
        XCTAssertEqual(v.entitlement, 30)
        XCTAssertEqual(v.available, 40.25)
        XCTAssertEqual(v.taken, 1)
        XCTAssertEqual(v.planned, 1)
        XCTAssertEqual(v.remaining, 38.25)
    }

    func testCarryOverAcrossTwoYears() {
        let v = konto(today: "2028-03-01", extra: [
            absence(.vacation, "2027-01-04"),
            absence(.vacation, "2027-02-01"),
        ]).vacation()
        XCTAssertEqual(v.carryOver, 38.25, "14 + 30 − 3,75 − 2")
        XCTAssertEqual(v.remaining, 68.25)
    }

    func testPastYearCanBeQueried() {
        let v = konto(today: "2027-01-15").vacation(year: 2026)
        XCTAssertEqual(v.taken, 3.75, "Aus Sicht von 2027 ist auch der Dezember-Urlaub genommen")
        XCTAssertEqual(v.planned, 0)
        XCTAssertEqual(v.remaining, 10.25)
    }

    func testPartialVacationWithDailyTargetCredit() {
        let k = Zeitkonto(settings: settings(credit: .dailyTarget), entries: [
            work("2026-11-23", presence: 234, pause: 0, partial: PartialAbsence(kind: .vacation, minutes: 234)),
        ], today: d("2026-11-26"))
        XCTAssertEqual(k.vacationDays(from: d("2026-01-01"), through: d("2026-12-31")), 0.5)
    }

    func testVacationBeforeTrackingStartIsIgnored() {
        let k = Zeitkonto(settings: settings(trackingStart: "2026-11-02"), entries: [
            absence(.vacation, "2026-10-30"),
        ], today: d("2026-11-26"))
        XCTAssertEqual(k.vacation().taken, 0)
    }
}
