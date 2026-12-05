import Foundation
import WidgetKit

/// Settings baked into the app at build time, plus the storage shared by the app and its widgets.
enum Shared {
    /// AltStore and SideStore rename app groups when they sign the app and list the new names here.
    static var appGroup: String {
        if let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String], let first = groups.first {
            return first
        }
        return "group.com.arsh.timetable"
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static var apiBase: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "TTApiBase") as? String) ?? ""
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    /// The private app key. Saved on the phone the first time the app opens (never built into the app file).
    static var token: String {
        let saved = defaults.string(forKey: "apiToken") ?? UserDefaults.standard.string(forKey: "apiToken")
        let built = Bundle.main.object(forInfoDictionaryKey: "TTApiToken") as? String
        return (saved ?? built ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func saveToken(_ key: String) {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(k, forKey: "apiToken")
        UserDefaults.standard.set(k, forKey: "apiToken")
    }

    static var configured: Bool { apiBase.hasPrefix("https://") && !token.isEmpty }
}

/// Ticks live in shared storage first, so the app and widgets update instantly,
/// then sync to the server so the other devices and Claude see them.
enum TickSync {
    private struct TickDTO: Codable { let date: String; let start: Int; let done: Bool }
    private struct TicksResponse: Codable { let ticks: [TickDTO] }

    static func all() -> [String: Bool] {
        (Shared.defaults.dictionary(forKey: "ticks") as? [String: Bool]) ?? [:]
    }

    static func pending() -> [String: Bool] {
        (Shared.defaults.dictionary(forKey: "pending") as? [String: Bool]) ?? [:]
    }

    static func isDone(_ date: String, _ start: Int) -> Bool { all()[TT.key(date, start)] ?? false }
    static func usesAlt(_ date: String) -> Bool { isDone(date, TT.altStart) }
    static var lastSync: Date? { Shared.defaults.object(forKey: "lastSync") as? Date }

    static func setLocal(_ date: String, _ start: Int, _ done: Bool) {
        let k = TT.key(date, start)
        var a = all(); a[k] = done
        Shared.defaults.set(a, forKey: "ticks")
        var p = pending(); p[k] = done
        Shared.defaults.set(p, forKey: "pending")
    }

    static func toggle(_ date: String, _ start: Int) {
        setLocal(date, start, !isDone(date, start))
    }

    private static func request(_ path: String, method: String = "GET", body: Data? = nil) -> URLRequest? {
        guard Shared.configured, let url = URL(string: Shared.apiBase + path) else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.httpMethod = method
        r.setValue("Bearer \(Shared.token)", forHTTPHeaderField: "Authorization")
        if let body = body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }

    private static func status(_ resp: URLResponse) -> Int { (resp as? HTTPURLResponse)?.statusCode ?? 0 }

    /// Sends every tick that has not reached the server yet. Returns false if any failed.
    @discardableResult
    static func push() async -> Bool {
        var ok = true
        for (k, done) in pending() {
            let parts = k.split(separator: "|")
            guard parts.count == 2, let start = Int(parts[1]) else { continue }
            let dto = TickDTO(date: String(parts[0]), start: start, done: done)
            guard let body = try? JSONEncoder().encode(dto),
                  let req = request("/api/ticks", method: "POST", body: body) else { return false }
            guard let result = try? await URLSession.shared.data(for: req), status(result.1) == 200 else {
                ok = false
                continue
            }
            var p = pending()
            if p[k] == done { p.removeValue(forKey: k) }
            Shared.defaults.set(p, forKey: "pending")
        }
        return ok
    }

    /// Downloads ticks for a date range and merges them in (unsent local ticks win).
    @discardableResult
    static func pull(from: String, to: String) async -> Bool {
        guard let req = request("/api/ticks?from=\(from)&to=\(to)"),
              let result = try? await URLSession.shared.data(for: req),
              status(result.1) == 200,
              let decoded = try? JSONDecoder().decode(TicksResponse.self, from: result.0) else { return false }
        var a = all()
        let p = pending()
        for k in Array(a.keys) {
            let d = String(k.split(separator: "|").first ?? "")
            if d >= from && d <= to && p[k] == nil { a.removeValue(forKey: k) }
        }
        for t in decoded.ticks {
            let k = TT.key(t.date, t.start)
            if p[k] == nil { a[k] = t.done }
        }
        Shared.defaults.set(a, forKey: "ticks")
        Shared.defaults.set(Date(), forKey: "lastSync")
        return true
    }

    /// Fetches the latest plan from the server so schedule changes arrive without reinstalling.
    static func pullPlan() async {
        guard let req = request("/api/plan"),
              let result = try? await URLSession.shared.data(for: req),
              status(result.1) == 200,
              let plan = try? JSONDecoder().decode(Plan.self, from: result.0),
              !plan.days.isEmpty else { return }
        Shared.defaults.set(result.0, forKey: "plan")
    }

    @discardableResult
    static func sync(from: String, to: String) async -> Bool {
        _ = await push()
        let ok = await pull(from: from, to: to)
        WidgetCenter.shared.reloadAllTimelines()
        return ok
    }
}
