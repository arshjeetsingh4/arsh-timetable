import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var phase
    @State private var focusStart: String?
    @State private var showKey = false

    var body: some View {
        TimelineView(.everyMinute) { tl in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header(now: tl.date)
                    dateStrip
                    if let day = store.selectedDay {
                        dayView(day, now: tl.date)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .refreshable { await store.sync() }
        }
        .background(TT.bg.ignoresSafeArea())
        .foregroundStyle(TT.ink)
        .task { await store.sync() }
        .onChange(of: phase) { _, p in
            if p == .active {
                store.reloadLocal()
                Task { await store.sync() }
            }
        }
        .onChange(of: store.selected) { _, _ in focusStart = nil }
        .onAppear { if store.needsKey { showKey = true } }
        .sheet(isPresented: $showKey) {
            KeySheet().environmentObject(store)
                .interactiveDismissDisabled(store.needsKey)
        }
    }

    // MARK: Header

    private func header(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Arsh's timetable")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Spacer()
                Text(now, format: .dateTime.hour().minute())
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(TT.accent)
            }
            .padding(.top, 8)
            Text(bannerText(now: now))
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(TT.ink, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(TT.bg)
            HStack {
                Text(store.syncText)
                    .font(.footnote).foregroundStyle(TT.mute)
                Spacer()
                Button("App key") { showKey = true }
                    .font(.footnote.weight(.semibold))
            }
        }
    }

    private func bannerText(now: Date) -> String {
        let today = TT.dayString(now)
        let left = TT.daysBetween(today, "2026-12-07")
        if left > 1 { return "Day 1 is Monday, December 7. \(left) days to go." }
        if left == 1 { return "Day 1 is tomorrow. Clothes out, alarm set." }
        if let last = store.plan.days.last?.date, today > last { return "December done. Time to plan January." }
        return "Day \(-left + 1) of 25"
    }

    // MARK: Date strip

    private var dateStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.plan.days) { d in
                        let isSel = d.date == store.selected
                        let isToday = d.date == TT.dayString(Date())
                        Button {
                            store.selected = d.date
                        } label: {
                            VStack(spacing: 2) {
                                Text(d.shortWeekday).font(.caption).foregroundStyle(isSel ? TT.bg : TT.mute)
                                Text(d.dayNumber).font(.system(size: 22, weight: .bold, design: .rounded))
                            }
                            .frame(width: 52, height: 62)
                            .foregroundStyle(isSel ? TT.bg : TT.ink)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isSel ? TT.ink : (d.light ? TT.gold.opacity(0.18) : TT.panel))
                            )
                            .overlay(alignment: .topTrailing) {
                                if isToday { Circle().fill(TT.accent).frame(width: 7, height: 7).padding(6) }
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, d.weekday == "Monday" && d.date != store.plan.days.first?.date ? 10 : 0)
                        .id(d.date)
                        .accessibilityLabel("\(d.weekday) December \(d.dayNumber)\(d.label.isEmpty ? "" : ", \(d.label)")")
                    }
                }
                .padding(.vertical, 4)
            }
            .onAppear { proxy.scrollTo(store.selected, anchor: .center) }
            .onChange(of: store.selected) { _, v in
                withAnimation { proxy.scrollTo(v, anchor: .center) }
            }
        }
    }

    // MARK: Day

    @ViewBuilder
    private func dayView(_ day: Day, now: Date) -> some View {
        let useAlt = store.usesAlt(day.date)
        let blocks = day.activeBlocks(useAlt: useAlt)
        let tasks = day.tasks(useAlt: useAlt)
        let isToday = day.date == TT.dayString(now)
        let nowMin: Int? = isToday ? TT.minutesNow(now) : nil
        let current = nowMin.flatMap { n in blocks.first { n >= $0.startMin && n < $0.endMin } }
        let focus = focusStart.flatMap { s in blocks.first { $0.start == s } } ?? current ?? tasks.first
        let done = tasks.filter { store.isDone(day.date, $0.startMin) }.count

        VStack(alignment: .leading, spacing: 4) {
            Text("\(day.weekday), December \(day.dayNumber)\(day.label.isEmpty ? "" : ": \(day.label)")")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text("\(day.week). \(done) of \(tasks.count) done.")
                .font(.subheadline).foregroundStyle(TT.mute)
        }

        if let alt = day.alt {
            Toggle(isOn: Binding(get: { store.usesAlt(day.date) }, set: { store.setAlt(day.date, $0) })) {
                Text(alt.label).font(.subheadline)
            }
            .tint(TT.accent)
        }

        DialView(plan: store.plan, blocks: blocks, nowMinutes: nowMin, focus: focus,
                 now: isToday ? now : nil, picked: focusStart != nil)
            .onTapGesture { focusStart = nil }
            .frame(maxWidth: 360)
            .frame(maxWidth: .infinity)

        LazyVStack(spacing: 0) {
            ForEach(tasks) { b in
                row(day: day, block: b, isNow: current == b)
                Divider().overlay(Color.white.opacity(0.08))
            }
        }
    }

    private func row(day: Day, block b: Block, isNow: Bool) -> some View {
        let done = store.isDone(day.date, b.startMin)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(TT.clock(b.startMin)).font(.system(size: 19, weight: .bold, design: .rounded)).lineLimit(1)
                Text("to \(TT.clock(b.endMin))").font(.caption).foregroundStyle(TT.mute).lineLimit(1)
            }
            .frame(width: 92, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(b.title)
                    .font(.body.weight(.semibold))
                    .strikethrough(done)
                    .foregroundStyle(done ? TT.mute : TT.ink)
                HStack(spacing: 6) {
                    Circle().fill(store.plan.color(b.cat)).frame(width: 8, height: 8)
                    Text(store.plan.category(b.cat).name + (isNow ? " · now" : ""))
                        .font(.caption).foregroundStyle(TT.mute)
                }
                if !b.note.isEmpty {
                    Text(b.note).font(.footnote).foregroundStyle(TT.mute)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { focusStart = b.start }

            Button {
                store.toggle(day.date, b.startMin)
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 28))
                    .foregroundStyle(done ? TT.ink : TT.mute)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Done. Tap to undo." : "Mark done")
        }
        .padding(.vertical, 10)
        .padding(.horizontal, isNow ? 8 : 0)
        .background(isNow ? TT.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
    }
}


/// Asked once: the private app key that links this phone to the sync server.
struct KeySheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect your timetable")
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Paste the app key from your chat with Claude. You only do this once. It lets your ticks sync with your widgets and with Claude.")
                .foregroundStyle(TT.mute)
            TextField("App key", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))
                .padding(12)
                .background(TT.panel, in: RoundedRectangle(cornerRadius: 10))
            HStack {
                Button("Paste") { if let s = UIPasteboard.general.string { key = s } }
                    .buttonStyle(.bordered)
                Spacer()
                Button {
                    busy = true
                    Task {
                        message = await store.saveKey(key)
                        busy = false
                        if message == nil { dismiss() }
                    }
                } label: {
                    if busy { ProgressView() } else { Text("Save and connect").bold() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || busy)
            }
            if let m = message {
                Text(m).font(.footnote).foregroundStyle(.red)
            }
            Spacer()
        }
        .padding(24)
        .background(TT.bg.ignoresSafeArea())
        .foregroundStyle(TT.ink)
        .preferredColorScheme(.dark)
    }
}
