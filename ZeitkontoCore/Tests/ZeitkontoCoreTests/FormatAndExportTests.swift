import XCTest
@testable import ZeitkontoCore

final class FormatTests: XCTestCase {
    func testDurations() {
        XCTAssertEqual(Format.duration(468), "7:48")
        XCTAssertEqual(Format.duration(0), "0:00")
        XCTAssertEqual(Format.duration(-12), "−0:12")
        XCTAssertEqual(Format.duration(1500), "25:00")
    }

    func testSaldo() {
        XCTAssertEqual(Format.saldo(12), "+0:12")
        XCTAssertEqual(Format.saldo(0), "±0:00")
        XCTAssertEqual(Format.saldo(0.4), "±0:00")
        XCTAssertEqual(Format.saldo(-468), "−7:48")
    }

    func testClock() {
        XCTAssertEqual(Format.clock(480), "08:00")
        XCTAssertEqual(Format.clock(1500), "01:00")
        XCTAssertEqual(Format.clock(-30), "23:30")
    }

    func testDaysAndHours() {
        XCTAssertEqual(Format.days(0.5), "0,5")
        XCTAssertEqual(Format.days(10), "10")
        XCTAssertEqual(Format.days(10.25), "10,25")
        XCTAssertEqual(Format.days(-1.5), "−1,5")
        XCTAssertEqual(Format.hours(2310), "38,5")
        XCTAssertEqual(Format.hours(2340), "39")
    }

    func testDates() {
        XCTAssertEqual(Format.date(d("2026-11-03")), "03.11.2026")
        XCTAssertEqual(Format.shortDate(d("2026-11-03")), "03.11.")
        XCTAssertEqual(Format.dayAndMonth(d("2026-03-05")), "5. März")
    }
}

final class ExportTests: XCTestCase {
    let today = d("2026-11-26") // der 26.11. ist offen und taucht deshalb noch nicht auf

    func makeKonto() -> Zeitkonto {
        Zeitkonto(settings: settings(trackingStart: "2026-11-23"), entries: [
            work("2026-11-23", presence: 510, pause: 30),
            absence(.vacation, "2026-11-24"),
        ], today: today)
    }

    func testBackupRoundTrip() throws {
        let konto = makeKonto()
        let backup = konto.backup(exportedAt: Date(timeIntervalSince1970: 1_795_000_000))
        let decoded = try BackupCodec.decode(BackupCodec.encode(backup))
        XCTAssertEqual(decoded, backup)
        XCTAssertEqual(decoded.entries.map(\.date), [d("2026-11-23"), d("2026-11-24")])
    }

    func testBackupFromNewerAppIsRejected() throws {
        var backup = makeKonto().backup(exportedAt: Date(timeIntervalSince1970: 0))
        backup.formatVersion = 99
        let data = try BackupCodec.encode(backup)
        XCTAssertThrowsError(try BackupCodec.decode(data)) { error in
            XCTAssertEqual(error as? BackupError, .unsupportedVersion(99))
        }
    }

    func testImportKeepsNewerEntries() {
        let konto = makeKonto()
        var backupSettings = konto.settings
        backupSettings.weeklyMinutes = 40 * 60
        let backup = Backup(exportedAt: Date(), settings: backupSettings, entries: [
            work("2026-11-23", presence: 600, pause: 30, updatedAt: Date(timeIntervalSince1970: 1_800_000_000)), // neuer
            work("2026-11-24", presence: 300, pause: 0, updatedAt: Date(timeIntervalSince1970: 1)),              // älter
            work("2026-11-20", presence: 480, pause: 0),                                                        // neu
        ])
        let merged = konto.merged(with: backup)
        XCTAssertEqual(merged.settings.weeklyMinutes, 2400)
        XCTAssertEqual(merged.entry(on: d("2026-11-23"))?.presenceMinutes, 600)
        XCTAssertEqual(merged.entry(on: d("2026-11-24"))?.kind, .vacation)
        XCTAssertNotNil(merged.entry(on: d("2026-11-20")))
    }

    func testCSV() {
        var konto = makeKonto()
        konto.save(work("2026-11-20", presence: 300, pause: 0, partial: PartialAbsence(kind: .sick, minutes: 168)))
        let lines = konto.csv().split(separator: "\n").map(String.init)
        XCTAssertEqual(lines, [
            Zeitkonto.csvHeader,
            "20.11.2026;Fr;Arbeit;08:00;13:00;5:00;0:00;5:00;Krank;2:48;7:48;7:48;±0:00;±0:00",
            "23.11.2026;Mo;Arbeit;08:00;16:30;8:30;0:30;8:00;;;8:00;7:48;+0:12;+0:12",
            "24.11.2026;Di;Urlaub;;;;;;;;8:00;7:48;+0:12;+0:24",
            "25.11.2026;Mi;nicht erfasst;;;;;;;;0:00;7:48;−7:48;−7:24",
        ])
    }
}
