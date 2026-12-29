import SwiftUI
import Charts

struct PaymentsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @State var done = false
    @State private var open = ""

    var body: some View {
        let wait = store.unpaid
        let paid = store.ordered.filter { $0.paid && !$0.cx }.reversed() as [Lesson]
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Head(title: "תשלומים", wide: wide)
                if wide { HStack(alignment: .top, spacing: 22) { VStack(spacing: 14) { list(wait, paid) }.frame(maxWidth: .infinity); chart(paid).frame(maxWidth: 400) } }
                else { list(wait, paid); if done && !paid.isEmpty { chart(paid) } }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 170)
        }.scrollIndicators(.hidden)
    }

    @ViewBuilder private func list(_ wait: [Lesson], _ paid: [Lesson]) -> some View {
        Choice(value: $done, options: [(false, "ממתינים (\(wait.count))"), (true, "שולמו (\(paid.count))")])
        if !done {
            if wait.isEmpty { Empty(icon: "checkmark.seal.fill", title: "הכל שולם 🎉", text: "אין שיעורים שממתינים לתשלום") }
            else {
                Card { HStack(alignment: .firstTextBaseline) {
                    Text("סה״כ לפי מחיר לשיעור").font(.he(15)).foregroundStyle(Ink.mute); Spacer()
                    Text(Money.shekel(wait.reduce(0) { $0 + store.doc.cost($1) })).font(.he(27, .black)).foregroundStyle(Ink.red).contentTransition(.numericText())
                } }
                ForEach(Array(wait.enumerated()), id: \.element.id) { i, l in LessonRow(l: l, showDate: true).rise(i).transition(.move(edge: .leading).combined(with: .opacity)) }
            }
        } else if paid.isEmpty { Empty(icon: "tray", title: "עוד אין תשלומים", text: "שיעור שתסמן כשולם יופיע כאן") }
        else { ledger(paid) }
    }

    @ViewBuilder private func ledger(_ paid: [Lesson]) -> some View {
        let groups = Dictionary(grouping: paid, by: \.sid).sorted { nameOf($0.key).localizedCompare(nameOf($1.key)) == .orderedAscending }
        ForEach(groups, id: \.key) { id, a in
            let on = open == id
            Card(pad: 0) {
                VStack(spacing: 0) {
                    Button { withAnimation(.snappy(duration: 0.3)) { open = on ? "" : id } } label: {
                        HStack(spacing: 12) {
                            Avatar(name: nameOf(id))
                            VStack(alignment: .leading, spacing: 0) { Text(nameOf(id)).font(.he(18, .bold)); Text(a.count == 1 ? "תשלום אחד" : "\(a.count) תשלומים").font(.he(14)).foregroundStyle(Ink.mute) }
                            Spacer()
                            Total(lessons: a)
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute).rotationEffect(.degrees(on ? 180 : 0))
                        }.padding(14).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                    if on {
                        ForEach(a) { l in
                            Rectangle().fill(Ink.line).frame(height: 1)
                            Button { ui.sheet = .lesson(l.id) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 0) { Text("\(Day.full(l.date)).\(String(l.date.prefix(4)))").font(.he(16, .medium)); Text("\(l.time)–\(l.endTime)\(l.method.isEmpty ? "" : " · " + l.method)").font(.he(14)).foregroundStyle(Ink.mute) }
                                    Spacer()
                                    Text(Money.value(l.amount).map(Money.shekel) ?? "ללא סכום").font(.he(16, .bold)).foregroundStyle(Ink.accent)
                                }.padding(.horizontal, 16).padding(.vertical, 10).contentShape(Rectangle())
                            }.buttonStyle(PressStyle())
                        }
                    }
                }
            }
        }
    }
    private func nameOf(_ id: String) -> String { store.doc.student(id)?.name ?? "תלמיד נמחק" }

    private struct Bar: Identifiable { var id: String, label: String, sum: Double }
    private func bars(_ paid: [Lesson]) -> [Bar] {
        let base = Day.date(String(store.today.prefix(7)) + "-01", "12:00")
        return (0..<6).reversed().map { back in
            let k = String(Day.key(Day.cal.date(byAdding: .month, value: -back, to: base)!).prefix(7))
            return Bar(id: k, label: String(Day.months[(Int(k.suffix(2)) ?? 1) - 1].prefix(3)), sum: paid.filter { $0.date.hasPrefix(k) }.compactMap { Money.value($0.amount) }.reduce(0, +))
        }
    }
    private func chart(_ paid: [Lesson]) -> some View {
        let b = bars(paid), this = b.last?.sum ?? 0
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("שולם על שיעורי החודש").font(.he(15)).foregroundStyle(Ink.mute)
                    Text(Money.shekel(this)).font(.he(30, .black)).foregroundStyle(Ink.green).contentTransition(.numericText())
                }
                Chart(b) { x in
                    BarMark(x: .value("חודש", x.label), y: .value("סכום", x.sum), width: .ratio(0.62))
                        .foregroundStyle(x.id == b.last?.id ? Ink.green : Ink.accent.opacity(0.55)).cornerRadius(6)
                        .annotation(position: .top) { if x.sum > 0 { Text(Money.plain(x.sum.rounded())).font(.he(12, .medium)).foregroundStyle(Ink.mute) } }
                }
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks { v in AxisValueLabel { if let s = v.as(String.self) { Text(s).font(.he(13)).foregroundStyle(Ink.mute) } } } }
                .frame(height: 170)
                Text("לפי חודש השיעור, בשקלים").font(.he(13)).foregroundStyle(Ink.mute)
            }
        }
    }
}

