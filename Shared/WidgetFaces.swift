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

/// Seven days at a glance: a circle for every lesson, in the colour of its student
struct WeekFace: View {
    let g: Glance, now: Date
    var body: some View {
        let week = g.week(now), n = week.reduce(0) { $0 + $1.items.count }
        VStack(spacing: 7) {
            HStack { He("השבוע שלי").font(.he(17, .black)); Spacer(); He(n == 0 ? "אין שיעורים" : n == 1 ? "שיעור אחד" : "\(n) שיעורים").font(.he(14)).foregroundStyle(Ink.mute) }
            HStack(spacing: 4) { ForEach(week, id: \.day) { d in
                if let u = URL(string: "uzanlessons://day/" + d.day) { Link(destination: u) { column(d.day, d.items) } }
            } }
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func column(_ day: String, _ a: [Glance.Item]) -> some View {
        let today = day == Day.key(now), shown = a.count > 3 ? 2 : a.count
        return VStack(spacing: 3) {
            He(today ? "היום" : String(Day.names[Day.weekday(day)].prefix(1)) + "׳").font(.he(12, today ? .black : .medium)).foregroundStyle(today ? Ink.text : Ink.mute).lineLimit(1).minimumScaleFactor(0.8)
            ForEach(a.prefix(shown)) { dot($0) }
            if a.count > shown { He("+\(a.count - shown)").font(.he(12, .bold)).frame(width: 22, height: 22).background(Color.white.opacity(0.14), in: Circle()) }
            if a.isEmpty { Circle().strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.2, dash: [2.5, 3])).frame(width: 22, height: 22) }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(today ? 0.13 : 0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Day.full(day)), \(a.isEmpty ? "פנוי" : a.map { "\($0.name) \(Day.time($0.start))" }.joined(separator: ", "))")
    }
    private func dot(_ l: Glance.Item) -> some View {
        let c = Color(rgb: l.tint ?? l.color)
        return He(String(l.name.prefix(1))).font(.he(12, .bold)).foregroundStyle(.white).frame(width: 22, height: 22)
            .background(LinearGradient(colors: [c, c.opacity(0.75)], startPoint: .top, endPoint: .bottom), in: Circle())
            .opacity(l.end <= now ? 0.4 : 1)
    }
}

struct Mark: View {
    let l: Glance.Item, size: CGFloat
    var body: some View {
        PlaceArt(zoom: l.zoom, size: size * 0.8).frame(width: size, height: size)
            .background(Color(rgb: l.color).opacity(0.28), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
