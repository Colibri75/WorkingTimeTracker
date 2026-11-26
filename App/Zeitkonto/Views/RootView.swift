import SwiftUI
import SwiftData
import ZeitkontoCore

struct RootView: View {
    enum AppTab: Hashable { case today, week, stats, settings }

    @Query private var records: [WorkDayRecord]
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab = AppTab.today
    @State private var selectedDate = LocalDate.today()
    @State private var today = LocalDate.today()

    var body: some View {
        let konto = Zeitkonto(
            settings: settingsStore.settings,
            entries: records.compactMap(\.entry),
            today: today
        )
        TabView(selection: $selectedTab) {
            TodayView(konto: konto, date: $selectedDate)
                .tabItem { Label("Heute", systemImage: "clock") }
                .tag(AppTab.today)
            WeekView(konto: konto) { date in
                selectedDate = date
                selectedTab = .today
            }
            .tabItem { Label("Woche", systemImage: "calendar") }
            .tag(AppTab.week)
            StatsView(konto: konto)
                .tabItem { Label("Statistik", systemImage: "chart.bar") }
                .tag(AppTab.stats)
            SettingsView(konto: konto)
                .tabItem { Label("Einstellungen", systemImage: "slider.horizontal.3") }
                .tag(AppTab.settings)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            let now = LocalDate.today()
            if now != today {
                // Neuer Tag seit dem letzten Öffnen: auf heute springen.
                if selectedDate == today { selectedDate = now }
                today = now
            }
            EntryStore.removeSyncDuplicates(in: context)
        }
        .onChange(of: records.count) {
            EntryStore.removeSyncDuplicates(in: context)
        }
    }
}
