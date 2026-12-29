import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @AppStorage("savedAt") private var savedAt = 0.0
    @AppStorage("firstUse") private var firstUse = 0.0
    @AppStorage("owner") private var owner = "איתמר"

    private var greeting: String {
        let h = Day.cal.component(.hour, from: store.now)
        let g = h >= 5 && h < 12 ? "בוקר טוב" : h >= 12 && h < 17 ? "צהריים טובים" : h >= 17 && h < 21 ? "ערב טוב" : "לילה טוב"
        return owner.isEmpty ? g : "\(g) \(owner) היקר"
    }

    private var next: Lesson? { store.ordered.first { !$0.cx && $0.finish > store.now } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Head(title: greeting, wide: wide)
                if wide {
                    HStack(alignment: .top, spacing: 22) {
                        VStack(spacing: 14) { Hero(l: next); todayList; debt; again; backup }.frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 10) { ahead }.frame(maxWidth: .infinity)
                    }
                } else { Hero(l: next); todayList; tomorrow; debt; again; backup }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 110)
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
            }.padding(.horizontal, 14).frame(minHeight: 54).background(Ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }

    @ViewBuilder private var debt: some View {
        let a = store.unpaid
        if !a.isEmpty {
            let sum = a.reduce(0) { $0 + store.doc.cost($1) }
            line("shekelsign.circle.fill", Ink.red, a.count == 1 ? "שיעור אחד ממתין לתשלום" : "\(a.count) שיעורים ממתינים לתשלום", sum > 0 ? Money.shekel(sum) : "") { withAnimation(.spring(duration: 0.34)) { ui.tab = .pay } }.rise(4)
        }
    }

    /// Students of the last two weeks who have nothing planned
    @ViewBuilder private var again: some View {
        let from = Day.add(store.today, -14)
        let ahead = Set(store.doc.lessons.filter { !$0.cx && $0.finish > store.now }.map(\.sid))
        let a = store.ordered.reversed().filter { !$0.cx && $0.date >= from && !ahead.contains($0.sid) && store.doc.student($0.sid) != nil }
            .reduce(into: [Lesson]()) { r, l in if !r.contains(where: { $0.sid == l.sid }) { r.append(l) } }
        if !a.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                He("לקבוע שוב?").font(.he(18, .bold))
                ForEach(a.prefix(3)) { l in
                    Button { ui.sheet = .repeatLesson(l.id) } label: {
                        HStack(spacing: 12) {
                            Avatar(name: store.name(l), size: 40)
                            VStack(alignment: .leading, spacing: 0) { He(store.name(l)).font(.he(17, .bold)).foregroundStyle(Ink.text); He("קודם: יום \(Day.names[Day.weekday(l.date)]) \(Day.short(l.date)) ב-\(l.time)").font(.he(14)).foregroundStyle(Ink.mute) }
                            Spacer(); Image(systemName: "calendar.badge.plus").font(.system(size: 20, weight: .medium)).foregroundStyle(Ink.accent)
                        }.padding(12).background(Ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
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
            line("moon.stars.fill", Ink.accent, a.count == 1 ? "מחר שיעור אחד" : "מחר \(a.count) שיעורים", "מ-\(f.time)") { ui.day = d; ui.month = d; withAnimation(.spring(duration: 0.34)) { ui.tab = .cal } }.rise(3)
        }
    }

    @ViewBuilder private var todayList: some View {
        // The next lesson is already in the big card. Finished and paid ones need nothing more.
        let a = store.ordered.filter { $0.date == store.today && $0.id != next?.id && !(store.status($0) == .paid && $0.finish <= store.now) }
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
        VStack(alignment: .leading, spacing: 14) {
            He("יום \(Day.names[Day.weekday(store.today)]), \(Day.short(store.today))").font(.he(15, .medium)).foregroundStyle(.white.opacity(0.92)).padding(.trailing, 70)
            if let l { lesson(l) } else {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) { He("אין שיעורים קרובים").font(.he(26, .black)).fixedSize(horizontal: false, vertical: true); He("לחיצה על + קובעת שיעור חדש").font(.he(15)) }
                    Spacer(minLength: 0)
                    Image("empty-today").resizable().scaledToFit().frame(width: 128).accessibilityHidden(true)
                }.padding(.top, 46)
            }
        }
        .foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background { Sky(hour: Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 7).rise(0)
    }

    @ViewBuilder private func lesson(_ l: Lesson) -> some View {
        let now = store.now, running = l.start <= now, today = l.date == store.today
        let toGo = Int(((running ? l.finish : l.start).timeIntervalSince(now) / 60).rounded(.up))
        // The ring fills during the last two hours before the lesson, and then during the lesson
        let part = running ? now.timeIntervalSince(l.start) / max(60, l.finish.timeIntervalSince(l.start)) : 1 - min(1, Double(toGo) / 120)
        let s = store.doc.student(l.sid)
        Button { ui.sheet = .lesson(l.id) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    He(running ? "מתקיים עכשיו" : "השיעור הבא").font(.he(15, .medium)).foregroundStyle(.white.opacity(0.92))
                    He(store.name(l)).font(.he(31, .black)).lineLimit(1).minimumScaleFactor(0.6)
                    He("\(today ? "" : Day.near(l.date, now: now) + " " + Day.short(l.date) + " · ")\(l.hours) · \(l.isZoom ? "זום" : "בבית")").font(.he(17, .medium)).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                Group {
                    if running {
                        Stopwatch(size: 112) {
                            Circle().stroke(Color(rgb: 0xE9DCC9), lineWidth: 6)
                            Circle().trim(from: 0, to: max(0.01, 1 - part)).stroke(watchOrange, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).animation(.easeInOut(duration: 0.8), value: part)
                        } label: {
                            VStack(spacing: -4) {
                                He(short(l, toGo)).font(.he(23 / Face.scale, .black)).contentTransition(.numericText())
                                if toGo < 60 { He("דק׳").font(.he(10 / Face.scale, .bold)) }
                            }.foregroundStyle(watchPurple).lineLimit(1).minimumScaleFactor(0.6)
                        }
                    } else {
                        ZStack {
                            Circle().fill(.black.opacity(0.34))
                            Circle().stroke(.white.opacity(0.25), lineWidth: 6).padding(3)
                            if part > 0 {
                                Circle().trim(from: 0, to: max(0.02, part)).stroke(Color(rgb: 0xFFC04D), style: StrokeStyle(lineWidth: 6, lineCap: .round)).padding(3)
                                    .rotationEffect(.degrees(-90)).animation(.easeInOut(duration: 0.8), value: part)
                            }
                            VStack(spacing: -2) {
                                He("בעוד").font(.he(11 / Face.scale, .medium))
                                He(short(l, toGo)).font(.he(20 / Face.scale, .black)).contentTransition(.numericText())
                                if toGo < 60 { He("דק׳").font(.he(11 / Face.scale, .medium)) }
                            }.lineLimit(1).minimumScaleFactor(0.6).padding(12)
                        }.frame(width: 88, height: 88).environment(\.layoutDirection, .leftToRight)
                    }
                }.accessibilityElement(children: .ignore).accessibilityLabel(running ? "נגמר בעוד \(Day.span(toGo))" : "בעוד \(Day.span(toGo))")
            }.contentShape(Rectangle())
        }.buttonStyle(PressStyle()).padding(.top, running ? 30 : 40)
        HStack(spacing: 9) {
            if l.isZoom, let z = s?.zl, !z.isEmpty, let u = URL(string: z) { pill("פתח זום", "video.fill", u) }
            if let u = Phone.whatsapp(s?.anyPhone ?? "") { pill("וואטסאפ", "message.fill", u) }
            if let u = Phone.call(s?.anyPhone ?? "") { pill("חיוג", "phone.fill", u) }
        }
    }
    private func short(_ l: Lesson, _ m: Int) -> String {
        if m < 60 { return "\(m)" }
        if m < 24 * 60 { return "\(m / 60):\(Day.pad(m % 60))" }
        let n = Day.gap(store.today, l.date)
        return n == 1 ? "יום" : n == 2 ? "יומיים" : "\(n) ימים"
    }
    private func pill(_ t: String, _ icon: String, _ u: URL) -> some View {
        Link(destination: u) { HStack(spacing: 6) { Image(systemName: icon).font(.system(size: 14)); He(t) }.font(.he(15, .bold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44).background(.black.opacity(0.3), in: Capsule()) }.buttonStyle(PressStyle())
    }
}
