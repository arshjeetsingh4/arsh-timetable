import Foundation
import SwiftUI

// MARK: - Plan data (same shape as shared/plan.json)

struct Plan: Codable {
    let categories: [String: Category]
    let days: [Day]
}

struct Category: Codable {
    let name: String
    let color: String
}

struct AltPlan: Codable {
    let label: String
    let blocks: [Block]
}

struct Day: Codable, Identifiable {
    let date: String
    let weekday: String
    let label: String
    let week: String
    let light: Bool
    let blocks: [Block]
    let alt: AltPlan?
    var id: String { date }

    func activeBlocks(useAlt: Bool) -> [Block] {
        if useAlt, let alt = alt { return alt.blocks }
        return blocks
    }

    /// Everything except the overnight sleep block that starts at midnight.
    func tasks(useAlt: Bool) -> [Block] {
        activeBlocks(useAlt: useAlt).filter { $0.start != "00:00" }
    }

    var dayNumber: String { String(Int(date.suffix(2)) ?? 0) }
    var shortWeekday: String { String(weekday.prefix(3)) }
}

struct Block: Codable, Hashable, Identifiable {
    let start: String
    let end: String
    let cat: String
    let title: String
    let note: String
    var id: String { start }
    var startMin: Int { TT.minutes(start) }
    var endMin: Int { TT.minutes(end) }
}

extension Plan {
    static let empty = Plan(categories: [:], days: [])

    static func bundled() -> Plan? {
        guard let url = Bundle.main.url(forResource: "plan", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Plan.self, from: data)
    }

    /// The newest plan downloaded from the server, else the one shipped inside the app.
    static func load() -> Plan {
        if let data = Shared.defaults.data(forKey: "plan"),
           let plan = try? JSONDecoder().decode(Plan.self, from: data), !plan.days.isEmpty {
            return plan
        }
        return bundled() ?? .empty
    }

    func day(_ date: String) -> Day? { days.first { $0.date == date } }

    func category(_ key: String) -> Category {
        categories[key] ?? Category(name: key, color: "#888888")
    }

    func color(_ key: String) -> Color { TT.color(category(key).color) }
}

// MARK: - Helpers

enum TT {
    static let altStart = -1

    static func minutes(_ s: String) -> Int {
        let p = s.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : 0
    }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func dayString(_ d: Date) -> String { dayFormatter.string(from: d) }
    static func dayDate(_ s: String) -> Date? { dayFormatter.date(from: s) }

    static func date(day: String, minutes: Int) -> Date? {
        guard let d = dayDate(day) else { return nil }
        return Calendar.current.date(byAdding: .minute, value: minutes, to: d)
    }

    static func minutesNow(_ d: Date = Date()) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func clock(_ minutes: Int) -> String {
        let h = (minutes / 60) % 24, m = minutes % 60
        return "\(h % 12 == 0 ? 12 : h % 12):\(String(format: "%02d", m)) \(h < 12 ? "AM" : "PM")"
    }

    static func key(_ date: String, _ start: Int) -> String { "\(date)|\(start)" }

    static func daysBetween(_ a: String, _ b: String) -> Int {
        guard let x = dayDate(a), let y = dayDate(b) else { return 0 }
        return Calendar.current.dateComponents([.day], from: x, to: y).day ?? 0
    }

    static func color(_ hex: String) -> Color {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return .gray }
        return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static let ink = Color(red: 0.93, green: 0.94, blue: 0.95)
    static let mute = Color(red: 0.60, green: 0.63, blue: 0.68)
    static let bg = Color(red: 0.06, green: 0.067, blue: 0.08)
    static let panel = Color(red: 0.09, green: 0.10, blue: 0.125)
    static let accent = Color(red: 0.145, green: 0.388, blue: 0.922)
    static let gold = Color(red: 0.85, green: 0.635, blue: 0.106)
}
