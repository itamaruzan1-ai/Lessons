import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @AppStorage("savedAt") private var savedAt = 0.0
    @AppStorage("firstUse") private var firstUse = 0.0
    @AppStorage("owner") private var owner = "איתמר"
    @AppStorage("wrapSkip") private var skip = ""

    private var greeting: String {
        let h = Day.cal.component(.hour, from: store.now)
        let g = h >= 5 && h < 12 ? "בוקר טוב" : h >= 12 && h < 17 ? "צהריים טובים" : h >= 17 && h < 22 ? "ערב טוב" : "לילה טוב"
        return owner.isEmpty ? g : "\(g), \(owner)"
    }

    @ViewBuilder private var luck: some View { 
        ForEach(store.luck.prefix(3)) { e in LuckCard(e: e, after: false).transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity)) }
        ForEach(store.asks.prefix(3)) { e in LuckCard(e: e, after: true).transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity)) }
    }
    private var next: Lesson? { store.doc.focus(store.now) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Head(title: greeting, wide: wide, hour: Double(Day.minutes(Day.time(store.now))) / 60)
                if wide {
                    HStack(alignment: .top, spacing: 22) {
                        VStack(spacing: 14) { Hero(l: next); luck; wrap; todayList; debt; again; WeekCard(); backup }.frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 10) { ahead }.frame(maxWidth: .infinity)
                    }
                } else { Hero(l: next); luck; wrap; todayList; tomorrow; debt; again; WeekCard().rise(6); backup }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 150)
        }.scrollIndicators(.hidden)
    }

    private func line(_ icon: String, _ tint: Color, _ text: String, _ side: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 11) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(tint).frame(width: 28)
                He(text).font(.he(16, .medium)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                He(side).font(.he(16, .bold)).foregroundStyle(tint)
                Image(systemName: "chevron.forward").font(.system(size: 12, weight: .bold)).foregroundStyle(Ink.mute)
            }.padding(.horizontal, 14).frame(minHeight: 54).panel(radius: 18).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }

    @ViewBuilder private var debt: some View {
        let a = store.unpaid
        if !a.isEmpty {
            let sum = a.reduce(0) { $0 + store.due($1) }
            Button { ui.go(.pay) } label: {
                HStack(spacing: 13) {
                    Image("wallet-waiting").resizable().scaledToFit().frame(width: 62, height: 58).shadow(color: .black.opacity(0.3), radius: 6, y: 4)
                    VStack(alignment: .leading, spacing: 0) {
                        He("ממתין לתשלום").font(.he(15)).foregroundStyle(Ink.mute)
                        He(a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים").font(.he(18, .bold)).foregroundStyle(Ink.text)
                    }
                    Spacer(minLength: 4)
                    if sum > 0 { He(Money.shekel(sum)).font(.he(27, .black)).foregroundStyle(Ink.coral).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()) }
                    Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
                }.padding(.horizontal, 14).padding(.vertical, 11).panel(Ink.coral, radius: 22).contentShape(Rectangle())
            }.buttonStyle(PressStyle()).rise(4)
        }
    }

    /// Lessons that are over and were never approved. They wait here, also after the next one began, until he answers or puts them aside.
    private var ended: [Lesson] {
        let out = Set(skip.split(separator: ",").map(String.init))
        return store.pending.filter { !out.contains($0.id) && $0.id != next?.id }
    }
    @ViewBuilder private var wrap: some View {
        ForEach(ended.prefix(3)) { l in WrapCard(l: l) { withAnimation(.snappy) { skip = (skip.split(separator: ",").map(String.init) + [l.id]).suffix(40).joined(separator: ",") } }.transition(.opacity) }
        if ended.count > 3 { He("ועוד \(ended.count - 3) ממתינים לאישור").font(.he(14, .medium)).foregroundStyle(Ink.mute) }
    }

    /// Students of the last two weeks who have nothing planned
    @ViewBuilder private var again: some View {
        let from = Day.add(store.today, -14)
        let ahead = Set(store.doc.lessons.filter { !$0.cx && $0.finish > store.now }.map(\.sid))
        let a = store.ordered.reversed().filter { !$0.cx && $0.date >= from && !ahead.contains($0.sid) && store.doc.student($0.sid)?.ar == false }
            .reduce(into: [Lesson]()) { r, l in if !r.contains(where: { $0.sid == l.sid }) { r.append(l) } }
        if !a.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                He("לקבוע שוב?").font(.he(18, .bold))
                VStack(spacing: 0) {
                    ForEach(Array(a.prefix(3).enumerated()), id: \.element.id) { i, l in
                        if i > 0 { Rectangle().fill(Ink.line).frame(height: 1).padding(.leading, 70) }
                        HStack(spacing: 12) {
                            Avatar(id: l.sid, size: 44)
                            VStack(alignment: .leading, spacing: 0) { He(store.name(l)).font(.he(17, .bold)).lineLimit(1); He("יום \(Day.names[Day.weekday(l.date)]) ב-\(l.time)").font(.he(14)).foregroundStyle(Ink.mute) }
                            Spacer(minLength: 4)
                            Button { ui.sheet = .repeatLesson(l.id) } label: { He("קבע שיעור").font(.he(15, .bold)).padding(.horizontal, 15).frame(minHeight: 38).modifier(TealPill(radius: 19)).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel("קבע שיעור עם \(store.name(l))")
                        }.padding(.horizontal, 14).padding(.vertical, 9)
                    }
                }.panel(radius: 22)
            }.rise(5)
        }
    }

    /// There is no server, so a copy outside the app matters
    @ViewBuilder private var backup: some View {
        let t = store.now.timeIntervalSince1970, from = max(savedAt, firstUse)
        if !store.doc.lessons.isEmpty {
            if from > 0, t - from > 14 * 86400 { line("externaldrive.fill", Ink.orange, "לא נשמר גיבוי כבר \(Int((t - from) / 86400)) ימים", "גיבוי") { ui.sheet = .backup } }
            else { Color.clear.frame(height: 0).onAppear { if firstUse == 0 { firstUse = t } } }
        }
    }

    @ViewBuilder private var tomorrow: some View {
        let d = Day.add(store.today, 1), a = store.ordered.filter { $0.date == d && !$0.cx }
        if let f = a.first, f.id != next?.id || a.count > 1 {
            line("moon.stars.fill", Ink.accent, a.count == 1 ? "מחר שיעור אחד" : "מחר \(a.count) שיעורים", "מ-\(f.time)") { ui.day = d; ui.month = d; ui.go(.cal) }.rise(3)
        }
    }

    @ViewBuilder private var todayList: some View {
        // The next lesson is already in the big card. Finished and paid ones need nothing more.
        let a = store.ordered.filter { $0.date == store.today && $0.id != next?.id && !ended.contains($0) && !(store.status($0) == .paid && $0.finish <= store.now) }
        if !a.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                He("עוד היום").font(.he(18, .bold))
                ForEach(Array(a.enumerated()), id: \.element.id) { i, l in LessonRow(l: l).rise(i + 1).transition(.scale(scale: 0.94).combined(with: .opacity)) }
            }
        }
    }

    /// iPad only: there is room for the coming days beside today
    @ViewBuilder private var ahead: some View {
        let to = Day.add(store.today, 13), a = store.ordered.filter { $0.date > store.today && $0.date <= to }
        He("בשבועיים הקרובים").font(.he(22, .black))
        if a.isEmpty { He("אין שיעורים").font(.he(15)).foregroundStyle(Ink.mute) }
        ForEach(days(a), id: \.self) { d in
            DayTitle(day: d).padding(.top, 6)
            ForEach(a.filter { $0.date == d }) { l in LessonRow(l: l).rise(4) }
        }
    }
    private func days(_ a: [Lesson]) -> [String] { a.reduce(into: [String]()) { if $0.last != $1.date { $0.append($1.date) } } }
}

