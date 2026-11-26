import Foundation

/// Der Rechenkern: alle Salden, Konten und Auswertungen werden hier aus den Einträgen berechnet.
/// Nichts davon wird gespeichert, deshalb stimmt nach jeder Änderung der Einstellungen sofort alles.
public struct Zeitkonto: Sendable {
    public var settings: Settings
    public private(set) var entries: [LocalDate: DayEntry]
    public var today: LocalDate

    public init(settings: Settings, entries: [DayEntry] = [], today: LocalDate) {
        self.settings = settings
        self.today = today
        self.entries = Self.newestPerDay(entries)
    }

    /// Pro Tag bleibt nur der zuletzt geänderte Eintrag übrig.
    public static func newestPerDay(_ list: [DayEntry]) -> [LocalDate: DayEntry] {
        var result: [LocalDate: DayEntry] = [:]
        for entry in list {
            if let existing = result[entry.date], existing.updatedAt >= entry.updatedAt { continue }
            result[entry.date] = entry
        }
        return result
    }

    public mutating func save(_ entry: DayEntry) { entries[entry.date] = entry }
    public mutating func removeEntry(on date: LocalDate) { entries[date] = nil }
    public func entry(on date: LocalDate) -> DayEntry? { entries[date] }
    public var sortedEntries: [DayEntry] { entries.values.sorted { $0.date < $1.date } }

    // MARK: - Soll und Gutschrift

    /// Tagessoll in Minuten; an freien Tagen 0.
    public func target(on date: LocalDate) -> Double {
        settings.workdays.contains(date.weekday) ? settings.dailyTargetMinutes : 0
    }

    /// Gutschrift für einen ganzen Urlaubs-, Krankheits- oder Feiertag.
    public func fullAbsenceCredit(on date: LocalDate) -> Double {
        let t = target(on: date)
        guard t > 0 else { return 0 }
        switch settings.absenceCredit {
        case .dailyTarget: return t
        case .fixed(let minutes): return Double(minutes)
        }
    }

    /// Was ein Eintrag aufs Konto bringt (Ist).
    public func credited(_ entry: DayEntry) -> Double {
        switch entry.kind {
        case .work: return Double(entry.netWorkMinutes + entry.partialMinutes)
        case .vacation, .sick, .holiday: return fullAbsenceCredit(on: entry.date)
        }
    }

    /// Vergangener Arbeitstag ohne Eintrag seit Erfassungsbeginn. Heute zählt erst ab morgen.
    public func isMissing(_ date: LocalDate) -> Bool {
        entries[date] == nil && date < today && date >= settings.trackingStart && target(on: date) > 0
    }

    public func saldo(on date: LocalDate) -> Double {
        if let entry = entries[date] { return credited(entry) - target(on: date) }
        return isMissing(date) ? -target(on: date) : 0
    }

    var firstRelevantDay: LocalDate {
        min(settings.trackingStart, entries.keys.min() ?? settings.trackingStart)
    }

    /// Überstundenkonto am Ende des angegebenen Tages.
    public func balance(through date: LocalDate) -> Double {
        var balance = Double(settings.startBalanceMinutes)
        var day = firstRelevantDay
        while day <= date {
            balance += saldo(on: day)
            day = day.adding(days: 1)
        }
        return balance
    }

    public var currentBalance: Double { balance(through: today) }

    public func balanceHistory(from start: LocalDate, through end: LocalDate) -> [BalancePoint] {
        guard start <= end else { return [] }
        var running = balance(through: start.adding(days: -1))
        return (start...end).map { day in
            running += saldo(on: day)
            return BalancePoint(date: day, minutes: running)
        }
    }

    // MARK: - Vorschläge

