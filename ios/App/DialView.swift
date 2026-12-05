import SwiftUI

/// The 24-hour watch dial: one coloured arc per block, a white hand for "now" on today.
struct DialView: View {
    let plan: Plan
    let blocks: [Block]
    let nowMinutes: Int?
    let focus: Block?
    /// Today only: the live time, shown big in the middle of the dial.
    var now: Date? = nil
    /// True when the person tapped a block, so the middle shows that block instead of the clock.
    var picked: Bool = false

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let side = min(size.width, size.height)
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let R = side / 2 - 2
                let th = max(18, side * 0.09)
                let ri = R - th

                ctx.fill(circle(c, R), with: .color(Color(white: 0.12)))
                for b in blocks {
                    let dim = focus != nil && focus != b
                    ctx.fill(ring(c, R, ri, b.startMin, b.endMin), with: .color(plan.color(b.cat).opacity(dim ? 0.45 : 1)))
                }
                ctx.fill(circle(c, ri - 2), with: .color(Color(red: 0.07, green: 0.08, blue: 0.10)))

                // Hour numbers, like a 24-hour watch: every 3 hours, with AM/PM at 12.
                let labelR = ri - 30
                for h in stride(from: 0, to: 24, by: 3) {
                    let label: String
                    switch h {
                    case 0: label = "12 AM"
                    case 12: label = "12 PM"
                    default: label = "\(h % 12)"
                    }
                    let big = h % 6 == 0
                    let text = Text(label)
                        .font(.system(size: big ? (h % 12 == 0 ? 12 : 15) : 13, weight: big ? .bold : .semibold, design: .rounded))
                        .foregroundColor(Color(white: big ? 0.92 : 0.7))
                    ctx.draw(text, at: point(c, labelR, angle(h * 60)), anchor: .center)
                }

                for h in 0..<24 {
                    let a = angle(h * 60)
                    let len: CGFloat = h % 6 == 0 ? 13 : 6
                    var p = Path()
                    p.move(to: point(c, ri - 6, a))
                    p.addLine(to: point(c, ri - 6 - len, a))
                    ctx.stroke(p, with: .color(Color(white: 0.85)), style: StrokeStyle(lineWidth: h % 6 == 0 ? 2.5 : 1.2, lineCap: .round))
                }

                if let n = nowMinutes {
                    let a = angle(n)
                    var hand = Path()
                    // A pointer on the ring, so the live time in the middle stays clear.
                    hand.move(to: point(c, ri - 20, a))
                    hand.addLine(to: point(c, R + 2, a))
                    ctx.stroke(hand, with: .color(.white), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    ctx.fill(circle(point(c, R + 2, a), 6), with: .color(.white))
                    ctx.fill(circle(point(c, R + 2, a), 4), with: .color(TT.accent))
                }
            }
            center
                .foregroundStyle(.white)
                .frame(maxWidth: 150)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var center: some View {
        let showClock = now != nil && !picked
        VStack(spacing: 3) {
            if showClock, let now = now {
                Text(now, format: .dateTime.hour().minute())
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if let f = focus, let n = nowMinutes, n >= f.startMin && n < f.endMin {
                    HStack(spacing: 5) {
                        Circle().fill(plan.color(f.cat)).frame(width: 7, height: 7)
                        Text(f.title).font(.footnote.weight(.semibold)).lineLimit(2)
                    }
                    .multilineTextAlignment(.center)
                    Text("\(f.endMin - n) min left").font(.caption).foregroundStyle(Color(white: 0.7))
                }
            } else if let f = focus {
                Text(plan.category(f.cat).name).font(.caption).foregroundStyle(Color(white: 0.7))
                Text(f.title)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                Text("\(TT.clock(f.startMin)) to \(TT.clock(f.endMin))")
                    .font(.caption.weight(.semibold)).foregroundStyle(Color(white: 0.8))
            }
        }
    }

    private func angle(_ minutes: Int) -> Double { Double(minutes) / 1440 * 2 * .pi - .pi / 2 }

    private func point(_ c: CGPoint, _ r: CGFloat, _ a: Double) -> CGPoint {
        CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }

    /// A ring segment built from points, so the direction never depends on arc conventions.
    private func ring(_ c: CGPoint, _ R: CGFloat, _ ri: CGFloat, _ s: Int, _ e: Int) -> Path {
        let gap = 0.004
        let a0 = angle(s) + gap, a1 = angle(e) - gap
        guard a1 > a0 else { return Path() }
        let steps = max(2, Int((a1 - a0) / (Double.pi / 180)))
        var p = Path()
        for i in 0...steps {
            let a = a0 + (a1 - a0) * Double(i) / Double(steps)
            let pt = point(c, R, a)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        for i in stride(from: steps, through: 0, by: -1) {
            let a = a0 + (a1 - a0) * Double(i) / Double(steps)
            p.addLine(to: point(c, ri, a))
        }
        p.closeSubpath()
        return p
    }
}