struct DayTitle: View {
    @EnvironmentObject var store: Store
    let day: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            He(Day.near(day, now: store.now)).font(.he(17, .bold))
            He(abs(Day.gap(store.today, day)) < 2 ? "יום \(Day.names[Day.weekday(day)]) \(Day.short(day))" : Day.short(day)).font(.he(14)).foregroundStyle(Ink.mute)
        }
    }
}

/// The sky of this hour, and one thing in it: the next lesson
struct Hero: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let l: Lesson?

    var body: some View {
        let c = Day.cal.dateComponents([.hour, .minute], from: store.now)
        VStack(alignment: .leading, spacing: 10) {
            He("יום \(Day.names[Day.weekday(store.today)]), \(Day.short(store.today))").font(.he(15, .medium)).foregroundStyle(.white.opacity(0.92)).padding(.trailing, 170)
            if let l { lesson(l) } else {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) { He("אין שיעורים קרובים").font(.he(26, .black)).fixedSize(horizontal: false, vertical: true); Button { ui.sheet = .new(store.today) } label: {
                        // The same plus as in the bar below, and it works from here too
                        HStack(spacing: 6) { He("לחיצה על"); PlusSign(size: 24); He("קובעת שיעור") }.font(.he(15)).lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(PressStyle()).accessibilityLabel("קביעת שיעור חדש") }
                    Spacer(minLength: 0)
                    Image("empty-today").resizable().scaledToFit().frame(width: 132).accessibilityHidden(true)
                }.padding(.top, 34)
            }
        }
        .foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background { Sky(hour: Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        // The shadow belongs to a plain shape behind, not to the moving sky
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(rgb: 0x120B66)).shadow(color: .black.opacity(0.28), radius: 14, y: 7))
        .rise(0)
    }

    @ViewBuilder private func lesson(_ l: Lesson) -> some View {
        let stage = store.doc.stage(l, store.now), running = stage != .before, today = l.date == store.today
        let s = store.doc.student(l.sid)
        Button { ui.sheet = .lesson(l.id) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    He(LessonActions.head(stage, l, store.now)).font(.he(15, .medium)).foregroundStyle(.white.opacity(0.92))
                    He(store.name(l)).font(.he(31, .black)).lineLimit(1).minimumScaleFactor(0.6)
                    if !today { He("\(Day.near(l.date, now: store.now)) \(Day.short(l.date))").font(.he(16, .medium)) }
                    HStack(spacing: 7) {
                        He(l.hours).font(.he(18, .bold))
                        PlaceArt(zoom: l.isZoom, size: 30, meet: !l.link.isEmpty)
                        He(!l.link.isEmpty ? "Google Meet" : l.isZoom ? "אונליין" : "בבית").font(.he(17, .medium))
                    }.lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                HeroClock(l: l)
            }.contentShape(Rectangle())
        }.buttonStyle(PressStyle()).padding(.top, running ? 12 : 16)
        LessonActions(l: l)
        if running, let n = store.doc.after(l) { LiveNext(text: "\(store.name(n)) ב־\(Day.time(n.start))", close: n.start.timeIntervalSince(l.finish) <= 900) }
        let online = OnlineRow.shown(l, stage, store.now)
        // With a meeting, the chat and the call are in its "more"
        if online && !l.link.isEmpty { OnlineRow(l: l, sky: true) } else {
            HStack(spacing: 9) {
                if let u = Phone.whatsapp(s?.anyPhone ?? "") { pill(s?.viaParent == true ? "וואטסאפ להורה" : "וואטסאפ", "whatsapp", u) }
                if let u = Phone.call(s?.anyPhone ?? "") { pill(s?.viaParent == true ? "חיוג להורה" : "חיוג", "phone.fill", u) }
            }
            // A meeting is one more tool, quiet below the usual two, and only from half an hour before a lesson online
            if online { OnlineRow(l: l, sky: true) }
        }
    }
    private func pill(_ t: String, _ icon: String, _ u: URL) -> some View {
        Link(destination: u) { HStack(spacing: 7) { Glyph(name: icon, size: 14); He(t) }.font(.he(15, .bold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44).background(.white.opacity(0.15), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.18))) }.buttonStyle(PressStyle())
    }
}

