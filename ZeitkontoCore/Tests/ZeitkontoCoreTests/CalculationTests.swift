import XCTest
@testable import ZeitkontoCore

final class CalculationTests: XCTestCase {
    let today = d("2026-11-26") // Donnerstag

    func testDailyTarget() {
        let konto = Zeitkonto(settings: settings(), today: today)
        XCTAssertEqual(konto.target(on: d("2026-11-23")), 468, "39 h ÷ 5 Tage = 7:48 h")
        XCTAssertEqual(konto.target(on: d("2026-11-28")), 0, "Samstag ist frei")

        var fourDays = settings()
        fourDays.weeklyMinutes = 40 * 60
        fourDays.workdays = [.monday, .tuesday, .wednesday, .thursday]
        let k4 = Zeitkonto(settings: fourDays, today: today)
        XCTAssertEqual(k4.target(on: d("2026-11-26")), 600)
        XCTAssertEqual(k4.target(on: d("2026-11-27")), 0)

        var none = settings()
        none.workdays = []
        XCTAssertEqual(Zeitkonto(settings: none, today: today).target(on: d("2026-11-23")), 0)
    }

    func testWorkDaySaldo() {
        let konto = Zeitkonto(settings: settings(), entries: [work("2026-11-23", presence: 510, pause: 30)], today: today)
        let entry = konto.entry(on: d("2026-11-23"))!
        XCTAssertEqual(entry.netWorkMinutes, 480)
        XCTAssertEqual(entry.endMinutes, 990)
        XCTAssertEqual(konto.credited(entry), 480)
        XCTAssertEqual(konto.saldo(on: d("2026-11-23")), 12)
    }

    func testPauseLongerThanPresenceGivesZeroNotNegative() {
        let entry = work("2026-11-23", presence: 20, pause: 30)
        XCTAssertEqual(entry.netWorkMinutes, 0)
    }

    func testAbsenceCredit() {
        let fixed = Zeitkonto(settings: settings(), entries: [absence(.vacation, "2026-11-23")], today: today)
        XCTAssertEqual(fixed.saldo(on: d("2026-11-23")), 12, "8:00 Gutschrift bei 7:48 Soll")

        let asTarget = Zeitkonto(settings: settings(credit: .dailyTarget),
                                 entries: [absence(.sick, "2026-11-23")], today: today)
        XCTAssertEqual(asTarget.credited(asTarget.entry(on: d("2026-11-23"))!), 468)
        XCTAssertEqual(asTarget.saldo(on: d("2026-11-23")), 0)

        let weekend = Zeitkonto(settings: settings(), entries: [absence(.holiday, "2026-11-21")], today: today)
        XCTAssertEqual(weekend.saldo(on: d("2026-11-21")), 0, "Am freien Tag gibt es keine Gutschrift")
    }

    func testPartialAbsence() {
        let entry = work("2026-11-23", presence: 230, pause: 0, partial: PartialAbsence(kind: .vacation, minutes: 240))
        let konto = Zeitkonto(settings: settings(), entries: [entry], today: today)
        XCTAssertEqual(konto.credited(entry), 470)
        XCTAssertEqual(konto.saldo(on: d("2026-11-23")), 2)
    }

    func testPartialIsIgnoredOnFullAbsenceDay() {
        var sick = absence(.sick, "2026-11-23")
        sick.partial = PartialAbsence(kind: .vacation, minutes: 240)
        let konto = Zeitkonto(settings: settings(), entries: [sick], today: today)
        XCTAssertEqual(konto.credited(sick), 480)
        XCTAssertEqual(konto.vacationDays(from: d("2026-01-01"), through: d("2026-12-31")), 0)
    }

    func testMissingDays() {
        let konto = Zeitkonto(settings: settings(), today: today)
        XCTAssertTrue(konto.isMissing(d("2026-11-25")))
        XCTAssertEqual(konto.saldo(on: d("2026-11-25")), -468)
        XCTAssertFalse(konto.isMissing(today), "Heute zählt erst ab morgen")
        XCTAssertEqual(konto.saldo(on: today), 0)
        XCTAssertFalse(konto.isMissing(d("2026-11-22")), "Sonntag")
        XCTAssertFalse(konto.isMissing(d("2026-10-30")), "vor dem Erfassungsbeginn")
        XCTAssertFalse(konto.isMissing(d("2026-11-30")), "Zukunft")
    }

    func testBalance() {
        let entries = [
            work("2026-11-23", presence: 510, pause: 30), // +0:12
            absence(.vacation, "2026-11-24"),             // +0:12
            // 25.11. fehlt                                // −7:48
            // 26.11. ist heute und offen                  //  0
        ]
        let konto = Zeitkonto(settings: settings(trackingStart: "2026-11-23", startBalance: 60), entries: entries, today: today)
        XCTAssertEqual(konto.currentBalance, 60 + 12 + 12 - 468)

        // Ein Eintrag vor dem Erfassungsbeginn zählt trotzdem.
        let withEarlier = Zeitkonto(settings: konto.settings,
                                    entries: entries + [work("2026-11-20", presence: 528, pause: 0)], today: today)
        XCTAssertEqual(withEarlier.currentBalance, 60 + 60 + 12 + 12 - 468)

        // Ein geplanter Urlaub in der Zukunft verändert das heutige Konto nicht.
        let withFuture = Zeitkonto(settings: konto.settings,
                                   entries: entries + [absence(.vacation, "2026-11-30")], today: today)
        XCTAssertEqual(withFuture.currentBalance, konto.currentBalance)
    }

