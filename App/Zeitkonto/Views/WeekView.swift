import SwiftUI
import ZeitkontoCore

struct WeekView: View {
    let konto: Zeitkonto
    let openDay: (LocalDate) -> Void

    @State private var offset = 0

    var body: some View {
        let week = konto.week(containing: konto.today.adding(days: offset * 7))
        NavigationStack {
            List {
                Section {
                    summary(week)
                } header: {
                    Text("KW \(week.isoWeek) · \(Format.shortDate(week.start)) – \(Format.shortDate(week.start.adding(days: 6)))")
                }
                Section {
                    ForEach(week.days) { day in
                        Button { openDay(day.date) } label: {
                            DayRow(day: day, isFuture: day.date > konto.today)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Öffnet den Tag zum Bearbeiten")
                    }
                }
            }
            .navigationTitle(title(for: week))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { offset -= 1 } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Vorherige Woche")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { offset += 1 } label: { Image(systemName: "chevron.right") }
                        .accessibilityLabel("Nächste Woche")
                }
            }
        }
    }

    private func title(for week: WeekSummary) -> String {
        switch offset {
        case 0: return "Diese Woche"
        case -1: return "Letzte Woche"
        case 1: return "Nächste Woche"
        default: return "KW \(week.isoWeek)"
        }
    }

    private func summary(_ week: WeekSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gearbeitet").font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Format.duration(week.worked))
                            .font(.system(size: 34, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("von \(Format.duration(week.target)) h").foregroundStyle(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Saldo").font(.caption).foregroundStyle(.secondary)
                    SaldoPill(minutes: week.saldo)
                }
            }
            ProgressView(value: week.target > 0 ? min(week.worked / week.target, 1) : 0)
        }
        .padding(.vertical, 4)
    }
}

struct DayRow: View {
    let day: DaySummary
    let isFuture: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(day.date.weekday.shortName).font(.headline)
                Text(Format.shortDate(day.date)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            .frame(width: 44, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(mainText)
                    .monospacedDigit()
                    .foregroundStyle(day.status == .recorded ? .primary : .secondary)
                if let subText {
                    Text(subText).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if day.status == .recorded {
                Text(Format.duration(day.credited)).fontWeight(.semibold).monospacedDigit()
                SaldoPill(minutes: day.saldo)
            } else if day.status == .missing {
                SaldoPill(minutes: day.saldo)
            }
        }
        .contentShape(Rectangle())
    }

    private var mainText: String {
        switch day.status {
        case .recorded:
            guard let entry = day.entry else { return "" }
            if entry.kind == .work {
                return "\(Format.clock(entry.startMinutes)) – \(Format.clock(entry.endMinutes))"
            }
            return entry.kind.name
        case .missing: return "nicht erfasst"
        case .open: return "noch offen"
        case .future: return "–"
        case .free: return "frei"
        case .beforeTracking: return "vor Erfassungsbeginn"
        }
    }

    private var subText: String? {
        switch day.status {
        case .recorded:
            guard let entry = day.entry else { return nil }
            if entry.kind == .work {
                var text = "Pause \(entry.pauseMinutes) min"
                if let partial = entry.partial {
                    text += " · +\(Format.duration(Double(partial.minutes))) \(partial.kind.name)"
                }
                return text
            }
            return isFuture && entry.kind == .vacation ? "geplant" : "Gutschrift"
        case .missing: return "zählt als Minus"
        default: return nil
        }
    }
}