/// Even when the phone lay aside for the whole lesson, one tap says that it began and ended on time
struct WrapCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let l: Lesson
    let aside: () -> Void
    var body: some View {
        // Nothing was marked, only the beginning was, or everything is known and only the charge waits
        let blank = l.ts.isEmpty && l.te.isEmpty, open = !blank && l.te.isEmpty
        VStack(spacing: 11) {
            HStack(spacing: 12) {
                Avatar(id: l.sid, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    He("השיעור עם \(store.name(l)) ממתין לאישור").font(.he(17, .bold)).lineLimit(2)
                    He((l.date == store.today ? "" : Day.near(l.date, now: store.now) + " ") + l.hours + (blank ? " · התחיל והסתיים בזמן?" : open ? " · הסתיים בזמן?" : " · בפועל \(Day.span(l.taught))")).font(.he(14)).foregroundStyle(Ink.mute).lineLimit(2)
                }
                Spacer(minLength: 0)
                Button(action: aside) { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute).frame(width: 44, height: 44) }.buttonStyle(PressStyle()).accessibilityLabel("לא עכשיו")
            }
            HStack(spacing: 9) {
                if blank || open {
                    Button { yes() } label: { He("כן, בזמן").font(.he(16, .bold)).frame(maxWidth: .infinity, minHeight: 44).modifier(TealPill(radius: 14)) }.buttonStyle(PressStyle(quiet: true))
                    Button { ui.sheet = .wrap(l.id) } label: { He("לתקן שעות").font(.he(16, .bold)).foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 44).background(Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous)) }.buttonStyle(PressStyle())
                } else {
                    Button { ui.sheet = .wrap(l.id) } label: { He("אישור החיוב").font(.he(16, .bold)).frame(maxWidth: .infinity, minHeight: 44).modifier(TealPill(radius: 14)) }.buttonStyle(PressStyle())
                }
            }
        }.padding(14).panel(Ink.accent, radius: 22).rise(1)
    }
    private func yes() {
        let id = l.id
        withAnimation(.snappy) { store.approve(l, l.ex.isEmpty ? l.length : l.proposed) }
        Buzz.shared.play(.placed)
        if let x = store.doc.lesson(id), store.due(x) > 0 { store.say("אושר", Store.Act(title: "רישום תשלום") { ui.sheet = .pay(id) }) } else { store.say("אושר") }
    }
}

