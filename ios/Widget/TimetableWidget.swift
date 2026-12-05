import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Timeline

struct Upcoming: Hashable {
    let block: Block
    let start: Date
}

struct DaySnap {
    let date: String
    let weekday: String
    let label: String
    let current: Block?
    let currentStart: Date?
    let currentEnd: Date?
    let upcoming: [Upcoming]
    let tasks: [Block]
    let doneStarts: Set<Int>
    let colors: [String: Color]
    var done: Int { tasks.filter { doneStarts.contains($0.startMin) }.count }
    func color(_ cat: String) -> Color { colors[cat] ?? .gray }
}

enum WState {
    case before(days: Int)
    case day(DaySnap)
    case after
}

struct Entry: TimelineEntry {
    let date: Date
    let state: WState
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Self.entry(at: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Self.entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let now = Date()
            let today = TT.dayString(now)
            if Shared.configured {
                _ = await TickSync.push()
                let tomorrow = TT.dayString(now.addingTimeInterval(86_400))
                _ = await TickSync.pull(from: today, to: tomorrow)
            }
            // One entry at every block boundary, so the widget flips exactly on time without the network.
            var dates: [Date] = [now]
            let plan = Plan.load()
            for offset in 0...1 {
                let ds = TT.dayString(now.addingTimeInterval(Double(offset) * 86_400))
                guard let day = plan.day(ds) else { continue }
                for b in day.activeBlocks(useAlt: TickSync.usesAlt(ds)) {
                    if let d = TT.date(day: ds, minutes: b.startMin), d > now { dates.append(d) }
                }
            }
            if let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) {
                dates.append(midnight)
            }
            let entries = Array(Set(dates)).sorted().prefix(60).map { Self.entry(at: $0) }
            // Check back every 30 minutes for ticks made on other devices or by Claude.
            completion(Timeline(entries: Array(entries), policy: .after(now.addingTimeInterval(30 * 60))))
        }
    }

    static func entry(at date: Date) -> Entry {
        let plan = Plan.load()
        let ds = TT.dayString(date)
        guard let first = plan.days.first?.date, let last = plan.days.last?.date else {
            return Entry(date: date, state: .after)
        }
        if ds < first { return Entry(date: date, state: .before(days: TT.daysBetween(ds, "2026-12-07"))) }
        if ds > last { return Entry(date: date, state: .after) }
        guard let day = plan.day(ds) else { return Entry(date: date, state: .after) }

        let useAlt = TickSync.usesAlt(ds)
        let blocks = day.activeBlocks(useAlt: useAlt)
        let m = TT.minutesNow(date)
        let current = blocks.first { m >= $0.startMin && m < $0.endMin }
        let upcoming = blocks.filter { $0.startMin > m }.prefix(4).compactMap { b -> Upcoming? in
            guard let d = TT.date(day: ds, minutes: b.startMin) else { return nil }
            return Upcoming(block: b, start: d)
        }
        let ticks = TickSync.all()
        let tasks = day.tasks(useAlt: useAlt)
        let doneStarts = Set(tasks.filter { ticks[TT.key(ds, $0.startMin)] == true }.map { $0.startMin })
        var colors: [String: Color] = [:]
        for (k, _) in plan.categories { colors[k] = plan.color(k) }

        let snap = DaySnap(
            date: ds, weekday: day.weekday, label: day.label,
            current: current,
            currentStart: current.flatMap { TT.date(day: ds, minutes: $0.startMin) },
            currentEnd: current.flatMap { TT.date(day: ds, minutes: $0.endMin) },
            upcoming: Array(upcoming), tasks: tasks, doneStarts: doneStarts, colors: colors
        )
        return Entry(date: date, state: .day(snap))
    }
}

// MARK: - Views

struct TickButton: View {
    let date: String
    let block: Block
    let done: Bool
    var size: CGFloat = 26
    var tint: Color = .white

    var body: some View {
        Button(intent: ToggleTickIntent(date: date, start: block.startMin)) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(done ? tint : tint.opacity(0.9))
        }
        .buttonStyle(.plain)
    }
}

struct Countdown: View {
    let start: Date?
    let end: Date?
    var body: some View {
        if let s = start, let e = end, s < e {
            Text(timerInterval: s...e, countsDown: true)
                .monospacedDigit()
        }
    }
}

struct NowBlock: View {
    let s: DaySnap
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let c = s.current {
                HStack(spacing: 6) {
                    Circle().fill(s.color(c.cat)).frame(width: 8, height: 8)
                    Text("Now").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.7))
                }
                Text(c.title)
                    .font(.system(.headline, design: .rounded))
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 4) {
                    Text("Left:").foregroundStyle(.white.opacity(0.6))
                    Countdown(start: s.currentStart, end: s.currentEnd)
                }
                .font(.caption.weight(.semibold))
            } else {
                Text("Free").font(.headline)
            }
        }
    }
}