struct Total: View {
    let lessons: [Lesson]
    var body: some View {
        let missing = lessons.filter { Money.value($0.amount) == nil }.count
        VStack(alignment: .trailing, spacing: 0) {
            Text(Money.shekel(lessons.compactMap { Money.value($0.amount) }.reduce(0, +))).font(.he(18, .bold)).foregroundStyle(Ink.accent)
            if missing > 0 { Text("\(missing) ללא סכום").font(.he(12)).foregroundStyle(Ink.mute) }
        }
    }
}

let payMethods = ["ביט", "מזומן", "פייבוקס", "העברה בנקאית", "צ׳ק", "אחר"]

struct MethodChips: View {
    @Binding var method: String
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
            ForEach(payMethods, id: \.self) { m in
                Button { withAnimation(.snappy(duration: 0.2)) { method = method == m ? "" : m } } label: {
                    Text(m).font(.he(16, method == m ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, minHeight: 46)
                        .background(method == m ? Ink.accent : Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).foregroundStyle(method == m ? Ink.onAccent : Ink.text)
                }.buttonStyle(PressStyle()).accessibilityAddTraits(method == m ? .isSelected : [])
            }
        }.sensoryFeedback(.selection, trigger: method)
    }
}

struct PaySheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let l: Lesson
    @State private var amount = ""
    @State private var method = ""
    @State private var note = ""
    init(_ l: Lesson) { self.l = l; _method = State(initialValue: l.method); _note = State(initialValue: l.note) }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 2) {
                    Avatar(name: store.name(l), size: 60)
                    Text(store.name(l)).font(.he(23, .black)).padding(.top, 6)
                    Text("\(Day.full(l.date)) · \(l.time)–\(l.endTime)").font(.he(15)).foregroundStyle(Ink.mute)
                }
                Field(title: "כמה שולם (₪)", text: $amount, keys: .decimalPad)
                VStack(spacing: 8) { Label2("אופן תשלום"); MethodChips(method: $method) }
                Field(title: "הערה", text: $note)
                Big("שולם", icon: "checkmark", tint: Ink.green, on: Ink.onAccent) { save() }
            }.padding(22)
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .onAppear { if amount.isEmpty { let c = store.doc.cost(l); amount = l.amount.isEmpty ? (c > 0 ? Money.plain(c) : "") : l.amount } }
    }
    private func save() {
        guard amount.isEmpty || Money.value(amount) != nil else { store.say("הסכום לא תקין"); return }
        guard var x = store.doc.lesson(l.id) else { dismiss(); return }
        x.paid = true; x.amount = Money.value(amount).map(Money.plain) ?? ""; x.method = method; x.note = note
        dismiss()
        withAnimation(.snappy) { store.put([x]) }
        store.celebratePaid(x)
    }
}
