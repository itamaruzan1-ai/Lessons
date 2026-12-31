import AppIntents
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

/// What there is to say right now. A lesson begins and ends by the clock, and nothing has to be confirmed.
enum Moment {
    case running(Glance.Item), over(Glance.Item), next(Glance.Item), done(Int, Glance.Item?), empty

    init(_ g: Glance, _ now: Date) {
        let next = g.next(now), today = Day.key(now)
        if let l = g.current(now) { self = .running(l); return }
        // For ten minutes after the end, unless another one follows right away
        if let l = g.items.last(where: { $0.end <= now }), now.timeIntervalSince(l.end) < Self.after, (next?.start.timeIntervalSince(l.end) ?? .infinity) > 900 { self = .over(l); return }
        let count = g.items.filter { Day.key($0.start) == today }.count
        if count > 0, next.map({ Day.key($0.start) != today }) ?? true { self = .done(count, next); return }
        self = next.map { .next($0) } ?? .empty
    }
    static let after: Double = 600
    /// The lesson that a tap opens
    var lesson: Glance.Item? {
        switch self { case .running(let l), .over(let l), .next(let l): l; case .done(_, let l): l; case .empty: nil }
    }
}

/// מחר ב־16:00, א׳ ב־18:00
private func whenText(_ l: Glance.Item, _ now: Date) -> String {
    let day = Day.key(l.start), n = Day.gap(Day.key(now), day)
    let name = n == 0 ? "היום" : n == 1 ? "מחר" : n < 7 ? "יום " + String(Day.names[Day.weekday(day)].prefix(1)) + "׳" : Day.short(day)
    return "\(name) ב־\(Day.time(l.start))"
}
struct WidgetTimer: View {
    let l: Glance.Item, now: Date
    var body: some View {
        let to = l.start <= now ? l.end : l.start
        // Seconds only in the last hour. Before it the system writes hours and minutes by itself.
        if to.timeIntervalSince(now) > 3600 && l.start > now { Text(to, style: .relative).minimumScaleFactor(0.4) }
        else { Text(timerInterval: min(now, to)...to, countsDown: true).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5) }
    }
}

