import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @State private var forward = true
    @Namespace private var space

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Head(title: "לוח שנה", wide: wide)
                if wide {
                    HStack(alignment: .top, spacing: 24) { VStack(spacing: 14) { month }.frame(maxWidth: .infinity); VStack(spacing: 12) { dayList }.frame(maxWidth: 420) }
                } else { month; dayList }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 120)
        }.scrollIndicators(.hidden)
    }

    private var first: String { String(ui.month.prefix(7)) + "-01" }
    private func move(_ n: Int) {
        forward = n > 0
        let d = Day.cal.date(byAdding: .month, value: n, to: Day.date(first, "12:00")) ?? Date()
        withAnimation(.snappy(duration: 0.32)) { ui.month = Day.key(d) }
    }

    @ViewBuilder private var month: some View {
        let y = String(first.prefix(4)), m = (Int(first.dropFirst(5).prefix(2)) ?? 1) - 1
        HStack {
            arrow("chevron.backward", "חודש קודם") { move(-1) }
            Spacer()
            VStack(spacing: 2) {
                Text("\(Day.months[m]) \(y)").font(.he(24, .black)).id(first).transition(.push(from: forward ? .trailing : .leading))
                if first.prefix(7) != store.today.prefix(7) || ui.day != store.today {
                    Button("בחזרה להיום") { forward = store.today > first; withAnimation(.snappy) { ui.month = store.today; ui.day = store.today } }.font(.he(14, .bold)).frame(minHeight: 30)
                }
            }.clipped()
            Spacer()
            arrow("chevron.forward", "חודש הבא") { move(1) }
        }
        let count = Day.cal.range(of: .day, in: .month, for: Day.date(first, "12:00"))?.count ?? 30
        let by = Dictionary(grouping: store.ordered.filter { $0.date.hasPrefix(first.prefix(7)) }, by: \.date)
        Card(pad: 10) {
            VStack(spacing: 6) {
                HStack(spacing: 0) { ForEach(Day.letters, id: \.self) { Text($0).font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity) } }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(0..<Day.weekday(first), id: \.self) { i in Color.clear.frame(height: 1).id("gap\(i)") }
                    ForEach(1...count, id: \.self) { n in cell(String(first.prefix(8)) + Day.pad(n), n, by) }
                }.id(first).transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading), removal: .move(edge: forward ? .leading : .trailing)).combined(with: .opacity))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .environment(\.layoutDirection, .rightToLeft)
            .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                move(v.translation.width > 0 ? 1 : -1)
            })
            .environment(\.layoutDirection, .leftToRight)     // plain screen directions for the swipe
        HStack(spacing: 18) { ForEach([LessonStatus.paid, .unpaid, .soon], id: \.self) { s in HStack(spacing: 5) { Circle().fill(s.color).frame(width: 9, height: 9); Text(s.title) } } }.font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity)
    }

    private func arrow(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.system(size: 17, weight: .bold)).frame(width: 46, height: 46).background(Ink.card, in: Circle()) }.buttonStyle(PressStyle()).accessibilityLabel(label)
    }

    private func cell(_ d: String, _ n: Int, _ by: [String: [Lesson]]) -> some View {
        let a = by[d] ?? [], on = d == ui.day, isToday = d == store.today
        return Button { withAnimation(.snappy(duration: 0.26)) { ui.day = d } } label: {
            VStack(spacing: 5) {
                Text("\(n)").font(.he(wide ? 19 : 17, isToday || on ? .bold : .regular)).foregroundStyle(on ? Ink.onAccent : isToday ? Ink.accent : Ink.text)
                HStack(spacing: 3) { ForEach(a.prefix(4)) { l in Circle().fill(on ? Ink.onAccent : store.status(l).color).frame(width: 6, height: 6) } }.frame(height: 6)
            }.frame(maxWidth: .infinity).frame(height: wide ? 70 : 54)
                .background {
                    if on { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.accent.gradient).matchedGeometryEffect(id: "day", in: space) }
                    else if isToday { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.accent, lineWidth: 2) }
                    else if !a.isEmpty { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.card2.opacity(0.7)) }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(Day.full(d)), \(a.count) שיעורים")
    }

    @ViewBuilder private var dayList: some View {
        let a = store.ordered.filter { $0.date == ui.day }
        HStack { Text(Day.full(ui.day)).font(.he(19, .bold)).contentTransition(.numericText()); Spacer(); if !a.isEmpty { Text(a.count == 1 ? "שיעור אחד" : "\(a.count) שיעורים").font(.he(14)).foregroundStyle(Ink.mute) } }.padding(.top, wide ? 12 : 4)
        VStack(spacing: 9) {
            if a.isEmpty { Text("אין שיעורים ביום הזה").font(.he(15)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity).padding(.vertical, 12) }
            ForEach(Array(a.enumerated()), id: \.element.id) { i, l in LessonRow(l: l).rise(i) }
        }.id(ui.day)
        Big("הוסף שיעור ליום הזה", icon: "plus", tint: Ink.accent.opacity(0.16), on: Ink.accent) {
            if store.doc.students.isEmpty { store.say("קודם הוסף תלמיד"); withAnimation { ui.tab = .stu } } else { ui.sheet = .new(ui.day) }
        }
    }
}