/// The same answers as on the lock screen: beginning, ending, and going on. In the big card at home, and in the page of the lesson.
struct LessonActions: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let l: Lesson
    /// How long before a lesson it may be started early
    var early: Double = 900
    /// After an answer that needs nothing more
    var done: () -> Void = {}
    /// A longer lesson that would run into the next one, until he confirms it
    @State private var ask: Int?
    /// He tapped "ממשיכים?" before the ten minutes passed
    @State private var go = false

    static func head(_ s: Stage, _ l: Lesson, _ now: Date) -> String {
        switch s { case .before: "השיעור הבא"; case .ask: "התחלתם?"; case .waiting: "עוד לא התחיל"; case .running: "מתקיים עכשיו"; case .grace: "הזמן המתוכנן הסתיים"; case .overtime, .ended: "ממשיכים?" }
    }
    static func shown(_ s: Stage, _ l: Lesson, _ now: Date, early: Double) -> Bool { s != .ended && (s != .before || l.date == Day.key(now) && l.start.timeIntervalSince(now) <= early) }

    var body: some View {
        let stage = store.doc.stage(l, store.now)
        if LessonActions.shown(stage, l, store.now, early: early) {
            VStack(spacing: 8) { if stage == .overtime || stage == .grace && go { choices } else { HStack(spacing: 8) { row(stage) } } }
                .confirmationDialog(ask.flatMap { store.doc.clashText(l, $0) } ?? "", isPresented: Binding(get: { ask != nil }, set: { if !$0 { ask = nil } }), titleVisibility: .visible) {
                    Button("להאריך בכל זאת") { if let n = ask { change(.extend(n)) }; ask = nil }
                }
        }
    }
    @ViewBuilder private func row(_ stage: Stage) -> some View {
        switch stage {
        case .before, .waiting: act("התחל עכשיו") { change(.started) }
        case .ask:
            act("התחל עכשיו") { change(.started) }
            act("התחלנו בזמן") { change(.onTime) }
            act("עוד לא") { change(.notYet) }
        case .running: act("סיים שיעור") { end(.ended) }
        case .grace:
            act("סיים עכשיו") { end(.ended) }
            act("ממשיכים?") { go = true }
        case .overtime: EmptyView()
        case .ended: EmptyView()
        }
    }
    @ViewBuilder private var choices: some View {
        let more = l.longer.filter { until($0) > store.now }
        if !more.isEmpty { HStack(spacing: 8) { ForEach(more, id: \.self) { n in longer(n) } } }
        HStack(spacing: 8) {
            act("סיים עכשיו") { end(.ended) }
            act("סיימנו בזמן") { end(.asPlanned) }
        }
    }
    private func until(_ n: Int) -> Date { l.start.addingTimeInterval(Double(n) * 60) }
    private func longer(_ n: Int) -> some View {
        let hit = store.doc.blocks(l, n) != nil, name = n == 90 ? "לשעה וחצי" : "לשעתיים"
        return act("\(name) · עד \(Day.time(until(n)))", hit) { if hit { ask = n } else { change(.extend(n)) } }
    }
    private func change(_ m: Store.Move) { store.change(l.id, m); done() }
    private func end(_ m: Store.Move) { store.change(l.id, m); ui.sheet = .wrap(l.id) }
    private func act(_ t: String, _ hit: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { go() } } label: { He(hit ? "⚠️ " + t : t).font(.he(15, .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.65).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44).background(Color(rgb: 0x1FDCC4).opacity(0.3), in: Capsule()).overlay(Capsule().strokeBorder(Color(rgb: 0x1FDCC4).opacity(0.8))) }.buttonStyle(PressStyle(quiet: true))
    }
}