/// The next lesson. What the home screen widgets draw are plain views, so they can be checked outside a widget too.
struct NextFace: View {
    let g: Glance, now: Date, wide: Bool
    var body: some View {
        Group {
            switch Moment(g, now) {
            case .running(let l): lesson(l, true)
            case .next(let l): lesson(l, false)
            case .over(let l): over(l)
            case .done(let n, let l): done(n, l)
            case .empty:
                VStack(alignment: .leading) { Spacer(); He("אין שיעורים קרובים").font(.he(20, .black)); if g.unpaid > 0 { waiting } }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.foregroundStyle(.white).shadow(color: Color(rgb: 0x0B0750).opacity(0.45), radius: 3, y: 1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder private func lesson(_ l: Glance.Item, _ running: Bool) -> some View {
        // Another one on the same day, right after or later
        let then = g.items.first { $0.start >= l.end && Day.key($0.start) == Day.key(l.start) }
        let close = then.map { $0.start.timeIntervalSince(l.end) <= 900 } ?? false
        let head = !running ? "השיעור הבא" : (l.plan.map { l.end > $0 } ?? false) ? "הוארך עד \(Day.time(l.end))" : "מתקיים עכשיו"
        if wide {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    words(l, head)
                    Spacer(minLength: 0)
                    HStack(spacing: 9) {
                        // What comes right after matters more than the wallet
                        if g.unpaid > 0 && !(running && then != nil) { waiting }
                        if running, let then { He("אחריו \(then.name) ב־\(Day.time(then.start))").font(.he(14, .bold)).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                }
                Spacer(minLength: 0)
                clock(l, running)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                words(l, head)
                split
                HStack(alignment: .bottom, spacing: 4) {
                    VStack(alignment: .leading, spacing: -2) {
                        if running || today(l) {
                            He(running ? "נותרו לסיום" : "מתחיל בעוד").font(.he(12, .medium)).foregroundStyle(.white.opacity(0.92))
                            WidgetTimer(l: l, now: now).font(.he(!running && l.start.timeIntervalSince(now) > 3600 ? 17 : 27, .black)).multilineTextAlignment(.leading)
                        } else { He(whenText(l, now)).font(.he(18, .black)).lineLimit(1).minimumScaleFactor(0.6) }
                    }
                    Spacer(minLength: 0)
                    if running && close, let then {
                        VStack(alignment: .trailing, spacing: -2) { He("אחריו").font(.he(11, .medium)).foregroundStyle(.white.opacity(0.92)); He(then.name).font(.he(13, .black)) }.lineLimit(1).minimumScaleFactor(0.6)
                    } else if g.unpaid > 0 { waiting }
                }
            }
        }
    }
    private func today(_ l: Glance.Item) -> Bool { Day.key(l.start) == Day.key(now) }
    /// Between what the lesson is and the countdown
    private var split: some View {
        VStack(spacing: 0) { Spacer(minLength: 3); Capsule().fill(.white.opacity(0.24)).frame(height: 1); Spacer(minLength: 3) }
    }
    @ViewBuilder private func words(_ l: Glance.Item, _ head: String) -> some View {
        He(head).font(.he(wide ? 14 : 13, .medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.7)
        He(l.name).font(.he(wide ? 28 : 23, .black)).lineLimit(1).minimumScaleFactor(0.6)
        HStack(spacing: 5) {
            He((today(l) ? "" : Day.near(Day.key(l.start), now: now) + " ") + Day.range(l.start, l.end)).font(.he(wide ? 16 : 14, .bold)).lineLimit(1).minimumScaleFactor(0.65)
            PlaceArt(zoom: l.zoom, size: wide ? 26 : 20).accessibilityHidden(false).accessibilityLabel(l.zoom ? "זום" : "בבית")
        }
    }
    /// The time that was planned has passed. If they go on, one tap counts again.
    @ViewBuilder private func over(_ l: Glance.Item) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                He("הסתיים ב־\(Day.time(l.end))").font(.he(wide ? 14 : 13, .medium)).foregroundStyle(.white.opacity(0.92))
                He(l.name).font(.he(wide ? 28 : 23, .black)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                He("ממשיכים?").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.92))
                more(l)
            }
            if wide { Spacer(minLength: 0); LiveStopwatch(start: l.start, end: l.end, phase: .over, size: 140, time: true).padding(.vertical, -7) }
        }
    }
    @ViewBuilder private func more(_ l: Glance.Item) -> some View {
        let face = He("עוד 15 דק׳").font(.he(15, .bold)).foregroundStyle(Color(rgb: 0x07353A)).padding(.horizontal, 15).frame(minHeight: 34).background(.white, in: Capsule())
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        Button(intent: LiveTimeIntent(l.id, "more")) { face }.buttonStyle(.plain)
        #else
        face
        #endif
    }
    @ViewBuilder private func done(_ n: Int, _ l: Glance.Item?) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                // In two lines in the small one, so that the sun or the moon stays in view
                He(wide ? "סיימת להיום" : "סיימת\nלהיום").font(.he(wide ? 25 : 20, .black)).lineSpacing(-5).lineLimit(wide ? 1 : 2).minimumScaleFactor(0.6)
                HStack(spacing: 9) { He(n == 1 ? "שיעור אחד" : "\(n) שיעורים").font(.he(14, .medium)).foregroundStyle(.white.opacity(0.92)); if wide && g.unpaid > 0 { waiting } }
                if wide { Spacer(minLength: 0) } else { split }
                HStack(spacing: 4) {
                    if let l { He("הבא: \(l.name)").font(.he(wide ? 16 : 14, .bold)).lineLimit(1).minimumScaleFactor(0.7) }
                    if !wide { Spacer(minLength: 0); if g.unpaid > 0 { waiting } }
                }
                if let l { HStack(spacing: 5) { He(whenText(l, now)).font(.he(wide ? 16 : 14, .bold)).lineLimit(1).minimumScaleFactor(0.7); PlaceArt(zoom: l.zoom, size: 20) } }
            }
            if wide { Spacer(minLength: 0); LiveStopwatch(start: now, end: now, phase: .over, size: 122, time: true) }
        }
    }
    /// The wallet and how many lessons wait for payment
    private var waiting: some View {
        HStack(spacing: 3) { Image("WalletS").resizable().scaledToFit().frame(width: wide ? 24 : 19, height: wide ? 23 : 18); He("\(g.unpaid)").font(.he(wide ? 15 : 13, .black)) }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(g.unpaid) שיעורים ממתינים לתשלום")
    }
    /// As on the home screen: the ring is whole until the last hour, empties through it, turns golden for its last ten minutes,
    /// and gives way to the stopwatch during a lesson. The system moves them.
    @ViewBuilder private func clock(_ l: Glance.Item, _ running: Bool) -> some View {
        let left = l.start.timeIntervalSince(now)
        if running {
            LiveStopwatch(start: l.start, end: l.end, phase: .running, size: 140, time: true, digits: 0.175).padding(.vertical, -7)
        } else {
            let tone = left <= 600 ? Ink.gold : Color(rgb: 0x26DCCD)
            ZStack {
                Circle().fill(Color(rgb: 0x07063A).opacity(0.62))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                if left <= 3600 {
                    ProgressView(timerInterval: l.start.addingTimeInterval(-3600)...l.start, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .progressViewStyle(.circular).tint(tone).padding(7)
                } else {
                    ProgressView(value: 1).progressViewStyle(.circular).tint(tone.opacity(0.75)).padding(7)
                }
                VStack(spacing: -1) {
                    if today(l) {
                        He("מתחיל בעוד").font(.he(11, .medium))
                        WidgetTimer(l: l, now: now).font(.he(left <= 3600 ? 25 : 16, .black)).multilineTextAlignment(.center).lineLimit(left <= 3600 ? 1 : 2)
                    } else {
                        let n = Day.gap(Day.key(now), Day.key(l.start))
                        He(n == 1 ? "מחר" : n == 2 ? "בעוד יומיים" : "בעוד \(n) ימים").font(.he(n == 1 ? 24 : 15, .black)).lineLimit(1).minimumScaleFactor(0.6)
                        He("ב־\(Day.time(l.start))").font(.he(15, .bold))
                    }
                }.padding(.horizontal, 18)
            }.frame(width: 118, height: 118)
        }
    }
}

