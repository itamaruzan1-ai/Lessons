import SwiftUI

/// The sky of the home screen, still, by the hour. Prepared pictures, because a widget is allowed very little memory.
struct WidgetSky: View {
    let now: Date, wide: Bool
    static let turns: [Double] = [5, 8, 17, 19.5]
    var body: some View {
        let c = Calendar.current.dateComponents([.hour, .minute], from: now), h = Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
        let part = h < 5 || h >= 19.5 ? "Night" : h < 8 ? "Morning" : h < 17 ? "Day" : "Evening"
        Color(rgb: 0x120B66).overlay { Image("W\(part)\(wide ? "Wide" : "Small")").resizable().scaledToFill() }.clipped().accessibilityHidden(true)
    }
}

/// Under half a day the system itself counts, and beyond that the day is enough
private func isNear(_ l: Glance.Item, _ now: Date) -> Bool { l.start.timeIntervalSince(now) < 12 * 3600 }
private func far(_ l: Glance.Item, _ now: Date) -> String {
    let n = Day.gap(Day.key(now), Day.key(l.start))
    return n <= 1 ? "מחר" : n == 2 ? "בעוד יומיים" : "בעוד \(n) ימים"
}
struct WidgetTimer: View {
    let l: Glance.Item, now: Date
    var body: some View {
        let to = l.start <= now ? l.end : l.start
        Text(timerInterval: min(now, to)...to, countsDown: true).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// The next lesson. What the home screen widgets draw are plain views, so they can be checked outside a widget too.
struct NextFace: View {
    let g: Glance, now: Date, wide: Bool
    var body: some View {
        let run = g.current(now), l = run ?? g.next(now)
        Group {
            if let l {
                if wide {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) { words(l, run != nil); Spacer(minLength: 0); if g.unpaid > 0 { waiting } }
                        Spacer(minLength: 0)
                        clock(l, run != nil)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        words(l, run != nil)
                        Spacer(minLength: 0)
                        HStack(alignment: .bottom, spacing: 4) {
                            count(l, run != nil, 27)
                            Spacer(minLength: 0)
                            if g.unpaid > 0 { waiting }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading) { Spacer(); He("אין שיעורים קרובים").font(.he(20, .black)); if g.unpaid > 0 { waiting } }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.foregroundStyle(.white).shadow(color: Color(rgb: 0x0B0750).opacity(0.45), radius: 3, y: 1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    @ViewBuilder private func words(_ l: Glance.Item, _ running: Bool) -> some View {
        let day = Day.key(l.start)
        He(running ? "מתקיים עכשיו" : "השיעור הבא").font(.he(wide ? 14 : 13, .medium)).foregroundStyle(.white.opacity(0.92))
        He(l.name).font(.he(wide ? 28 : 23, .black)).lineLimit(1).minimumScaleFactor(0.6)
        HStack(spacing: 5) {
            He((day == Day.key(now) ? "" : Day.near(day, now: now) + " ") + Day.range(l.start, l.end)).font(.he(wide ? 16 : 14, .bold)).lineLimit(1).minimumScaleFactor(0.65)
            PlaceArt(zoom: l.zoom, size: wide ? 26 : 20).accessibilityHidden(false).accessibilityLabel(l.zoom ? "זום" : "בבית")
        }
    }
    @ViewBuilder private func count(_ l: Glance.Item, _ running: Bool, _ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: -2) {
            if running || isNear(l, now) {
                He(running ? "נותרו לסיום" : "מתחיל בעוד").font(.he(12, .medium)).foregroundStyle(.white.opacity(0.92))
                WidgetTimer(l: l, now: now).font(.he(size, .black)).multilineTextAlignment(.leading)
            } else { He(far(l, now)).font(.he(size * 0.8, .black)).lineLimit(1).minimumScaleFactor(0.6) }
        }
    }
    /// The wallet and how many lessons wait for payment
    private var waiting: some View {
        HStack(spacing: 4) { Image("WalletS").resizable().scaledToFit().frame(width: 25, height: 24); He("\(g.unpaid)").font(.he(15, .black)) }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(g.unpaid) שיעורים ממתינים לתשלום")
    }
    /// As on the home screen: a ring in the last hour, orange in its last ten minutes, and the stopwatch during a lesson. The system moves them.
    @ViewBuilder private func clock(_ l: Glance.Item, _ running: Bool) -> some View {
        let left = l.start.timeIntervalSince(now)
        if running {
            LiveStopwatch(start: l.start, end: l.end, phase: .running, size: 122, time: true)
        } else if left <= 3600 {
            let tone = left <= 600 ? Color(rgb: 0xFF8A3D) : Color(rgb: 0x26DCCD)
            ZStack {
                Circle().fill(Color(rgb: 0x07063A).opacity(0.62))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                ProgressView(timerInterval: l.start.addingTimeInterval(-3600)...l.start, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.circular).tint(tone).padding(7)
                VStack(spacing: -2) {
                    He("מתחיל בעוד").font(.he(11, .medium))
                    WidgetTimer(l: l, now: now).font(.he(25, .black)).multilineTextAlignment(.center)
                }.padding(.horizontal, 17)
            }.frame(width: 114, height: 114)
        } else {
            count(l, false, 33).padding(.horizontal, 13).padding(.vertical, 8).frame(maxWidth: 142)
                .background(Color(rgb: 0x07063A).opacity(0.55), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 1))
        }
    }
}

/// On the lock screen the system gives one colour, so size does all the work
struct LockFace: View {
    let g: Glance, now: Date, round: Bool
    var body: some View {
        let run = g.current(now), l = run ?? g.next(now)
        if round { circle(l, run != nil) } else { lines(l, run != nil) }
    }
    @ViewBuilder private func lines(_ l: Glance.Item?, _ running: Bool) -> some View {
        VStack(alignment: .leading, spacing: -3) {
            if let l {
                HStack(spacing: 5) { He(l.name).font(.he(15, .black)); He(running ? "עד \(Day.time(l.end))" : Day.time(l.start)).font(.he(15, .medium)); Image(systemName: l.zoom ? "video.fill" : "house.fill").font(.system(size: 11)) }.lineLimit(1).minimumScaleFactor(0.7)
                if running || isNear(l, now) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        He(running ? "נותרו" : "בעוד").font(.he(16, .bold))
                        WidgetTimer(l: l, now: now).font(.he(35, .black)).multilineTextAlignment(.leading)
                    }
                } else { He(far(l, now)).font(.he(28, .black)).lineLimit(1).minimumScaleFactor(0.6) }
            } else { He("אין שיעורים קרובים").font(.he(16, .bold)) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func circle(_ l: Glance.Item?, _ running: Bool) -> some View {
        if let l, running || l.start.timeIntervalSince(now) <= 3600 {
            ProgressView(timerInterval: running ? l.start...max(l.end, l.start) : l.start.addingTimeInterval(-3600)...l.start, countsDown: true, label: { EmptyView() }, currentValueLabel: {
                VStack(spacing: -3) { He(running ? "נותרו" : "בעוד").font(.he(9, .bold)); WidgetTimer(l: l, now: now).font(.he(15, .black)).multilineTextAlignment(.center) }
            }).progressViewStyle(.circular)
        } else if let l {
            VStack(spacing: -2) { Image(systemName: l.zoom ? "video.fill" : "house.fill").font(.system(size: 13)); He(Day.time(l.start)).font(.he(17, .black)).minimumScaleFactor(0.7); if Day.key(l.start) != Day.key(now) { He(Day.gap(Day.key(now), Day.key(l.start)) == 1 ? "מחר" : Day.short(Day.key(l.start))).font(.he(9, .bold)) } }
        } else { Image(systemName: "calendar") }
    }
}

/// All the lessons of the day, or of the next day that has any
struct DayFace: View {
    let g: Glance, now: Date, big: Bool
    var body: some View {
        let first = g.items.first { $0.end > now }.map { Day.key($0.start) }
        let a = g.items.filter { Day.key($0.start) == first }, rows = big ? 5 : 2
        // Those that ended give up their place first
        let from = max(0, min(a.firstIndex { $0.end > now } ?? 0, a.count - rows)), shown = Array(a.dropFirst(from).prefix(rows)), more = a.count - from - shown.count
        let next = a.first { $0.end > now }?.id
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                He(first.map { $0 == Day.key(now) ? "היום" : "\(Day.near($0, now: now)) \(Day.short($0))" } ?? "השיעורים").font(.he(19, .black)); Spacer()
                if !a.isEmpty { He((a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים") + (more > 0 ? ", עוד \(more) בהמשך" : "")).font(.he(14, .medium)).foregroundStyle(.white.opacity(0.8)) }
            }.lineLimit(1)
            if a.isEmpty { Spacer(); He("אין שיעורים קרובים").font(.he(17, .medium)).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: .infinity); Spacer() }
            ForEach(shown) { row($0, $0.id == next) }
            if big, let end = a.map(\.end).max() {
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    fact("clock.fill", "שעות הוראה", hoursText(a.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }))
                    fact("flag.checkered", "סיום היום", Day.time(end))
                }
            }
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func row(_ l: Glance.Item, _ next: Bool) -> some View {
        let over = l.end <= now, box = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return HStack(spacing: 10) {
            Mark(l: l, size: 30)
            He(l.name).font(.he(17, .bold)).lineLimit(1)
            if over { Image(systemName: "checkmark").font(.system(size: 12, weight: .black)).foregroundStyle(Ink.green).accessibilityLabel("הסתיים") }
            Spacer(minLength: 4)
            He(Day.range(l.start, l.end)).font(.he(17, .bold)).monospacedDigit().foregroundStyle(l.start <= now && !over ? Ink.green : .white).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 38, maxHeight: big ? 50 : 42)
        .background(Color(rgb: l.color).opacity(0.24), in: box)
        .overlay { if next { box.strokeBorder(Ink.green.opacity(0.7), lineWidth: 1) } }
        .opacity(over ? 0.55 : 1)
    }
    private func fact(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(Ink.green)
            VStack(alignment: .leading, spacing: -2) { He(title).font(.he(12, .medium)).foregroundStyle(.white.opacity(0.8)); He(value).font(.he(16, .black)) }
            Spacer(minLength: 0)
        }.lineLimit(1).padding(.horizontal, 11).frame(maxWidth: .infinity, minHeight: 44).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

/// שעה, שעתיים, 12.5 שע׳
private func hoursText(_ m: Int) -> String { m == 60 ? "שעה" : m == 120 ? "שעתיים" : "\(Money.plain((Double(m) / 6).rounded() / 10)) שע׳" }

/// Seven days at a glance: a circle for every lesson, in the colour of its student. The next one has a ring, and its hour is in the title.
struct WeekFace: View {
    let g: Glance, now: Date
    var body: some View {
        let week = g.week(now), all = week.flatMap(\.items), run = g.current(now), next = run ?? g.next(now)
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                He("השבוע שלי").font(.he(17, .black)).layoutPriority(1)
                if let next { He(hour(next, run != nil)).font(.he(14, .bold)).foregroundStyle(Ink.green) }
                Spacer(minLength: 0)
                He(total(all)).font(.he(12)).foregroundStyle(.white.opacity(0.75))
            }.lineLimit(1).minimumScaleFactor(0.75)
            HStack(spacing: 4) { ForEach(week, id: \.day) { d in
                if let u = URL(string: "uzanlessons://day/" + d.day) { Link(destination: u) { column(d.day, d.items, next?.id) } }
            } }
        }.foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    /// הבא ב־17:30, מחר ב־16:00, א׳ ב־18:00
    private func hour(_ l: Glance.Item, _ running: Bool) -> String {
        if running { return "עד \(Day.time(l.end))" }
        let day = Day.key(l.start), n = Day.gap(Day.key(now), day)
        return "\(n == 0 ? "הבא" : n == 1 ? "מחר" : n < 7 ? letter(day) : Day.short(day)) ב־\(Day.time(l.start))"
    }
    private func total(_ a: [Glance.Item]) -> String {
        if a.isEmpty { return "אין שיעורים" }
        let m = a.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
        let h = hoursText(m)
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
                    .overlay { if l.id == next { Circle().stroke(Ink.green, lineWidth: 1.1).padding(-1.8) } }
                    .opacity(l.end <= now ? 0.62 : 1)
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
        LinearGradient(colors: [Color(rgb: 0x20188C), Color(rgb: 0x0C084A)], startPoint: .topLeading, endPoint: .bottomTrailing).overlay { RadialGradient(colors: [Color(rgb: 0x12CDB6).opacity(0.32), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 190) }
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
