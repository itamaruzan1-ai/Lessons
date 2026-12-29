import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @AppStorage("owner") private var owner = "איתמר"

    private var greeting: String {
        let h = Day.cal.component(.hour, from: store.now)
        let g = h >= 5 && h < 12 ? "בוקר טוב" : h >= 12 && h < 17 ? "צהריים טובים" : h >= 17 && h < 21 ? "ערב טוב" : "לילה טוב"
        return owner.isEmpty ? g : "\(g) \(owner) היקר"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Head(title: greeting, wide: wide)
                if wide {
                    HStack(alignment: .top, spacing: 22) {
                        VStack(spacing: 14) { Hero(); unpaid; todayList }.frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 14) { weeks }.frame(maxWidth: .infinity)
                    }
                } else { Hero(); unpaid; todayList; weeks }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 170)
        }.scrollIndicators(.hidden)
    }

    @ViewBuilder private var unpaid: some View {
        let a = store.unpaid
        if !a.isEmpty {
            Button { withAnimation(.spring(duration: 0.34)) { ui.tab = .pay } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "shekelsign.circle.fill").font(.system(size: 26)).foregroundStyle(Ink.red)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(a.count == 1 ? "שיעור אחד ממתין לתשלום" : "\(a.count) שיעורים ממתינים לתשלום").font(.he(16, .bold)).foregroundStyle(Ink.text)
                        let sum = a.reduce(0) { $0 + store.doc.cost($1) }
                        if sum > 0 { Text(Money.shekel(sum)).font(.he(14)).foregroundStyle(Ink.mute) }
                    }
                    Spacer(); Image(systemName: "chevron.forward").foregroundStyle(Ink.mute)
                }.padding(14).background(Ink.red.opacity(0.11), in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Ink.red.opacity(0.35)))
            }.buttonStyle(PressStyle()).rise(1)
        }
    }

    @ViewBuilder private var todayList: some View {
        let a = store.ordered.filter { $0.date == store.today && !($0.paid && store.status($0) == .paid && $0.finish <= store.now) }
        if !a.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("השיעורים של היום").font(.he(18, .bold))
                ForEach(Array(a.enumerated()), id: \.element.id) { i, l in LessonRow(l: l).rise(i + 2).transition(.scale(scale: 0.94).combined(with: .opacity)) }
            }
        }
    }

    @ViewBuilder private var weeks: some View {
        let sun = Day.sunday(of: store.today)
        let up = store.ordered.filter { $0.date > store.today }
        ForEach(0..<3, id: \.self) { w in
            let from = Day.add(sun, 7 * w), to = Day.add(from, 6)
            let a = up.filter { $0.date >= from && $0.date <= to }
            if w < 2 || !a.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(["השבוע", "שבוע הבא", "בעוד שבועיים"][w]).font(.he(22, .black))
                        Spacer()
                        Text(Day.range(Day.short(from), Day.short(to))).font(.he(14)).foregroundStyle(Ink.mute)
                    }.padding(.top, w == 0 && wide ? 0 : 12)
                    Rectangle().fill(Ink.line).frame(height: 1)
                    if a.isEmpty { Text(w == 0 ? "אין שיעורים נוספים" : "אין שיעורים").font(.he(15)).foregroundStyle(Ink.mute).padding(.vertical, 6) }
                    ForEach(days(a), id: \.self) { d in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("יום \(Day.names[Day.weekday(d)])").font(.he(16, .bold)).foregroundStyle(w == 0 ? Ink.accent : Ink.mute)
                            Text(Day.short(d) + (Day.gap(store.today, d) == 1 ? " · מחר" : "")).font(.he(14)).foregroundStyle(Ink.mute)
                        }.padding(.top, 6)
                        ForEach(a.filter { $0.date == d }) { l in LessonRow(l: l).rise(w * 3 + 4) }
                    }
                }
            }
        }
    }
    private func days(_ a: [Lesson]) -> [String] { a.reduce(into: [String]()) { if $0.last != $1.date { $0.append($1.date) } } }
}

/// The sky, today's date and the next lesson with a live ring
struct Hero: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI

    var body: some View {
        let now = store.now
        let left = store.ordered.filter { !$0.cx && $0.finish > now }
        let running = left.first { $0.start <= now }
        let next = left.first { $0.start > now }
        let c = Day.cal.dateComponents([.hour, .minute], from: now)
        let d = store.today
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("יום \(Day.names[Day.weekday(d)])").font(.he(32, .black))
                Text("\(Day.short(d)) · \(count(d))").font(.he(15, .medium)).foregroundStyle(.white.opacity(0.9))
            }.padding(.trailing, 70)
            if let l = running ?? next {
                Button { ui.sheet = .lesson(l.id) } label: { card(l, running: running != nil, now: now) }.buttonStyle(PressStyle())
            }
        }
        .foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background { Sky(hour: Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8).rise(0)
    }

    private func count(_ d: String) -> String {
        let n = store.doc.lessons.filter { $0.date == d && !$0.cx }.count
        return n == 0 ? "אין שיעורים היום" : n == 1 ? "שיעור אחד היום" : "\(n) שיעורים היום"
    }

    private func card(_ l: Lesson, running: Bool, now: Date) -> some View {
        let toGo = Int(((running ? l.finish : l.start).timeIntervalSince(now) / 60).rounded(.up))
        // The ring fills during the last two hours before the lesson
        let part = running ? now.timeIntervalSince(l.start) / max(60, l.finish.timeIntervalSince(l.start)) : 1 - min(1, Double(toGo) / 120)
        let sameDay = l.date == store.today
        return HStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.22), lineWidth: 6)
                Circle().trim(from: 0, to: max(0.02, part)).stroke(running ? Color(rgb: 0x7DF0B2) : Color(rgb: 0xFFD75E), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90)).animation(.easeInOut(duration: 0.8), value: part)
                Image(systemName: l.isZoom ? "video.fill" : "house.fill").font(.system(size: 19, weight: .semibold))
            }.frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 1) {
                Text(running ? "מתקיים עכשיו" : "השיעור הבא").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.85))
                Text(store.name(l)).font(.he(21, .bold)).lineLimit(1)
                Text(running ? "נגמר בעוד \(Day.span(toGo))" : sameDay ? "בעוד \(Day.span(toGo)) · \(l.time)" : "\(Day.near(l.date, now: now)) \(Day.short(l.date)) · \(l.time)")
                    .font(.he(15)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.numericText())
            }
            Spacer(minLength: 0)
        }.padding(13).background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).contentShape(Rectangle())
    }
}
