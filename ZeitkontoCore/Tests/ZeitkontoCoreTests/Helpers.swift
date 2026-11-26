import Foundation
@testable import ZeitkontoCore

/// Kurzschreibweise für Testdaten: d("2026-11-26")
func d(_ iso: String) -> LocalDate {
    guard let date = LocalDate(iso: iso) else { fatalError("Ungültiges Testdatum \(iso)") }
    return date
}

func work(_ iso: String, start: Int = 480, presence: Int, pause: Int, partial: PartialAbsence? = nil,
          updatedAt: Date = Date(timeIntervalSince1970: 1_790_000_000)) -> DayEntry {
    DayEntry(date: d(iso), kind: .work, startMinutes: start, presenceMinutes: presence,
             pauseMinutes: pause, partial: partial, updatedAt: updatedAt)
}

func absence(_ kind: DayKind, _ iso: String) -> DayEntry {
    DayEntry(date: d(iso), kind: kind, updatedAt: Date(timeIntervalSince1970: 1_790_000_000))
}

func settings(trackingStart: String = "2026-11-02", startBalance: Int = 0,
              credit: AbsenceCredit = .fixed(minutes: 480),
              vacationPerYear: Double = 30, vacationStart: Double = 30) -> Settings {
    Settings(startBalanceMinutes: startBalance, absenceCredit: credit, trackingStart: d(trackingStart),
             vacationDaysPerYear: vacationPerYear, vacationStartBalance: vacationStart)
}