/// Nothing until an hour before the lesson, then the ring, and the stopwatch during the lesson.
/// The ring or the stopwatch. Redrawn every second, and everything in it comes from that same moment.
struct HeroClock: View {
    @EnvironmentObject var store: Store
    let l: Lesson
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in clock(Store.demo ? store.now : tl.date) }
    }

    @ViewBuilder private func clock(_ now: Date) -> some View {
        let running = l.start <= now, over = store.doc.stage(l, now) == .overtime
        let left = max(0, (running ? l.finish : l.start).timeIntervalSince(now)), m = over ? Int(now.timeIntervalSince(l.finish) / 60) : Int((left / 60).rounded(.up))
        let near = left <= 3600, soon = left <= 600, stage = store.doc.stage(l, now)
        Group {
            if stage == .ask || stage == .waiting {
                // A question first, and no clock that already runs
                Stopwatch(size: 116) { EmptyView() } label: {
                    if stage == .ask { He("?").font(.he(29 / Face.scale, .black)).foregroundStyle(watchPurple) } else {
                        VStack(spacing: -4) {
                            He("ממתינים").font(.he(10 / Face.scale, .bold))
                            He(short(Int(now.timeIntervalSince(l.start) / 60))).font(.he(24 / Face.scale, .black)).contentTransition(.numericText())
                            He("דק׳").font(.he(10 / Face.scale, .bold))
                        }.foregroundStyle(Color(rgb: 0xB87800))
                    }
                }
            } else if running {
                let part = left / max(60, l.finish.timeIntervalSince(l.start))
                Stopwatch(size: 116) {
                    Circle().stroke(Color(rgb: 0xE9DCC9), lineWidth: 6)
                    Circle().trim(from: 0, to: min(1, part)).stroke(soon ? watchGold : watchTeal, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.linear(duration: 1), value: part)
                } label: {
                    if stage == .grace { Image(systemName: "checkmark").font(.system(size: 30, weight: .black)).foregroundStyle(watchPurple) } else { VStack(spacing: -4) {
                        He(over ? "חריגה" : "נותרו").font(.he(9 / Face.scale, .bold))
                        He((over ? "\u{200E}+" : "") + short(m)).font(.he(24 / Face.scale, .black)).contentTransition(.numericText())
                        if m < 60 { He("דק׳").font(.he(9 / Face.scale, .bold)) }
                    }.foregroundStyle(watchPurple).lineLimit(1).minimumScaleFactor(0.6) }
                }
            } else if near {
                // It empties through the last hour, and turns orange for the last ten minutes
                let part = left / 3600, tone = soon ? Ink.gold : Color(rgb: 0x26DCCD)
                ZStack {
                    Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                    Circle().fill(Color(rgb: 0x07063A).opacity(0.38))
                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    Circle().stroke(.white.opacity(0.17), lineWidth: 6).padding(8)
                    Circle().trim(from: 0, to: part).stroke(tone, style: StrokeStyle(lineWidth: 6, lineCap: .round)).padding(8)
                        .rotationEffect(.degrees(-90)).shadow(color: tone.opacity(0.6), radius: 4).animation(.linear(duration: 1), value: part)
                    VStack(spacing: -2) {
                        He("בעוד").font(.he(12 / Face.scale, .medium))
                        He(short(m)).font(.he(22 / Face.scale, .black)).contentTransition(.numericText())
                        if m < 60 { He("דק׳").font(.he(12 / Face.scale, .medium)) }
                    }.lineLimit(1).minimumScaleFactor(0.6).padding(18)
                }.frame(width: 100, height: 100).environment(\.layoutDirection, .leftToRight).animation(.easeInOut(duration: 1.2), value: soon)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }.animation(.spring(duration: 0.8, bounce: 0.25), value: near).animation(.easeInOut(duration: 0.5), value: running).accessibilityElement(children: .ignore).accessibilityLabel(stage == .grace ? "הזמן המתוכנן הסתיים" : over ? "\(m) דקות מעבר לזמן המתוכנן" : running ? "נותרו לסיום \(Day.span(m))" : "בעוד \(Day.span(m))")
    }
    private func short(_ m: Int) -> String {
        if m < 60 { return "\(m)" }
        if m < 24 * 60 { return "\(m / 60):\(Day.pad(m % 60))" }
        let n = Day.gap(store.today, l.date)
        return n == 1 ? "יום" : n == 2 ? "יומיים" : "\(n) ימים"
    }
}

