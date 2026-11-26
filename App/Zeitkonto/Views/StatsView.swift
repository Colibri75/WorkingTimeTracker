import SwiftUI
import Charts
import ZeitkontoCore

struct StatsView: View {
    let konto: Zeitkonto

    var body: some View {
        let balance = konto.currentBalance
        let vacation = konto.vacation()
        let stats = konto.stats(lastDays: 30)
        let weeks = konto.weeklyTotals(count: 6)
        let history = konto.balanceHistory(from: konto.today.adding(days: -41), through: konto.today)

        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    balanceCard(balance)
                    vacationCard(vacation)
                    Text("Letzte 30 Tage, Durchschnitt")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                    averages(stats)
                    weeksChart(weeks)
                    historyChart(history)
                    counts(stats)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Statistik")
        }
    }

    private func balanceCard(_ balance: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Überstundenkonto").font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Format.saldo(balance))
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(balance.saldoColor)
                Text("h").foregroundStyle(.secondary)
            }
            Text("inklusive Startwert \(Format.saldo(Double(konto.settings.startBalanceMinutes))) h")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .card()
    }

    private func vacationCard(_ v: VacationSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Resturlaub \(v.year)").font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Format.days(v.remaining))
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(v.remaining < 0 ? Color.red : Color.primary)
                Text("von \(Format.days(v.available)) Tagen").foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                let total = max(v.available, 0.0001)
                HStack(spacing: 0) {
                    Rectangle().fill(Color.accentColor)
                        .frame(width: geo.size.width * min(1, max(0, v.taken / total)))
                    Rectangle().fill(Color.accentColor.opacity(0.4))
                        .frame(width: geo.size.width * min(1, max(0, v.planned / total)))
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 8)
            .background(Color(.systemGray5))
            .clipShape(Capsule())
            HStack(spacing: 14) {
                Text("Genommen \(Format.days(v.taken))")
                Text("Geplant \(Format.days(v.planned))")
                Text("Übrig \(Format.days(v.remaining))")
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(v.isFirstYear
                 ? "Startwert \(Format.days(v.carryOver)) Tage"
                 : "Übertrag aus \(v.year - 1): \(Format.days(v.carryOver)) Tage + Anspruch \(v.year): \(Format.days(v.entitlement)) Tage")
                .font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    private func averages(_ stats: PeriodStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            kpi("Arbeitszeit / Tag", Format.duration(stats.averageNetMinutes) + " h")
            kpi("Pause", "\(Int(stats.averagePauseMinutes.rounded())) min")
            kpi("Gekommen", stats.workDays > 0 ? Format.clock(stats.averageStartMinutes) : "–")
            kpi("Gegangen", stats.workDays > 0 ? Format.clock(stats.averageEndMinutes) : "–")
        }
    }

    private func kpi(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
        }
        .card()
    }

    private func weekLabel(_ week: WeekTotal) -> String {
        week.start == konto.today.startOfWeek ? "diese" : "KW \(week.isoWeek)"
    }

    private func weeksChart(_ weeks: [WeekTotal]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Wochenstunden").font(.headline)
            Text("Gearbeitet gegen Soll, letzte 6 Wochen").font(.footnote).foregroundStyle(.secondary)
            Chart {
                ForEach(weeks) { week in
                    BarMark(
                        x: .value("Woche", weekLabel(week)),
                        y: .value("Stunden", week.worked / 60)
                    )
                    .foregroundStyle(week.start == konto.today.startOfWeek
                                     ? Color.accentColor.opacity(0.5) : Color.accentColor)
                    .cornerRadius(4)
                    if week.target > 0 {
                        RectangleMark(
                            x: .value("Woche", weekLabel(week)),
                            y: .value("Soll", week.target / 60),
                            width: .ratio(0.8),
                            height: .fixed(2)
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 180)
            .padding(.top, 6)
        }
        .card()
    }

    private func historyChart(_ history: [BalancePoint]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Verlauf Überstundenkonto").font(.headline)
            Text("Kontostand am Ende jedes Tages").font(.footnote).foregroundStyle(.secondary)
            Chart {
                ForEach(history) { point in
                    AreaMark(
                        x: .value("Tag", point.date.date()),
                        y: .value("Stunden", point.minutes / 60)
                    )
                    .foregroundStyle(Color.accentColor.opacity(0.15))
                    LineMark(
                        x: .value("Tag", point.date.date()),
                        y: .value("Stunden", point.minutes / 60)
                    )
                    .foregroundStyle(Color.accentColor)
                }
                RuleMark(y: .value("Null", 0))
                    .foregroundStyle(Color.secondary)
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let hours = value.as(Double.self) {
                            Text("\(hours > 0 ? "+" : "")\(Int(hours)) h")
                        }
                    }
                }
            }
            .frame(height: 160)
            .padding(.top, 6)
        }
        .card()
    }

    private func counts(_ stats: PeriodStats) -> some View {
        HStack {
            count("Arbeitstage", stats.workDays)
            count("Urlaub", stats.vacationDays)
            count("Krank", stats.sickDays)
            count("Nicht erfasst", stats.missingDays, highlight: stats.missingDays > 0)
        }
        .card()
    }

    private func count(_ title: String, _ value: Int, highlight: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title2.weight(.semibold)).foregroundStyle(highlight ? Color.red : Color.primary)
            Text(title).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}