    /// Eintrag für einen Tag: der gespeicherte, sonst ein Entwurf mit den Vorgaben.
    public func draft(on date: LocalDate) -> DayEntry {
        if let entry = entries[date] { return entry }
        let t = target(on: date)
        let presence = t > 0 ? roundTo5(t + Double(settings.defaultPauseMinutes)) : 480
        return DayEntry(
            date: date,
            kind: .work,
            startMinutes: settings.defaultStartMinutes,
            presenceMinutes: presence,
            pauseMinutes: settings.defaultPauseMinutes
        )
    }

    /// Schnellwahl „½ Tag“ für eine Teil-Abwesenheit.
    public func halfDayMinutes(on date: LocalDate) -> Int {
        let credit = fullAbsenceCredit(on: date)
        return credit > 0 ? max(15, Int((credit / 2).rounded())) : 240
    }

    /// Schnellwahl „Rest bis Soll“ für eine Teil-Abwesenheit.
    public func restToTargetMinutes(for entry: DayEntry) -> Int {
        max(15, roundTo5(target(on: entry.date) - Double(entry.netWorkMinutes)))
    }

    // MARK: - Woche

    public func daySummary(on date: LocalDate) -> DaySummary {
        let entry = entries[date]
        let t = target(on: date)
        let status: DayStatus
        if entry != nil { status = .recorded }
        else if date > today { status = .future }
        else if isMissing(date) { status = .missing }
        else if t == 0 { status = .free }
        else if date == today { status = .open }
        else { status = .beforeTracking }
        return DaySummary(
            date: date,
            entry: entry,
            target: t,
            credited: entry.map(credited) ?? 0,
            saldo: saldo(on: date),
            status: status
        )
    }

    public func week(containing date: LocalDate) -> WeekSummary {
        let start = date.startOfWeek
        let days = (0..<7).map { daySummary(on: start.adding(days: $0)) }
        return WeekSummary(
            start: start,
            days: days,
            worked: days.reduce(0) { $0 + $1.credited },
            target: days.reduce(0) { $0 + $1.target },
            saldo: days.reduce(0) { $0 + $1.saldo }
        )
    }

    /// Ist und Soll der letzten Wochen; die laufende Woche nur bis heute.
    public func weeklyTotals(count: Int) -> [WeekTotal] {
        let current = today.startOfWeek
        return (0..<count).reversed().map { offset in
            let start = current.adding(days: -7 * offset)
            var worked = 0.0, target = 0.0
            for day in start...start.adding(days: 6) where day <= today {
                target += self.target(on: day)
                if let entry = entries[day] { worked += credited(entry) }
            }
            return WeekTotal(start: start, isoWeek: start.isoWeek.week, worked: worked, target: target)
        }
    }

    // MARK: - Urlaub

    /// Verbrauchte Urlaubstage im Zeitraum. Teil-Urlaub zählt anteilig (Dauer ÷ volle Gutschrift).
    public func vacationDays(from start: LocalDate, through end: LocalDate) -> Double {
        var days = 0.0
        for (date, entry) in entries
        where date >= settings.trackingStart && date >= start && date <= end && target(on: date) > 0 {
            switch entry.kind {
            case .vacation:
                days += 1
            case .work:
                if let partial = entry.partial, partial.kind == .vacation {
                    let credit = fullAbsenceCredit(on: date)
                    if credit > 0 { days += Double(partial.minutes) / credit }
                }
            case .sick, .holiday:
                break
            }
        }
        return round2(days)
    }

    /// Urlaubskonto eines Jahres. Resturlaub wird vollständig ins nächste Jahr übernommen.
    public func vacation(year: Int? = nil) -> VacationSummary {
        let year = year ?? today.year
        let firstYear = settings.trackingStart.year
        let isFirstYear = year <= firstYear
        let carryOver: Double
        if isFirstYear {
            carryOver = settings.vacationStartBalance
        } else {
            let earned = settings.vacationStartBalance + settings.vacationDaysPerYear * Double(year - 1 - firstYear)
            carryOver = earned - vacationDays(from: settings.trackingStart, through: LocalDate(year: year - 1, month: 12, day: 31))
        }
        let entitlement = isFirstYear ? 0 : settings.vacationDaysPerYear
        let jan1 = LocalDate(year: year, month: 1, day: 1)
        let dec31 = LocalDate(year: year, month: 12, day: 31)
        let taken = vacationDays(from: jan1, through: min(today, dec31))
        let planned = vacationDays(from: max(today.adding(days: 1), jan1), through: dec31)
        return VacationSummary(
            year: year,
            isFirstYear: isFirstYear,
            carryOver: round2(carryOver),
            entitlement: entitlement,
            taken: taken,
            planned: planned,
            remaining: round2(carryOver + entitlement - taken - planned)
        )
    }