/// On the lock screen the system gives one colour, so size does all the work. The long one and the round one are two to choose from.
struct LockFace: View {
    let g: Glance, now: Date, round: Bool
    var body: some View { if round { circle } else { lines } }

    private var lines: some View {
        VStack(alignment: .leading, spacing: -2) {
            switch Moment(g, now) {
            case .running(let l): title(l); big("נותרו\nלסיום", l)
            case .next(let l):
                title(l)
                if Day.key(l.start) == Day.key(now) { big("מתחיל\nבעוד", l) } else { He(whenText(l, now)).font(.he(25, .black)).lineLimit(1).minimumScaleFactor(0.6) }
            case .over(let l): title(l); He("הסתיים").font(.he(27, .black))
            case .done(_, let l):
                He("סיימת להיום").font(.he(23, .black)).lineLimit(1).minimumScaleFactor(0.7)
                if let l { He("הבא: \(l.name), \(whenText(l, now))").font(.he(14, .medium)).lineLimit(1).minimumScaleFactor(0.7) }
            case .empty: He("אין שיעורים קרובים").font(.he(16, .bold))
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func title(_ l: Glance.Item) -> some View {
        HStack(spacing: 5) { He(l.name).font(.he(15, .black)); He(Day.range(l.start, l.end)).font(.he(14, .medium)); Image(systemName: l.zoom ? "video.fill" : "house.fill").font(.system(size: 11)) }.lineLimit(1).minimumScaleFactor(0.65)
    }
    private func big(_ label: String, _ l: Glance.Item) -> some View {
        HStack(spacing: 6) {
            He(label).font(.he(12, .bold)).lineSpacing(-3).fixedSize()
            WidgetTimer(l: l, now: now).font(.he(l.start.timeIntervalSince(now) > 3600 ? 19 : 35, .black)).multilineTextAlignment(.leading).lineLimit(1)
        }
    }
    @ViewBuilder private var circle: some View {
        switch Moment(g, now) {
        case .running(let l): ring(l, l.start...max(l.end, l.start), "נותרו")
        case .next(let l) where l.start.timeIntervalSince(now) <= 3600: ring(l, l.start.addingTimeInterval(-3600)...l.start, "בעוד")
        case .next(let l): hour(l)
        case .done(_, let l?): hour(l)
        case .over, .done: Image(systemName: "checkmark").font(.system(size: 24, weight: .black))
        case .empty: Image(systemName: "calendar")
        }
    }
    private func ring(_ l: Glance.Item, _ span: ClosedRange<Date>, _ label: String) -> some View {
        ProgressView(timerInterval: span, countsDown: true, label: { EmptyView() }, currentValueLabel: {
            VStack(spacing: -3) { He(label).font(.he(9, .bold)); WidgetTimer(l: l, now: now).font(.he(15, .black)).multilineTextAlignment(.center) }
        }).progressViewStyle(.circular)
    }
    private func hour(_ l: Glance.Item) -> some View {
        let day = Day.key(l.start), n = Day.gap(Day.key(now), day)
        return VStack(spacing: -2) {
            Image(systemName: l.zoom ? "video.fill" : "house.fill").font(.system(size: 13))
            He(Day.time(l.start)).font(.he(17, .black)).minimumScaleFactor(0.7)
            if n > 0 { He(n == 1 ? "מחר" : Day.short(day)).font(.he(9, .bold)) }
        }
    }
}

/// All the lessons of the day, or of the next day that has any
struct DayFace: View {
    let g: Glance, now: Date, big: Bool
    var body: some View {
        let first = g.items.first { $0.end > now }.map { Day.key($0.start) }
        let a = g.items.filter { Day.key($0.start) == first }, rows = big ? 5 : 2, left = a.filter { $0.end > now }.count
        // Those that ended give up their place first
        let from = max(0, min(a.firstIndex { $0.end > now } ?? 0, a.count - rows)), shown = Array(a.dropFirst(from).prefix(rows))
        let next = a.first { $0.end > now }?.id
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                He(first.map { $0 == Day.key(now) ? "היום" : "\(Day.near($0, now: now)) \(Day.short($0))" } ?? "השיעורים").font(.he(19, .black)); Spacer()
                if !a.isEmpty { He(left < a.count ? (left == 1 ? "נותר 1 מתוך \(a.count)" : "נותרו \(left) מתוך \(a.count)") : a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים").font(.he(14, .medium)).foregroundStyle(.white.opacity(0.8)) }
            }.lineLimit(1)
            if a.isEmpty { Spacer(); He("אין שיעורים קרובים").font(.he(17, .medium)).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: .infinity); Spacer() }
            ForEach(shown) { row($0, $0.id == next) }
            if big, let end = a.map(\.end).max() {
                if shown.count < 3 { Spacer(minLength: 0) }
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
        .padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 38, maxHeight: big ? 66 : 42)
        .background(Color(rgb: l.color).opacity(0.24), in: box)
        .overlay { if next { box.strokeBorder(Ink.green.opacity(0.7), lineWidth: 1) } }
        .opacity(over ? 0.74 : 1)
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
private func hoursText(_ m: Int, _ unit: String = "שעות") -> String { m == 60 ? "שעה" : m == 120 ? "שעתיים" : "\(Money.plain((Double(m) / 6).rounded() / 10)) \(unit)" }

/// Seven days at a glance: a circle for every lesson, in the colour of its student. The next one has a ring, and its hour is in the title.
struct WeekFace: View {
    let g: Glance, now: Date
    var body: some View {
        let week = g.week(now), all = week.flatMap(\.items), run = g.current(now), next = run ?? g.next(now)
        VStack(spacing: 5) {
            HStack(spacing: 7) {
                He("השבוע שלי").font(.he(17, .black)).layoutPriority(1)
                if let next { He(hour(next, run != nil)).font(.he(15, .black)).foregroundStyle(Ink.green) }
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) { He(total(all, "שעות")).fixedSize(); He(total(all, "שע׳")) }.font(.he(12)).foregroundStyle(.white.opacity(0.78))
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
    private func total(_ a: [Glance.Item], _ unit: String) -> String {
        if a.isEmpty { return "אין שיעורים" }
        let m = a.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
        let h = hoursText(m, unit)
        return "\(a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים") · \(h)"
    }
    private func letter(_ day: String) -> String { String(Day.names[Day.weekday(day)].prefix(1)) + "׳" }
    private func column(_ day: String, _ a: [Glance.Item], _ next: String?) -> some View {
        let today = day == Day.key(now)
        // The next lesson is never one of those that are hidden behind the number
        let from = a.count > 3 ? min(a.firstIndex { $0.end > now } ?? 0, a.count - 2) : 0
        let shown = a.count > 3 ? Array(a[from..<(from + 2)]) : a
        let box = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return VStack(spacing: 2.5) {
            VStack(spacing: -3) {
                He(today ? "היום" : letter(day)).font(.he(14, today ? .black : .bold)).foregroundStyle(today ? Ink.green : .white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8)
                He(String(Int(day.suffix(2)) ?? 0)).font(.he(10, .medium)).foregroundStyle(today ? Ink.green : .white.opacity(0.7))
            }.frame(height: 26)
            ForEach(shown) { l in
                Clay(letter: String(l.name.prefix(1)), tone: 0, size: 20.5, rgb: l.tint ?? l.color, letterSize: 0.6)
                    .overlay { if l.id == next { Circle().stroke(Ink.green, lineWidth: 1.3).padding(-1.8).shadow(color: Ink.green.opacity(0.9), radius: 3) } }
                    .opacity(l.end <= now ? 0.62 : 1)
            }
            if a.count > shown.count { He("+\(a.count - shown.count)").font(.he(12, .black)).frame(width: 20.5, height: 20.5).background(Color.white.opacity(0.3), in: Circle()) }
        }
        .padding(.vertical, 2).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
    var letterSize: CGFloat = 0.46
    var body: some View {
        let c = Color(rgb: rgb ?? Ink.tones[abs(tone) % Ink.tones.count])
        He(letter).font(.he(size * letterSize / Face.scale, .black)).foregroundStyle(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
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