    func testBalanceHistory() {
        let konto = Zeitkonto(
            settings: settings(trackingStart: "2026-11-23", startBalance: 60),
            entries: [work("2026-11-23", presence: 510, pause: 30), absence(.vacation, "2026-11-24")],
            today: today)
        let history = konto.balanceHistory(from: d("2026-11-23"), through: d("2026-11-25"))
        XCTAssertEqual(history.map(\.minutes), [72, 84, -384])
        XCTAssertEqual(history.last?.minutes, konto.balance(through: d("2026-11-25")))
        XCTAssertTrue(konto.balanceHistory(from: d("2026-11-25"), through: d("2026-11-23")).isEmpty)
    }

    func testDraftUsesDefaults() {
        let konto = Zeitkonto(settings: settings(), entries: [absence(.sick, "2026-11-24")], today: today)
        let draft = konto.draft(on: today)
        XCTAssertEqual(draft.kind, .work)
        XCTAssertEqual(draft.startMinutes, 480)
        XCTAssertEqual(draft.pauseMinutes, 30)
        XCTAssertEqual(draft.presenceMinutes, 500, "7:48 + 0:30 = 8:18, gerundet auf 5 Minuten")
        XCTAssertEqual(konto.draft(on: d("2026-11-24")).kind, .sick, "Gespeicherter Eintrag hat Vorrang")
        XCTAssertEqual(konto.draft(on: d("2026-11-28")).presenceMinutes, 480, "Am freien Tag 8 h als Vorschlag")
    }

    func testQuickPicksForPartialAbsence() {
        let fixed = Zeitkonto(settings: settings(), today: today)
        XCTAssertEqual(fixed.halfDayMinutes(on: d("2026-11-23")), 240)
        let target = Zeitkonto(settings: settings(credit: .dailyTarget), today: today)
        XCTAssertEqual(target.halfDayMinutes(on: d("2026-11-23")), 234)
        XCTAssertEqual(fixed.restToTargetMinutes(for: work("2026-11-23", presence: 300, pause: 0)), 170,
                       "7:48 − 5:00 = 2:48, gerundet auf 2:50")
        XCTAssertEqual(fixed.restToTargetMinutes(for: work("2026-11-23", presence: 600, pause: 0)), 15,
                       "Mindestens 15 Minuten")
    }

    func testNewestEntryPerDayWins() {
        let older = work("2026-11-23", presence: 400, pause: 0, updatedAt: Date(timeIntervalSince1970: 1000))
        let newer = work("2026-11-23", presence: 500, pause: 0, updatedAt: Date(timeIntervalSince1970: 2000))
        XCTAssertEqual(Zeitkonto(settings: settings(), entries: [older, newer], today: today)
            .entry(on: d("2026-11-23"))?.presenceMinutes, 500)
        XCTAssertEqual(Zeitkonto(settings: settings(), entries: [newer, older], today: today)
            .entry(on: d("2026-11-23"))?.presenceMinutes, 500)
    }

    func testSyncMergeSplitsDuplicates() {
        struct Record: Equatable { let day: String; let stamp: Double }
        let records = [
            Record(day: "2026-11-23", stamp: 1),
            Record(day: "2026-11-24", stamp: 5),
            Record(day: "2026-11-23", stamp: 3),
            Record(day: "2026-11-23", stamp: 2),
        ]
        let result = SyncMerge.resolve(records, day: { d($0.day) },
                                       updatedAt: { Date(timeIntervalSince1970: $0.stamp) })
        XCTAssertEqual(result.keep, [records[1], records[2]])
        XCTAssertEqual(result.remove, [records[0], records[3]])
    }

    func testLegalHints() {
        XCTAssertNil(WorkingTimeAct.hint(netMinutes: 360, pauseMinutes: 0), "Genau 6 h brauchen keine Pause")
        XCTAssertEqual(WorkingTimeAct.hint(netMinutes: 365, pauseMinutes: 0), .pauseTooShort(requiredMinutes: 30))
        XCTAssertNil(WorkingTimeAct.hint(netMinutes: 540, pauseMinutes: 30), "Genau 9 h mit 30 min sind erlaubt")
        XCTAssertEqual(WorkingTimeAct.hint(netMinutes: 545, pauseMinutes: 30), .pauseTooShort(requiredMinutes: 45))
        XCTAssertNil(WorkingTimeAct.hint(netMinutes: 545, pauseMinutes: 45))
        XCTAssertNil(WorkingTimeAct.hint(netMinutes: 600, pauseMinutes: 45))
        XCTAssertEqual(WorkingTimeAct.hint(netMinutes: 601, pauseMinutes: 60), .over10Hours)
        XCTAssertEqual(LegalHint.pauseTooShort(requiredMinutes: 45).message,
                       "Ab 9 h Arbeitszeit sind 45 min Pause vorgeschrieben.")
    }
}
