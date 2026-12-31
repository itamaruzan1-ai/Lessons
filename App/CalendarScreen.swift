import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @State var full = false
    @State private var forward = true
    private var big: Bool { wide || full }
    @Namespace private var space

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Head(title: "לוח", wide: wide)
                summary
                if wide {
                    HStack(alignment: .top, spacing: 24) { VStack(spacing: 14) { month }.frame(maxWidth: .infinity); VStack(spacing: 12) { dayList }.frame(maxWidth: 420) }
                } else { month; dayList }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 120)
        }.scrollIndicators(.hidden)
    }

    private var first: String { String(ui.month.prefix(7)) + "-01" }
    private var week: String { Day.sunday(of: ui.day) }
    private func move(_ n: Int) {
        forward = n > 0
        withAnimation(.snappy(duration: 0.32)) {
            if big {
                ui.month = Day.key(Day.cal.date(byAdding: .month, value: n, to: Day.date(first, "12:00")) ?? Date())
            } else {
                let to = Day.add(week, 7 * n)
                ui.day = to == Day.sunday(of: store.today) ? store.today : to
                ui.month = ui.day
            }
        }
    }

    private var summary: some View {
        let a = store.doc.lessons.filter { !$0.cx && (big ? $0.date.hasPrefix(first.prefix(7)) : $0.date >= week && $0.date <= Day.add(week, 6)) }
        let h = a.reduce(0.0) { $0 + Double($1.taught) / 60 }
        let title = big ? Day.months[(Int(first.dropFirst(5).prefix(2)) ?? 1) - 1] : week == Day.sunday(of: store.today) ? "השבוע" : "שבוע \(Day.range(Day.short(week), Day.short(Day.add(week, 6))))"
        return Banner(title: title, value: a.isEmpty ? "אין שיעורים" : a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים", sub: a.isEmpty ? "זמן טוב לקבוע" : "\(Money.plain((h * 10).rounded() / 10)) שעות לימוד", art: "welcome")
    }

    @ViewBuilder private var month: some View {
        let y = String(first.prefix(4)), m = (Int(first.dropFirst(5).prefix(2)) ?? 1) - 1
        HStack {
            arrow("chevron.backward", big ? "חודש קודם" : "שבוע קודם") { move(-1) }
            Spacer()
            VStack(spacing: 2) {
                He("\(Day.months[m]) \(y)").font(.he(24, .black)).id(first).transition(.push(from: forward ? .trailing : .leading))
                if (big && first.prefix(7) != store.today.prefix(7)) || ui.day != store.today {
                    Button("בחזרה להיום") { forward = store.today > first; withAnimation(.snappy) { ui.month = store.today; ui.day = store.today } }.font(.he(14, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 30).buttonStyle(PressStyle())
                }
            }.clipped()
            Spacer()
            arrow("chevron.forward", big ? "חודש הבא" : "שבוע הבא") { move(1) }
        }
        let count = Day.cal.range(of: .day, in: .month, for: Day.date(first, "12:00"))?.count ?? 30
        let by = Dictionary(grouping: store.ordered.filter { big ? $0.date.hasPrefix(first.prefix(7)) : $0.date >= week && $0.date <= Day.add(week, 6) }, by: \.date)
        Card(pad: 10) {
            VStack(spacing: 6) {
                HStack(spacing: 0) { ForEach(Day.letters, id: \.self) { He($0).font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity) } }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    if big {
                        ForEach(0..<Day.weekday(first), id: \.self) { i in Color.clear.frame(height: 1).id("gap\(i)") }
                        ForEach(1...count, id: \.self) { n in cell(String(first.prefix(8)) + Day.pad(n), n, by) }
                    } else {
                        ForEach(0..<7, id: \.self) { i in let d = Day.add(week, i); cell(d, Int(d.suffix(2)) ?? 0, by) }
                    }
                }.id(big ? first : week).transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading), removal: .move(edge: forward ? .leading : .trailing)).combined(with: .opacity))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .environment(\.layoutDirection, .rightToLeft)
            .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                move(v.translation.width > 0 ? 1 : -1)
            })
            .environment(\.layoutDirection, .leftToRight)     // plain screen directions for the swipe
        if !wide {
            Button { withAnimation(.snappy(duration: 0.35)) { full.toggle(); ui.month = ui.day } } label: {
                HStack(spacing: 6) { He(full ? "הצג שבוע" : "הצג חודש מלא"); Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).rotationEffect(.degrees(full ? 180 : 0)) }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
            }.buttonStyle(PressStyle())
        }
    }

    private func arrow(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.system(size: 17, weight: .bold)).frame(width: 46, height: 46).panel(radius: 23) }.buttonStyle(PressStyle()).accessibilityLabel(label)
    }

    private func cell(_ d: String, _ n: Int, _ by: [String: [Lesson]]) -> some View {
        let a = by[d] ?? [], on = d == ui.day, isToday = d == store.today
        return Button { Buzz.shared.play(.tick); withAnimation(.snappy(duration: 0.26)) { ui.day = d } } label: {
            VStack(spacing: 5) {
                He("\(n)").font(.he(wide ? 19 : 17, isToday || on ? .bold : .regular)).foregroundStyle(on ? .white : isToday ? Ink.accent : Ink.text)
                HStack(spacing: 3) { ForEach(a.prefix(4)) { l in Circle().fill(on ? .white : store.status(l).color).frame(width: 6, height: 6) } }.frame(height: 6)
            }.frame(maxWidth: .infinity).frame(height: wide ? 70 : 54)
                .background {
                    if on { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.plus).matchedGeometryEffect(id: "day", in: space) }
                    else if isToday { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.accent, lineWidth: 2) }
                    else if !a.isEmpty { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.card2.opacity(0.7)) }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(Day.full(d)), \(a.count) שיעורים")
    }

    @ViewBuilder private var dayList: some View {
        let end = Day.add(week, 6)
        let a = store.ordered.filter { $0.date >= ui.day && $0.date <= end }
        let later = a.filter { $0.date > ui.day }.reduce(into: [String]()) { if $0.last != $1.date { $0.append($1.date) } }
        VStack(alignment: .leading, spacing: 9) {
            DayTitle(day: ui.day)
            let mine = a.filter { $0.date == ui.day }
            if mine.isEmpty { He("אין שיעורים ביום הזה").font(.he(15)).foregroundStyle(Ink.mute).padding(.vertical, 4) }
            ForEach(Array(mine.enumerated()), id: \.element.id) { i, l in LessonRow(l: l).rise(i) }
            // The rest of the same week, so that nothing hides behind a tap
            ForEach(later, id: \.self) { d in
                DayTitle(day: d).padding(.top, 10)
                ForEach(a.filter { $0.date == d }) { l in LessonRow(l: l).rise(3) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).id(ui.day)
    }
}
