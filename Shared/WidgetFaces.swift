import SwiftUI

/// What the home screen widgets draw. Plain views, so they can be checked outside a widget too.
struct NextFace: View {
    let g: Glance, now: Date, wide: Bool
    var body: some View {
        let run = g.current(now), l = run ?? g.next(now)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                He(run != nil ? "עכשיו" : "השיעור הבא").font(.he(14, .bold)).foregroundStyle(run != nil ? Ink.green : Ink.accent)
                Spacer(minLength: 0)
                if g.unpaid > 0 { HStack(spacing: 2) { Image(systemName: "shekelsign.circle.fill"); He("\(g.unpaid)") }.font(.he(13, .bold)).foregroundStyle(Ink.coral) }
            }
            if let l {
                Spacer(minLength: 0)
                HStack(spacing: 9) {
                    if wide { Mark(l: l, size: 44) }
                    VStack(alignment: .leading, spacing: 0) {
                        He(l.name).font(.he(wide ? 25 : 23, .black)).lineLimit(1).minimumScaleFactor(0.6)
                        He("\(Day.near(Day.key(l.start), now: now)) \(Day.range(l.start, l.end))").font(.he(14)).foregroundStyle(Ink.mute).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if wide { Spacer(); count(l, run != nil) }
                }
                Spacer(minLength: 0)
                if !wide { count(l, run != nil) }
            } else {
                Spacer(); He("אין שיעורים קרובים").font(.he(18, .bold)); Spacer()
            }
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    @ViewBuilder private func count(_ l: Glance.Item, _ running: Bool) -> some View {
        let to = running ? l.end : l.start
        if to.timeIntervalSince(now) < 12 * 3600 {
            HStack(spacing: 5) {
                Image(systemName: "timer").font(.system(size: 13, weight: .bold))
                Text(timerInterval: now...max(to, now), countsDown: true).monospacedDigit().lineLimit(1).multilineTextAlignment(.leading)
            }.font(.he(18, .bold)).foregroundStyle(running ? Ink.green : Ink.green).frame(maxWidth: wide ? 104 : .infinity, alignment: .leading)
        } else {
            let n = Day.gap(Day.key(now), Day.key(l.start))
            He(n <= 1 ? "מחר" : "בעוד \(n) ימים").font(.he(16, .bold)).foregroundStyle(Ink.green)
        }
    }
}

struct DayFace: View {
    let g: Glance, now: Date, rows: Int
    var body: some View {
        let left = g.items.filter { $0.end > now }, first = left.first.map { Day.key($0.start) }
        let a = left.filter { Day.key($0.start) == first }
        VStack(alignment: .leading, spacing: 8) {
            HStack { He(first.map { Day.near($0, now: now) == "היום" ? "היום" : "\(Day.near($0, now: now)) \(Day.short($0))" } ?? "השיעורים").font(.he(19, .black)); Spacer(); if !a.isEmpty { He(a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים").font(.he(14)).foregroundStyle(Ink.mute) } }
            if a.isEmpty { Spacer(); He("אין שיעורים קרובים").font(.he(17, .medium)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity); Spacer() }
            ForEach(a.prefix(rows)) { l in
                HStack(spacing: 10) {
                    Mark(l: l, size: 30)
                    He(l.name).font(.he(17, .bold)).lineLimit(1)
                    Spacer()
                    He("\(Day.range(l.start, l.end))").font(.he(15)).foregroundStyle(l.start <= now ? Ink.green : Ink.mute)
                }.padding(.horizontal, 9).padding(.vertical, 5).background(Color(rgb: l.color).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if a.count > rows { He("ועוד \(a.count - rows)").font(.he(14)).foregroundStyle(Ink.mute) }
            Spacer(minLength: 0)
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Seven days at a glance: a circle for every lesson, in the colour of its student. The next one has a ring, and its hour is in the title.
struct WeekFace: View {
    let g: Glance, now: Date
    var body: some View {
        let week = g.week(now), all = week.flatMap(\.items), run = g.current(now), next = run ?? g.next(now)
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                He("השבוע שלי").font(.he(17, .black)).layoutPriority(1)
                if let next { He(hour(next, run != nil)).font(.he(15, .bold)).foregroundStyle(Ink.green) }
                Spacer(minLength: 0)
                He(total(all)).font(.he(13)).foregroundStyle(.white.opacity(0.75))
            }.lineLimit(1).minimumScaleFactor(0.75)
            HStack(spacing: 4) { ForEach(week, id: \.day) { d in
                if let u = URL(string: "uzanlessons://day/" + d.day) { Link(destination: u) { column(d.day, d.items, next?.id) } }
            } }
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    /// היום 17:30, מחר 16:00, א׳ 18:00
    private func hour(_ l: Glance.Item, _ running: Bool) -> String {
        if running { return "עד \(Day.time(l.end))" }
        let day = Day.key(l.start), n = Day.gap(Day.key(now), day)
        return "\(n == 0 ? "היום" : n == 1 ? "מחר" : n < 7 ? letter(day) : Day.short(day)) \(Day.time(l.start))"
    }
    private func total(_ a: [Glance.Item]) -> String {
        if a.isEmpty { return "אין שיעורים" }
        let m = a.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
        let h = m == 60 ? "שעה" : m == 120 ? "שעתיים" : "\(Money.plain((Double(m) / 6).rounded() / 10)) שעות"
        return "\(a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים") · \(h)"
    }
    private func letter(_ day: String) -> String { String(Day.names[Day.weekday(day)].prefix(1)) + "׳" }
    private func column(_ day: String, _ a: [Glance.Item], _ next: String?) -> some View {
        let today = day == Day.key(now)
        // The next lesson is never one of those that are hidden behind the number
        let from = a.count > 3 ? min(a.firstIndex { $0.end > now } ?? 0, a.count - 2) : 0
        let shown = a.count > 3 ? Array(a[from..<(from + 2)]) : a
        let box = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return VStack(spacing: 3) {
            He(today ? "היום" : letter(day)).font(.he(14, today ? .black : .bold)).foregroundStyle(today ? Ink.green : .white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8).frame(height: 17)
            ForEach(shown) { l in
                Clay(letter: String(l.name.prefix(1)), tone: 0, size: 22, rgb: l.tint ?? l.color)
                    .overlay { if l.id == next { Circle().stroke(Ink.green, lineWidth: 1.6).padding(-2) } }
                    .opacity(l.end <= now ? 0.4 : 1)
            }
            if a.count > shown.count { He("+\(a.count - shown.count)").font(.he(13, .black)).frame(width: 22, height: 22).background(Color.white.opacity(0.3), in: Circle()) }
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.white.opacity(today ? 0.12 : 0.05), in: box)
        .overlay { if today { box.strokeBorder(Ink.green.opacity(0.6), lineWidth: 1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Day.full(day)), \(a.isEmpty ? "פנוי" : a.map { "\($0.name) \(Day.time($0.start))" }.joined(separator: ", "))")
    }
}

/// The night of the app, with a touch of turquoise in the lower corner
struct WidgetNight: View {
    var body: some View {
        Ink.night.overlay { RadialGradient(colors: [Color(rgb: 0x12CDB6).opacity(0.38), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 190) }
    }
}

struct Clay: View {
    let letter: String, tone: Int, size: CGFloat
    /// In the widgets, which know only the colour itself
    var rgb: UInt32? = nil
    var body: some View {
        let c = Color(rgb: rgb ?? Ink.tones[abs(tone) % Ink.tones.count])
        He(letter).font(.he(size * 0.46 / Face.scale, .black)).foregroundStyle(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            .frame(width: size, height: size)
            .background {
                Circle().fill(c.gradient.shadow(.inner(color: .black.opacity(0.32), radius: size * 0.09, y: -size * 0.06)).shadow(.inner(color: .white.opacity(0.55), radius: size * 0.05, y: size * 0.045)))
                    .shadow(color: c.opacity(0.35), radius: size * 0.1, y: size * 0.06)
            }.accessibilityHidden(true)
    }
}

struct Mark: View {
    let l: Glance.Item, size: CGFloat
    var body: some View {
        PlaceArt(zoom: l.zoom, size: size * 0.8).frame(width: size, height: size)
            .background(Color(rgb: l.color).opacity(0.28), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
