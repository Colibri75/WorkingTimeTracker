import SwiftUI
import SwiftData
import CloudKit
import UniformTypeIdentifiers
import ZeitkontoCore

struct SettingsView: View {
    let konto: Zeitkonto

    @Environment(SettingsStore.self) private var store
    @Environment(\.modelContext) private var context
    @State private var showImporter = false
    @State private var confirmDeleteAll = false
    @State private var importMessage: String?
    @State private var iCloudStatus = "Wird geprüft …"

    var body: some View {
        @Bindable var bindable = store
        let s = store.settings

        NavigationStack {
            Form {
                Section {
                    Stepper(value: $bindable.settings.weeklyMinutes, in: 60...3600, step: 30) {
                        LabeledContent("Wochenstunden", value: "\(Format.hours(s.weeklyMinutes)) h")
                    }
                    WeekdayPicker(selection: $bindable.settings.workdays)
                    LabeledContent("Tagessoll", value: "\(Format.duration(s.dailyTargetMinutes)) h")
                } header: {
                    Text("Arbeitszeit")
                } footer: {
                    Text("\(Format.hours(s.weeklyMinutes)) h ÷ \(s.workdays.count) Tage = \(Format.duration(s.dailyTargetMinutes)) h pro Arbeitstag")
                }

                Section("Vorgaben für neue Tage") {
                    DatePicker("Gekommen um", selection: $bindable.settings.defaultStartMinutes.asTimeOfDay(),
                               displayedComponents: .hourAndMinute)
                    Stepper(value: $bindable.settings.defaultPauseMinutes, in: 0...120, step: 5) {
                        LabeledContent("Pause", value: "\(s.defaultPauseMinutes) min")
                    }
                }

                Section {
                    Stepper(value: $bindable.settings.startBalanceMinutes, in: -100_000...100_000, step: 15) {
                        LabeledContent("Startwert", value: Format.saldo(Double(s.startBalanceMinutes)))
                    }
                    DatePicker("Erfassung seit", selection: $bindable.settings.trackingStart.asDate(),
                               in: ...Date.now, displayedComponents: .date)
                } header: {
                    Text("Überstunden")
                } footer: {
                    Text("Startwert: Überstunden, die du vorher schon hattest. Ab dem Erfassungsbeginn zählen Arbeitstage ohne Eintrag als Minusstunden.")
                }

                Section {
                    Stepper(value: $bindable.settings.vacationDaysPerYear, in: 0...60, step: 1) {
                        LabeledContent("Urlaubstage pro Jahr", value: Format.days(s.vacationDaysPerYear))
                    }
                    Stepper(value: $bindable.settings.vacationStartBalance, in: -20...100, step: 0.5) {
                        LabeledContent("Resturlaub zum Start", value: Format.days(s.vacationStartBalance))
                    }
                } header: {
                    Text("Urlaubskonto")
                } footer: {
                    Text("Resturlaub am \(Format.date(s.trackingStart)). Jedes Jahr am 1. Januar kommen \(Format.days(s.vacationDaysPerYear)) Tage dazu, nicht genommener Urlaub wird übernommen. Aktuell übrig: \(Format.days(konto.vacation().remaining)) Tage.")
                }

                Section {
                    Picker("Gutschrift pro Tag", selection: creditIsFixed) {
                        Text("Wie Tagessoll").tag(false)
                        Text("Fester Wert").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if case .fixed(let minutes) = s.absenceCredit {
                        Stepper(value: fixedCreditMinutes, in: 0...720, step: 15) {
                            LabeledContent("Stunden pro Tag", value: "\(Format.duration(Double(minutes))) h")
                        }
                    }
                } header: {
                    Text("Urlaub, Krank & Feiertag")
                } footer: {
                    Text(creditFooter(s))
                }

                Section {
                    LabeledContent("iCloud-Sync", value: iCloudStatus)
                    ShareLink(item: CSVExport(text: konto.csv()), preview: SharePreview("Zeitkonto.csv")) {
                        Label("Als CSV exportieren", systemImage: "tablecells")
                    }
                    ShareLink(item: BackupExport(data: (try? BackupCodec.encode(konto.backup())) ?? Data()),
                              preview: SharePreview("Zeitkonto-Backup.json")) {
                        Label("Backup exportieren", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("Backup importieren", systemImage: "square.and.arrow.down")
                    }
                    Button(role: .destructive) {
                        confirmDeleteAll = true
                    } label: {
                        Label("Alle Einträge löschen", systemImage: "trash")
                    }
                } header: {
                    Text("Daten")
                } footer: {
                    Text("Einträge und Einstellungen werden über deine private iCloud zwischen deinen Geräten abgeglichen.")
                }
            }
            .navigationTitle("Einstellungen")
            .task { iCloudStatus = await Self.cloudStatusText() }
            .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
                Task { iCloudStatus = await Self.cloudStatusText() }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                importBackup(result)
            }
            .confirmationDialog("Alle \(konto.entries.count) Einträge löschen?",
                                isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { EntryStore.deleteAll(in: context) }
            } message: {
                Text("Das lässt sich nicht rückgängig machen und betrifft auch deine anderen Geräte.")
            }
            .alert("Import", isPresented: Binding(get: { importMessage != nil },
                                                  set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
        }
    }

    /// Fragt CloudKit direkt. iCloud Drive muss dafür nicht eingeschaltet sein.
    private static func cloudStatusText() async -> String {
        do {
            switch try await CKContainer.default().accountStatus() {
            case .available: return "Aktiv"
            case .noAccount: return "Nicht angemeldet"
            case .restricted: return "Eingeschränkt"
            case .temporarilyUnavailable: return "Vorübergehend nicht verfügbar"
            case .couldNotDetermine: return "Unbekannt"
            @unknown default: return "Unbekannt"
            }
        } catch {
            return "Unbekannt"
        }
    }

    private var creditIsFixed: Binding<Bool> {
        Binding(
            get: {
                if case .fixed = store.settings.absenceCredit { return true }
                return false
            },
            set: { fixed in
                store.settings.absenceCredit = fixed ? .fixed(minutes: 480) : .dailyTarget
            }
        )
    }

    private var fixedCreditMinutes: Binding<Int> {
        Binding(
            get: {
                if case .fixed(let minutes) = store.settings.absenceCredit { return minutes }
                return 480
            },
            set: { store.settings.absenceCredit = .fixed(minutes: $0) }
        )
    }

    private func creditFooter(_ s: Settings) -> String {
        let daily = s.dailyTargetMinutes
        let credit: Double
        switch s.absenceCredit {
        case .dailyTarget: credit = daily
        case .fixed(let minutes): credit = Double(minutes)
        }
        let base = "Ein Urlaubs-, Krankheits- oder Feiertag zählt mit \(Format.duration(credit)) h."
        let difference = credit - daily
        if Int(difference.rounded()) == 0 { return base + " Das Konto bleibt dabei unverändert." }
        return base + " Bei \(Format.duration(daily)) h Tagessoll sind das \(Format.saldo(difference)) h pro Tag auf dem Konto."
    }

    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            let backup = try BackupCodec.decode(Data(contentsOf: url))
            store.settings = backup.settings
            EntryStore.importEntries(backup.entries, in: context)
            importMessage = "\(backup.entries.count) Tage aus dem Backup übernommen."
        } catch {
            importMessage = "Das Backup konnte nicht gelesen werden: \(error.localizedDescription)"
        }
    }
}

/// Sieben Knöpfe Mo–So; mindestens ein Arbeitstag bleibt immer ausgewählt.
struct WeekdayPicker: View {
    @Binding var selection: Set<Weekday>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Arbeitstage")
            HStack(spacing: 6) {
                ForEach(Weekday.allCases, id: \.self) { day in
                    let isOn = selection.contains(day)
                    Button {
                        if isOn {
                            if selection.count > 1 { selection.remove(day) }
                        } else {
                            selection.insert(day)
                        }
                    } label: {
                        Text(day.shortName)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(isOn ? Color.white : Color.secondary)
                            .background(isOn ? Color.accentColor : Color(.systemGray5),
                                        in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(day.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }
}