struct SmallView: View {
    let s: DaySnap
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NowBlock(s: s)
            Spacer(minLength: 0)
            HStack {
                Text("\(s.done)/\(s.tasks.count) done").font(.caption2).foregroundStyle(.white.opacity(0.6))
                Spacer()
                if let c = s.current, c.start != "00:00" {
                    TickButton(date: s.date, block: c, done: s.doneStarts.contains(c.startMin), size: 24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct MediumView: View {
    let s: DaySnap
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            SmallView(s: s)
            VStack(alignment: .leading, spacing: 7) {
                Text("Next").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.6))
                ForEach(s.upcoming.prefix(3), id: \.self) { u in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(TT.clock(u.block.startMin)).font(.caption2.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(.white.opacity(0.7)).frame(width: 54, alignment: .leading)
                        Text(u.block.title).font(.caption).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Looks like Apple's Reminders widget: a title, a big count, and a list of tickable rows.
struct LargeView: View {
    let s: DaySnap
    private let maxRows = 9

    private var rows: [Block] {
        let from = s.current?.startMin ?? 0
        return Array(s.tasks.filter { $0.endMin > from }.prefix(maxRows))
    }
    private var remaining: Int { s.tasks.count - s.done }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Today").font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("\(s.weekday)\(s.label.isEmpty ? "" : " · \(s.label)")")
                        .font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer()
                Text("\(remaining)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(TT.accent)
            }
            .padding(.bottom, 8)

            ForEach(Array(rows.enumerated()), id: \.element) { i, b in
                let isNow = s.current == b
                let done = s.doneStarts.contains(b.startMin)
                HStack(alignment: .center, spacing: 10) {
                    TickButton(date: s.date, block: b, done: done, size: 21, tint: s.color(b.cat))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.title)
                            .font(.system(size: 14, weight: isNow ? .semibold : .regular))
                            .foregroundStyle(done ? .white.opacity(0.45) : .white)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text("\(TT.clock(b.startMin)) – \(TT.clock(b.endMin))")
                            if isNow {
                                Text("·")
                                Countdown(start: s.currentStart, end: s.currentEnd)
                                Text("left")
                            }
                        }
                        .font(.system(size: 11, weight: isNow ? .semibold : .regular))
                        .foregroundStyle(isNow ? TT.accent : .white.opacity(0.55))
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
                if i < rows.count - 1 {
                    Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5).padding(.leading, 31)
                }
            }
            Spacer(minLength: 0)
            if s.tasks.filter({ $0.endMin > (s.current?.startMin ?? 0) }).count > maxRows {
                Text("More in the app").font(.caption2).foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

struct WidgetRoot: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        switch entry.state {
        case .before(let days):
            message(days == 1 ? "Day 1 is tomorrow" : "Day 1 in \(days) days", sub: "Monday, December 7")
        case .after:
            message("December done", sub: "Time to plan January")
        case .day(let s):
            switch family {
            case .systemSmall: SmallView(s: s)
            case .systemMedium: MediumView(s: s)
            case .systemLarge, .systemExtraLarge: LargeView(s: s)
            case .accessoryCircular:
                Gauge(value: Double(s.done), in: 0...Double(max(1, s.tasks.count))) {
                    Text("Done")
                } currentValueLabel: {
                    Text("\(s.done)")
                }
                .gaugeStyle(.accessoryCircularCapacity)
            case .accessoryInline:
                if let c = s.current { Text("\(c.title) until \(TT.clock(c.endMin))") } else { Text("Timetable") }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    if let c = s.current {
                        Text(c.title).font(.headline).lineLimit(1)
                        HStack(spacing: 4) { Text("Left"); Countdown(start: s.currentStart, end: s.currentEnd) }.font(.caption)
                    }
                    if let n = s.upcoming.first {
                        Text("Next \(TT.clock(n.block.startMin)) \(n.block.title)").font(.caption).lineLimit(1)
                    }
                }
            default: SmallView(s: s)
            }
        }
    }

    @ViewBuilder
    private func message(_ title: String, sub: String) -> some View {
        if family == .accessoryInline {
            Text(title)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(.headline, design: .rounded))
                Text(sub).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Widget

struct TimetableWidget: Widget {
    let kind = "TimetableWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            WidgetRoot(entry: entry)
                .foregroundStyle(.white)
                .containerBackground(for: .widget) { TT.bg }
        }
        .configurationDisplayName("Timetable")
        .description("What's on now, what's next, and tick it off.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

@main
struct TimetableWidgetBundle: WidgetBundle {
    var body: some Widget {
        TimetableWidget()
    }
}
