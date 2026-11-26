import XCTest
@testable import ZeitkontoCore

final class LocalDateTests: XCTestCase {
    func testParsingAndFormatting() {
        XCTAssertEqual(LocalDate(iso: "2026-11-26")?.iso, "2026-11-26")
        XCTAssertEqual(LocalDate(iso: "2028-02-29")?.iso, "2028-02-29")
        XCTAssertNil(LocalDate(iso: "2027-02-29"), "2027 ist kein Schaltjahr")
        XCTAssertNil(LocalDate(iso: "2026-13-01"))
        XCTAssertNil(LocalDate(iso: "2026-04-31"))
        XCTAssertNil(LocalDate(iso: "Montag"))
    }

    func testDayNumberRoundTrip() {
        XCTAssertEqual(LocalDate(year: 1970, month: 1, day: 1).dayNumber, 0)
        for number in stride(from: -800_000, through: 800_000, by: 997) {
            let date = LocalDate(dayNumber: number)
            XCTAssertEqual(LocalDate(year: date.year, month: date.month, day: date.day).dayNumber, number)
        }
    }

    func testAddingAcrossBoundaries() {
        XCTAssertEqual(d("2028-02-28").adding(days: 1), d("2028-02-29"))
        XCTAssertEqual(d("2027-02-28").adding(days: 1), d("2027-03-01"))
        XCTAssertEqual(d("2026-12-31").adding(days: 1), d("2027-01-01"))
        XCTAssertEqual(d("2026-03-01").adding(days: -1), d("2026-02-28"))
    }

    func testWeekday() {
        XCTAssertEqual(d("2026-11-26").weekday, .thursday)
        XCTAssertEqual(d("2026-11-29").weekday, .sunday)
        XCTAssertEqual(d("2026-11-23").weekday, .monday)
        XCTAssertEqual(d("2000-01-01").weekday, .saturday)
        XCTAssertEqual(d("1969-12-31").weekday, .wednesday)
    }

    func testIsoWeek() {
        XCTAssertEqual(d("2026-11-26").isoWeek.week, 48)
        // 2026 hat 53 Wochen, der 1. Januar 2027 gehört noch dazu.
        XCTAssertEqual(d("2027-01-01").isoWeek.year, 2026)
        XCTAssertEqual(d("2027-01-01").isoWeek.week, 53)
        XCTAssertEqual(d("2027-01-04").isoWeek.week, 1)
        // Der 30.12.2024 liegt schon in KW 1 von 2025.
        XCTAssertEqual(d("2024-12-30").isoWeek.year, 2025)
        XCTAssertEqual(d("2024-12-30").isoWeek.week, 1)
    }

    func testStartOfWeekAndRanges() {
        XCTAssertEqual(d("2026-11-26").startOfWeek, d("2026-11-23"))
        XCTAssertEqual(d("2026-11-23").startOfWeek, d("2026-11-23"))
        XCTAssertEqual(d("2026-11-29").startOfWeek, d("2026-11-23"))
        XCTAssertEqual(Array(d("2026-11-23")...d("2026-11-29")).count, 7)
        XCTAssertEqual(Array(d("2026-11-23")..<d("2026-11-23")).count, 0)
    }

    func testCodableAsIsoString() throws {
        let data = try JSONEncoder().encode([d("2026-11-26")])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "[\"2026-11-26\"]")
        XCTAssertEqual(try JSONDecoder().decode([LocalDate].self, from: data), [d("2026-11-26")])
        XCTAssertThrowsError(try JSONDecoder().decode([LocalDate].self, from: Data("[\"26.11.2026\"]".utf8)))
    }

    func testConversionFromDateUsesCalendarTimeZone() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        // 26.11.2026 23:30 UTC ist in Berlin schon der 27.11.
        let instant = Date(timeIntervalSince1970: 1_795_735_800)
        XCTAssertEqual(LocalDate(instant, calendar: berlin), d("2026-11-27"))
        XCTAssertEqual(LocalDate(d("2026-11-27").date(calendar: berlin), calendar: berlin), d("2026-11-27"))
    }
}
