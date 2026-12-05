import SwiftUI
import WidgetKit

@main
struct TimetableApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
final class AppStore: ObservableObject {
    @Published var plan: Plan
    @Published var ticks: [String: Bool]
    @Published var selected: String
    @Published var syncText: String = ""
    @Published var syncing = false

    init() {
        let p = Plan.load()
        plan = p
        ticks = TickSync.all()
        let today = TT.dayString(Date())
        selected = p.day(today) != nil ? today : (p.days.first?.date ?? today)
        updateSyncText(ok: nil)
    }

    var selectedDay: Day? { plan.day(selected) }

    func isDone(_ date: String, _ start: Int) -> Bool { ticks[TT.key(date, start)] ?? false }
    func usesAlt(_ date: String) -> Bool { isDone(date, TT.altStart) }

    func toggle(_ date: String, _ start: Int) {
        TickSync.toggle(date, start)
        changed()
    }

    func setAlt(_ date: String, _ on: Bool) {
        TickSync.setLocal(date, TT.altStart, on)
        changed()
    }

    private func changed() {
        ticks = TickSync.all()
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            let ok = await TickSync.push()
            updateSyncText(ok: ok)
        }
    }

    func reloadLocal() { ticks = TickSync.all() }

    var needsKey: Bool { Shared.token.isEmpty }

    /// Saves the key, then checks it against the server. Returns nil if it works, else a short reason.
    func saveKey(_ key: String) async -> String? {
        Shared.saveToken(key)
        guard Shared.configured, let url = URL(string: Shared.apiBase + "/api/ticks?from=2026-12-01&to=2026-12-01") else {
            return "That key looks empty."
        }
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.setValue("Bearer \(Shared.token)", forHTTPHeaderField: "Authorization")
        guard let result = try? await URLSession.shared.data(for: r) else { return "Couldn't reach the server. Check your internet." }
        let code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { Shared.saveToken(""); return "That key isn't right. Copy it again from the chat." }
        if code != 200 { return "The server answered \(code). Try again in a minute." }
        objectWillChange.send()
        await sync()
        return nil
    }

    func sync() async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        await TickSync.pullPlan()
        plan = Plan.load()
        guard let first = plan.days.first?.date, let last = plan.days.last?.date else { return }
        let ok = await TickSync.sync(from: first, to: last)
        ticks = TickSync.all()
        updateSyncText(ok: ok)
    }

    private func updateSyncText(ok: Bool?) {
        if !Shared.configured { syncText = "Not connected to the sync server. Ticks stay on this phone."; return }
        if ok == false { syncText = "Offline. Ticks are saved and will sync when you're back online."; return }
        if !TickSync.pending().isEmpty { syncText = "Waiting to sync…"; return }
        if let last = TickSync.lastSync {
            let f = RelativeDateTimeFormatter()
            f.unitsStyle = .full
            syncText = "Synced \(f.localizedString(for: last, relativeTo: Date()))"
        } else {
            syncText = "Ready to sync"
        }
    }
}