    // MARK: - Statistik

    public func stats(lastDays count: Int = 30) -> PeriodStats {
        let start = today.adding(days: -(max(1, count) - 1))
        let inRange = entries.values.filter { $0.date >= start && $0.date <= today }
        let work = inRange.filter { $0.kind == .work }
        func average(_ value: (DayEntry) -> Int) -> Double {
            work.isEmpty ? 0 : Double(work.reduce(0) { $0 + value($1) }) / Double(work.count)
        }
        return PeriodStats(
            workDays: work.count,
            averageNetMinutes: average { $0.netWorkMinutes },
            averagePauseMinutes: average { $0.pauseMinutes },
            averageStartMinutes: average { $0.startMinutes },
            averageEndMinutes: average { $0.endMinutes },
            vacationDays: inRange.filter { $0.kind == .vacation }.count,
            sickDays: inRange.filter { $0.kind == .sick }.count,
            holidays: inRange.filter { $0.kind == .holiday }.count,
            missingDays: (start..<today).filter(isMissing).count
        )
    }
}

// MARK: - Ergebnistypen

public struct BalancePoint: Hashable, Sendable, Identifiable {
    public let date: LocalDate
    public let minutes: Double
    public var id: LocalDate { date }
}

public enum DayStatus: Hashable, Sendable {
    /// Eintrag vorhanden (auch für künftige Tage, z. B. geplanter Urlaub).
    case recorded
    /// Arbeitstag ohne Eintrag, zählt als Minus.
    case missing
    /// Heute, noch nichts erfasst.
    case open
    case future
    /// Kein Arbeitstag laut Einstellungen.
    case free
    /// Arbeitstag vor dem Erfassungsbeginn.
    case beforeTracking
}

public struct DaySummary: Hashable, Sendable, Identifiable {
    public let date: LocalDate
    public let entry: DayEntry?
    public let target: Double
    public let credited: Double
    public let saldo: Double
    public let status: DayStatus
    public var id: LocalDate { date }
}

public struct WeekSummary: Hashable, Sendable {
    public let start: LocalDate
    public let days: [DaySummary]
    public let worked: Double
    public let target: Double
    public let saldo: Double
    public var isoWeek: Int { start.isoWeek.week }
}

public struct WeekTotal: Hashable, Sendable, Identifiable {
    public let start: LocalDate
    public let isoWeek: Int
    public let worked: Double
    public let target: Double
    public var id: LocalDate { start }
}

public struct VacationSummary: Hashable, Sendable {
    public let year: Int
    public let isFirstYear: Bool
    /// Im ersten Jahr der Startwert, danach der Übertrag aus dem Vorjahr.
    public let carryOver: Double
    public let entitlement: Double
    public let taken: Double
    public let planned: Double
    public let remaining: Double
    public var available: Double { carryOver + entitlement }
}

public struct PeriodStats: Hashable, Sendable {
    public let workDays: Int
    public let averageNetMinutes: Double
    public let averagePauseMinutes: Double
    public let averageStartMinutes: Double
    public let averageEndMinutes: Double
    public let vacationDays: Int
    public let sickDays: Int
    public let holidays: Int
    public let missingDays: Int
}

// MARK: - Hilfen

func roundTo5(_ minutes: Double) -> Int { Int((minutes / 5).rounded()) * 5 }
func round2(_ value: Double) -> Double { (value * 100).rounded() / 100 }