/// One week in three numbers and seven bars, with a way back to earlier weeks. The money stays hidden until he taps it.
struct WeekCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @State private var shown = false
    @State private var n = 0
    @State private var open: Int?
    init(open: Int? = nil, shown: Bool = false) { _open = State(initialValue: open); _shown = State(initialValue: shown) }
    var body: some View {
        let w = store.week(n), top = max(1, w.days.max() ?? 1), now = n == 0 ? Day.weekday(store.today) : n < 0 ? 7 : -1
        if w.lessons > 0 || n != 0 || !store.doc.lessons.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 0) {
                        He(n == 0 ? "השבוע שלי" : n == -1 ? "שבוע שעבר" : n == 1 ? "שבוע הבא" : "שבוע \(Day.range(Day.short(w.from), Day.short(Day.add(w.from, 6))))").font(.he(18, .bold)).contentTransition(.opacity)
                        if let c = compare(w) { He(c).font(.he(14)).foregroundStyle(Ink.mute) }
                    }
                    Spacer(minLength: 0)
                    arrow("chevron.backward", "שבוע קודם") { n -= 1 }
                    arrow("chevron.forward", "שבוע הבא") { n += 1 }
                }
                HStack(alignment: .top, spacing: 8) {
                    number("שעות", Money.plain((w.hours * 10).rounded() / 10), Ink.accent)
                    number("שיעורים", "\(w.lessons)", Ink.accent)
                    Button { withAnimation(.snappy) { shown.toggle() } } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 5) { He("שולם"); Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 11, weight: .bold)) }.font(.he(14)).foregroundStyle(Ink.mute)
                            He(shown ? Money.shekel(w.paid) : "₪ • • •").font(.he(24, .black)).foregroundStyle(Ink.green).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(PressStyle()).accessibilityLabel(shown ? "שולם \(Money.shekel(w.paid))" : "הצגת ההכנסות")
                }
                if shown && w.waiting > 0 { He("ועוד \(Money.shekel(w.waiting)) על שיעורים שעוד לא שולמו").font(.he(14)).foregroundStyle(Ink.coral) }
                HStack(alignment: .bottom, spacing: 9) {
                    ForEach(0..<7, id: \.self) { i in bar(i, w.days[i], top, now) }
                }.frame(height: 84, alignment: .bottom)
                if let i = open { detail(Day.add(w.from, i)) }
            }.padding(16).panel(radius: 22)
        }
    }
    private func bar(_ i: Int, _ h: Double, _ top: Double, _ now: Int) -> some View {
        let fill: AnyShapeStyle = h == 0 ? AnyShapeStyle(Ink.card2) : i == now ? AnyShapeStyle(Ink.plus) : AnyShapeStyle(Ink.accent.opacity(i < now ? 0.75 : 0.35))
        return Button { Buzz.shared.play(.tick); withAnimation(.snappy) { open = open == i ? nil : i } } label: {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(fill).frame(height: max(7, 58 * h / top))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(open == i ? Ink.text : .clear, lineWidth: 1.5))
                He(Day.letters[i]).font(.he(13, i == now || open == i ? .bold : .regular)).foregroundStyle(i == now || open == i ? Ink.text : Ink.mute)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("יום \(Day.names[i]), \(Money.plain((h * 10).rounded() / 10)) שעות")
    }
    @ViewBuilder private func detail(_ day: String) -> some View {
        let a = store.ordered.filter { $0.date == day && !$0.cx }
        let got = Doc.cents(a.reduce(0) { $0 + store.received($1) }), wait = Doc.cents(a.reduce(0) { $0 + store.due($1) })
        VStack(alignment: .leading, spacing: 7) {
            Rectangle().fill(Ink.line).frame(height: 1)
            HStack(alignment: .firstTextBaseline) {
                He(Day.full(day)).font(.he(16, .bold)); Spacer(minLength: 4)
                if !a.isEmpty {
                    Button { withAnimation(.snappy) { shown.toggle() } } label: {
                        HStack(spacing: 6) { He(shown ? Money.shekel(got) : "₪ • • •").font(.he(22, .black)).foregroundStyle(Ink.green).contentTransition(.numericText()); Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 12, weight: .bold)).foregroundStyle(Ink.mute) }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(PressStyle()).accessibilityLabel(shown ? "הסתרת הסכומים" : "הצגת הסכומים")
                }
            }
            if shown && wait > 0 { He("ועוד \(Money.shekel(wait)) שעוד לא שולמו").font(.he(14)).foregroundStyle(Ink.coral) }
            if a.isEmpty { He("אין שיעורים").font(.he(14)).foregroundStyle(Ink.mute) }
            ForEach(a) { l in
                Button { ui.sheet = .lesson(l.id) } label: {
                    HStack(spacing: 10) {
                        Avatar(id: l.sid, size: 34)
                        VStack(alignment: .leading, spacing: 0) { He(store.name(l)).font(.he(16, .bold)).foregroundStyle(Ink.text).lineLimit(1); He(l.hours).font(.he(14)).foregroundStyle(Ink.mute) }
                        Spacer(minLength: 4)
                        if !shown { if !store.covered(l) && store.status(l) == .unpaid { He("לא שולם").font(.he(14, .bold)).foregroundStyle(Ink.coral) } }
                        else if store.received(l) > 0 { He(Money.shekel(store.received(l))).font(.he(16, .bold)).foregroundStyle(Ink.green) }
                        else if store.covered(l) { He("שולם").font(.he(15, .bold)).foregroundStyle(Ink.green) }
                        else { He(store.due(l) > 0 ? Money.shekel(store.due(l)) : "ללא מחיר").font(.he(16, .bold)).foregroundStyle(store.status(l) == .unpaid ? Ink.coral : Ink.mute) }
                    }.frame(minHeight: 46).contentShape(Rectangle())
                }.buttonStyle(PressStyle())
            }
        }.frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
    }
    private func compare(_ w: Store.Week) -> String? {
        guard n <= 0, w.lessons > 0 else { return nil }
        let d = ((w.hours - store.week(n - 1).hours) * 10).rounded() / 10
        if d == 0 { return "כמו בשבוע שלפניו" }
        let gap = abs(d), t = gap == 1 ? "שעה אחת" : gap == 2 ? "שעתיים" : "\(Money.plain(gap)) שעות"
        return "\(t) \(d > 0 ? "יותר" : "פחות") מבשבוע שלפניו"
    }
    private func arrow(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { open = nil; go() } } label: { Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(Ink.accent).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel(label)
    }
    private func number(_ t: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) { He(t).font(.he(14)).foregroundStyle(Ink.mute); He(v).font(.he(24, .black)).lineLimit(1).contentTransition(.numericText()) }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
