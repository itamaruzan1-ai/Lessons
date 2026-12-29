import SwiftUI

/// What the home screen widgets draw. Plain views, so they can be checked outside a widget too.
struct NextFace: View {
    let g: Glance, now: Date, wide: Bool
    var body: some View {
        let run = g.current(now), l = run ?? g.next(now)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(run != nil ? "עכשיו" : "השיעור הבא").font(.he(14, .bold)).foregroundStyle(run != nil ? Ink.green : Ink.accent)
                Spacer(minLength: 0)
                if g.unpaid > 0 { HStack(spacing: 2) { Image(systemName: "shekelsign.circle.fill"); Text("\(g.unpaid)") }.font(.he(13, .bold)).foregroundStyle(Ink.red) }
            }
            if let l {
                Spacer(minLength: 0)
                HStack(spacing: 9) {
                    if wide { Mark(l: l, size: 44) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(l.name).font(.he(wide ? 25 : 23, .black)).lineLimit(1).minimumScaleFactor(0.6)
                        Text("\(Day.near(Day.key(l.start), now: now)) \(Day.time(l.start))–\(Day.time(l.end))").font(.he(14)).foregroundStyle(Ink.mute).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if wide { Spacer(); count(l, run != nil) }
                }
                Spacer(minLength: 0)
                if !wide { count(l, run != nil) }
            } else {
                Spacer(); Text("אין שיעורים קרובים").font(.he(18, .bold)); Spacer()
            }
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    @ViewBuilder private func count(_ l: Glance.Item, _ running: Bool) -> some View {
        let to = running ? l.end : l.start
        if to.timeIntervalSince(now) < 12 * 3600 {
            HStack(spacing: 5) {
                Image(systemName: "timer").font(.system(size: 13, weight: .bold))
                Text(timerInterval: now...max(to, now), countsDown: true).monospacedDigit().lineLimit(1).multilineTextAlignment(.leading)
            }.font(.he(18, .bold)).foregroundStyle(running ? Ink.green : Ink.orange).frame(maxWidth: wide ? 104 : .infinity, alignment: .leading)
        } else {
            let n = Day.gap(Day.key(now), Day.key(l.start))
            Text(n <= 1 ? "מחר" : "בעוד \(n) ימים").font(.he(16, .bold)).foregroundStyle(Ink.orange)
        }
    }
}

struct DayFace: View {
    let g: Glance, now: Date, rows: Int
    var body: some View {
        let left = g.items.filter { $0.end > now }, first = left.first.map { Day.key($0.start) }
        let a = left.filter { Day.key($0.start) == first }
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(first.map { Day.near($0, now: now) == "היום" ? "היום" : "\(Day.near($0, now: now)) \(Day.short($0))" } ?? "השיעורים").font(.he(19, .black)); Spacer(); if !a.isEmpty { Text(a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים").font(.he(14)).foregroundStyle(Ink.mute) } }
            if a.isEmpty { Spacer(); Text("אין שיעורים קרובים").font(.he(17, .medium)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity); Spacer() }
            ForEach(a.prefix(rows)) { l in
                HStack(spacing: 10) {
                    Mark(l: l, size: 30)
                    Text(l.name).font(.he(17, .bold)).lineLimit(1)
                    Spacer()
                    Text("\(Day.time(l.start))–\(Day.time(l.end))").font(.he(15)).foregroundStyle(l.start <= now ? Ink.green : Ink.mute)
                }.padding(.horizontal, 9).padding(.vertical, 5).background(Color(rgb: l.color).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if a.count > rows { Text("ועוד \(a.count - rows)").font(.he(14)).foregroundStyle(Ink.mute) }
            Spacer(minLength: 0)
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct Mark: View {
    let l: Glance.Item, size: CGFloat
    var body: some View {
        Image(systemName: l.zoom ? "video.fill" : "house.fill").font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Color(rgb: l.color).gradient, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
