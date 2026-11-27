import SwiftUI
import SwiftData
import ZeitkontoCore

struct TodayView: View {
    let konto: Zeitkonto
    @Binding var date: LocalDate

    @Environment(\.modelContext) private var context
    @State private var draft = DayEntry(date: .today())
    @State private var partialExpanded = false

    private var isRecorded: Bool { konto.entry(on: date) != nil }
    private var target: Double { konto.target(on: date) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                Picker("Gearbeitet?", selection: workedBinding) {
                    Text("Gearbeitet").tag(true)
                    Text("Nicht gearbeitet").tag(false)
                }
                .pickerStyle(.segmented)

                if draft.kind == .work {
                    workSection
                } else {
                    absenceSection
                }
                totals
                recordBar
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGroupedBackground))
        .onAppear(perform: load)
        .onChange(of: date) { load() }
    }

    // MARK: - Kopf

    private var header: some View {
        HStack {
            roundButton("chevron.left", label: "Vorheriger Tag") { date = date.adding(days: -1) }
            Spacer()
            VStack(spacing: 2) {
                Text((date == konto.today ? "Heute · " : "") + date.weekday.name)
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Text(Format.dayAndMonth(date))
                    .font(.title.bold())
            }
            .onTapGesture { date = konto.today }
            .accessibilityHint("Doppeltippen springt zu heute")
            Spacer()
            roundButton("chevron.right", label: "Nächster Tag") { date = date.adding(days: 1) }
        }
    }

    private func roundButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 40, height: 40)
                .background(Color(.secondarySystemGroupedBackground), in: Circle())
        }
        .accessibilityLabel(label)
    }

    // MARK: - Gearbeitet

    private var workSection: some View {
        VStack(spacing: 12) {
            DayDial(
                workMinutes: Double(draft.netWorkMinutes),
                partialMinutes: Double(draft.partialMinutes),
                pauseMinutes: Double(draft.pauseMinutes),
                targetMinutes: target,
                label: draft.partial.map { "Arbeit + \($0.kind.name)" } ?? "Netto-Arbeitszeit",
                value: Format.duration(konto.credited(draft)),
                caption: target > 0 ? "Soll \(Format.duration(target)) h" : "kein Soll heute"
            )

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Gekommen").font(.caption).foregroundStyle(.secondary)
                    DatePicker("Gekommen", selection: startBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                Spacer()
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Gehen").font(.caption).foregroundStyle(.secondary)
                    Text(Format.clock(draft.endMinutes) + (draft.endMinutes >= 1440 ? " +1" : ""))
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                }
            }
            .card()

            SliderCard(
                title: "Arbeitszeit (anwesend)",
                valueText: Format.duration(Double(draft.presenceMinutes)) + " h",
                tint: .accentColor,
                value: $draft.presenceMinutes,
                range: 0...840,
                scaleLabels: ["0", "2", "4", "6", "8", "10", "12", "14 h"],
                onCommit: persist
            )
            SliderCard(
                title: "Pause abziehen",
                valueText: "\(draft.pauseMinutes) min",
                tint: .orange,
                value: $draft.pauseMinutes,
                range: 0...180,
                scaleLabels: ["0", "30", "60", "90", "120", "150", "180 min"],
                onCommit: persist
            )

            PartialAbsenceCard(
                partial: $draft.partial,
                expanded: $partialExpanded,
                halfDayMinutes: konto.halfDayMinutes(on: date),
                restToTargetMinutes: konto.restToTargetMinutes(for: draft),
                info: partialInfo,
                onChange: persist
            )

            if let hint = WorkingTimeAct.hint(netMinutes: draft.netWorkMinutes, pauseMinutes: draft.pauseMinutes) {
                Label {
                    Text(hint.title).bold() + Text(" " + hint.message)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.footnote)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((hint == .over10Hours ? Color.red : Color.orange).opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private var partialInfo: String {
        guard let partial = draft.partial else { return "" }
        guard partial.kind == .vacation else { return "verbraucht keinen Urlaub" }
        let credit = konto.fullAbsenceCredit(on: date)
        let days = credit > 0 ? Double(partial.minutes) / credit : 0
        return "\(Format.days(days)) Urlaubstage · Resturlaub \(Format.days(konto.vacation().remaining)) Tage"
    }

    // MARK: - Nicht gearbeitet

    private var absenceSection: some View {
        VStack(spacing: 12) {
            Picker("Grund", selection: kindBinding) {
                ForEach(DayKind.absences, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)

            VStack(spacing: 6) {
                Text(draft.kind.dayName).font(.headline)
                Text(Format.duration(konto.fullAbsenceCredit(on: date)))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("h gutgeschrieben").foregroundStyle(.secondary)
                Text(target > 0
                     ? "Tagessoll \(Format.duration(target)) h · änderbar in den Einstellungen"
                     : "Laut Einstellungen kein Arbeitstag, daher keine Gutschrift.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if draft.kind == .vacation {
                    let vacation = konto.vacation()
                    Text(vacationText(vacation))
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(vacation.remaining < 0 ? Color.red : Color.accentColor)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .card()
        }
    }

    private func vacationText(_ v: VacationSummary) -> String {
        if isRecorded {
            return "Resturlaub \(v.year): noch \(Format.days(v.remaining)) von \(Format.days(v.available)) Tagen"
        }
        let afterThisDay = v.remaining - (target > 0 ? 1 : 0)
        return "Resturlaub \(v.year): \(Format.days(v.remaining)) Tage, danach \(Format.days(afterThisDay))"
    }

    // MARK: - Summen und Status

    private var totals: some View {
        let daySaldo = konto.credited(draft) - target
        let balance = konto.currentBalance
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Saldo des Tages").font(.caption).foregroundStyle(.secondary)
                Text(Format.saldo(daySaldo))
                    .font(.title2.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(daySaldo.saldoColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text("Überstundenkonto").font(.caption).foregroundStyle(.secondary)
                Text(Format.saldo(balance))
                    .font(.title2.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(balance.saldoColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
    }

    private var recordBar: some View {
        HStack {
            if isRecorded {
                Label("Erfasst, automatisch gespeichert", systemImage: "checkmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.green)
                Spacer()
                Button("Löschen", role: .destructive) {
                    EntryStore.delete(on: date, in: context)
                    var withoutEntry = konto
                    withoutEntry.removeEntry(on: date)
                    draft = withoutEntry.draft(on: date)
                    partialExpanded = false
                }
            } else {
                Text("Noch nicht erfasst")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Tag erfassen", action: persist)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.top, 2)
    }

    // MARK: - Bindings und Speichern

    private var workedBinding: Binding<Bool> {
        Binding(
            get: { draft.kind == .work },
            set: { worked in
                if worked {
                    draft.kind = .work
                } else if draft.kind == .work {
                    draft.kind = .vacation
                }
                persist()
            }
        )
    }

    private var kindBinding: Binding<DayKind> {
        Binding(get: { draft.kind }, set: { draft.kind = $0; persist() })
    }

    private var startBinding: Binding<Date> {
        Binding<Int>(get: { draft.startMinutes }, set: { draft.startMinutes = $0; persist() })
            .asTimeOfDay()
    }

    private func load() {
        draft = konto.draft(on: date)
        partialExpanded = false
    }

    private func persist() {
        EntryStore.save(draft, in: context)
    }
}

// MARK: - Teilweise abwesend

/// Zugeklappt nur eine Zeile; die Optionen erscheinen erst nach dem Antippen.
struct PartialAbsenceCard: View {
    @Binding var partial: PartialAbsence?
    @Binding var expanded: Bool
    let halfDayMinutes: Int
    let restToTargetMinutes: Int
    let info: String
    let onChange: () -> Void

    var body: some View {
        if let current = partial {
            if expanded {
                editor(current)
            } else {
                summary(current)
            }
        } else {
            Button {
                partial = PartialAbsence(kind: .vacation, minutes: halfDayMinutes)
                expanded = true
                onChange()
            } label: {
                Label("Teilweise Urlaub, Krank oder Feiertag", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    )
            }
        }
    }

    private func summary(_ current: PartialAbsence) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("+ \(Format.duration(Double(current.minutes))) h \(current.kind.name)").font(.headline)
                Text(info).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Ändern") { expanded = true }.fontWeight(.semibold)
        }
        .card()
    }

    private func editor(_ current: PartialAbsence) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Teilweise abwesend").font(.headline)
                Spacer()
                Button("Fertig") { expanded = false }.fontWeight(.semibold)
            }
            Picker("Art", selection: Binding(get: { current.kind }, set: { partial?.kind = $0; onChange() })) {
                ForEach(DayKind.absences, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)

            Stepper(value: Binding(get: { current.minutes }, set: { partial?.minutes = $0; onChange() }),
                    in: 15...720, step: 15) {
                HStack {
                    Text("Dauer")
                    Spacer()
                    Text(Format.duration(Double(current.minutes)) + " h").monospacedDigit().fontWeight(.semibold)
                }
            }

            HStack {
                Button {
                    partial?.minutes = halfDayMinutes
                    onChange()
                } label: {
                    Text("½ Tag · \(Format.duration(Double(halfDayMinutes))) h").frame(maxWidth: .infinity)
                }
                Button {
                    partial?.minutes = restToTargetMinutes
                    onChange()
                } label: {
                    Text("Rest bis Soll").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)

            HStack {
                Text(info).font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button("Entfernen", role: .destructive) {
                    partial = nil
                    expanded = false
                    onChange()
                }
                .font(.footnote)
            }
        }
        .card()
    }
}
