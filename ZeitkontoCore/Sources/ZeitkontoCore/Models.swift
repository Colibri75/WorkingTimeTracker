import Foundation

/// Was an einem Tag war.
public enum DayKind: String, Codable, CaseIterable, Sendable {
    case work, vacation, sick, holiday

    public var name: String {
        switch self {
        case .work: return "Arbeit"
        case .vacation: return "Urlaub"
        case .sick: return "Krank"
        case .holiday: return "Feiertag"
        }
    }

    public var dayName: String {
        switch self {
        case .work: return "Arbeitstag"
        case .vacation: return "Urlaubstag"
        case .sick: return "Krankheitstag"
        case .holiday: return "Feiertag"
        }
    }

    /// Gründe, nicht (oder nur teilweise) gearbeitet zu haben.
    public static let absences: [DayKind] = [.vacation, .sick, .holiday]
}

/// Ein Teil eines Arbeitstags, an dem man abwesend war (z. B. ein halber Urlaubstag).
public struct PartialAbsence: Codable, Hashable, Sendable {
    public var kind: DayKind
    public var minutes: Int

    public init(kind: DayKind, minutes: Int) {
        self.kind = kind
        self.minutes = minutes
    }
}

/// Ein erfasster Tag.
public struct DayEntry: Codable, Hashable, Sendable, Identifiable {
    public var date: LocalDate
    public var kind: DayKind
    /// Gekommen, in Minuten seit Mitternacht.
    public var startMinutes: Int
    /// Regler 1: Anwesenheit inklusive Pause.
    public var presenceMinutes: Int
    /// Regler 2: Pause, die abgezogen wird.
    public var pauseMinutes: Int
    /// Nur bei `.work` wirksam.
    public var partial: PartialAbsence?
    /// Entscheidet, welcher Eintrag gewinnt, wenn ein Tag doppelt existiert (z. B. nach iCloud-Sync).
    public var updatedAt: Date

    public var id: LocalDate { date }

    public init(
        date: LocalDate,
        kind: DayKind = .work,
        startMinutes: Int = 480,
        presenceMinutes: Int = 0,
        pauseMinutes: Int = 0,
        partial: PartialAbsence? = nil,
        updatedAt: Date = Date()
    ) {
        self.date = date
        self.kind = kind
        self.startMinutes = startMinutes
        self.presenceMinutes = presenceMinutes
        self.pauseMinutes = pauseMinutes
        self.partial = partial
        self.updatedAt = updatedAt
    }

    /// Anwesenheit minus Pause; an Abwesenheitstagen 0.
    public var netWorkMinutes: Int { kind == .work ? max(0, presenceMinutes - pauseMinutes) : 0 }

    /// Gehen, in Minuten seit Mitternacht (kann über 24 h hinausgehen).
    public var endMinutes: Int { startMinutes + presenceMinutes }

    /// Dauer der Teil-Abwesenheit, nur an Arbeitstagen.
    public var partialMinutes: Int { kind == .work ? (partial?.minutes ?? 0) : 0 }
}

/// Wie viel ein Urlaubs-, Krankheits- oder Feiertag gutgeschrieben bekommt.
public enum AbsenceCredit: Codable, Hashable, Sendable {
    case dailyTarget
    case fixed(minutes: Int)
}

/// Alle Einstellungen der App.
public struct Settings: Codable, Hashable, Sendable {
    public var weeklyMinutes: Int
    public var workdays: Set<Weekday>
    public var defaultStartMinutes: Int
    public var defaultPauseMinutes: Int
    /// Überstunden, die es vor dem ersten Eintrag schon gab.
    public var startBalanceMinutes: Int
    public var absenceCredit: AbsenceCredit
    /// Ab diesem Tag zählen Arbeitstage ohne Eintrag als Minusstunden.
    public var trackingStart: LocalDate
    public var vacationDaysPerYear: Double
    /// Resturlaub am `trackingStart`.
    public var vacationStartBalance: Double

    public init(
        weeklyMinutes: Int = 39 * 60,
        workdays: Set<Weekday> = Weekday.workweek,
        defaultStartMinutes: Int = 8 * 60,
        defaultPauseMinutes: Int = 30,
        startBalanceMinutes: Int = 0,
        absenceCredit: AbsenceCredit = .fixed(minutes: 8 * 60),
        trackingStart: LocalDate,
        vacationDaysPerYear: Double = 30,
        vacationStartBalance: Double = 30
    ) {
        self.weeklyMinutes = weeklyMinutes
        self.workdays = workdays
        self.defaultStartMinutes = defaultStartMinutes
        self.defaultPauseMinutes = defaultPauseMinutes
        self.startBalanceMinutes = startBalanceMinutes
        self.absenceCredit = absenceCredit
        self.trackingStart = trackingStart
        self.vacationDaysPerYear = vacationDaysPerYear
        self.vacationStartBalance = vacationStartBalance
    }

    /// Wochenstunden geteilt durch die Zahl der Arbeitstage.
    public var dailyTargetMinutes: Double {
        workdays.isEmpty ? 0 : Double(weeklyMinutes) / Double(workdays.count)
    }
}
