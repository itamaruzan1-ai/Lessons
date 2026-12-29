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
        Choice(value: $done, options: [(false, "ממתינים"), (true, "שולמו")])
        if !done {
            if wait.isEmpty { Empty(art: "empty-payments", title: "הכל שולם", text: "אין שיעורים שממתינים לתשלום") }
            else {
                let sum = wait.reduce(0) { $0 + store.doc.cost($1) }
                Banner(title: "ממתין לתשלום", value: Money.shekel(sum), sub: wait.count == 1 ? "שיעור אחד" : "\(wait.count) שיעורים, \(Set(wait.map(\.sid)).count) תלמידים", art: "wallet-waiting", fill: Ink.sunset).rise(0)
                ForEach(Array(debts(wait).enumerated()), id: \.element.id) { i, d in DebtCard(d: d, open: open == d.id) { withAnimation(.snappy(duration: 0.3)) { open = open == d.id ? "" : d.id } }.rise(i).transition(.move(edge: .leading).combined(with: .opacity)) }
            }
        } else if paid.isEmpty { Empty(icon: "tray", title: "עוד אין תשלומים", text: "שיעור שתסמן כשולם יופיע כאן") }
        else {
            Banner(title: "שולם עד היום", value: "\(paid.count) שיעורים", sub: "לחיצה על תלמיד מציגה את כל התשלומים שלו", art: "paid").rise(0)
            ledger(paid)
        }
    }

    /// The largest debt first
    private func debts(_ wait: [Lesson]) -> [Debt] {
        Dictionary(grouping: wait, by: \.sid).map { Debt(id: $0.key, lessons: $0.value, sum: $0.value.reduce(0) { $0 + store.doc.cost($1) }) }
            .sorted { ($0.sum, $1.id) > ($1.sum, $0.id) }
    }

    @ViewBuilder private func ledger(_ paid: [Lesson]) -> some View {
        let groups = Dictionary(grouping: paid, by: \.sid).sorted { nameOf($0.key).localizedCompare(nameOf($1.key)) == .orderedAscending }
        ForEach(groups, id: \.key) { id, a in
            let on = open == id
            Card(pad: 0) {
                VStack(spacing: 0) {
                    Button { withAnimation(.snappy(duration: 0.3)) { open = on ? "" : id } } label: {
                        HStack(spacing: 12) {
                            Avatar(id: id)
                            VStack(alignment: .leading, spacing: 0) { He(nameOf(id)).font(.he(18, .bold)); He(a.count == 1 ? "תשלום אחד" : "\(a.count) תשלומים").font(.he(14)).foregroundStyle(Ink.mute) }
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
                                    VStack(alignment: .leading, spacing: 0) { He("\(Day.full(l.date)).\(String(l.date.prefix(4)))").font(.he(16, .medium)); He("\(l.hours)\(l.method.isEmpty ? "" : " · " + l.method)").font(.he(14)).foregroundStyle(Ink.mute) }
                                    Spacer()
                                    He(Money.value(l.amount).map(Money.shekel) ?? "ללא סכום").font(.he(16, .bold)).foregroundStyle(Ink.accent)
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
                    He("שולם על שיעורי החודש").font(.he(15)).foregroundStyle(Ink.mute)
                    He(Money.shekel(this)).font(.he(30, .black)).foregroundStyle(Ink.green).contentTransition(.numericText())
                }
                Chart(b) { x in
                    BarMark(x: .value("חודש", x.label), y: .value("סכום", x.sum), width: .ratio(0.62))
                        .foregroundStyle(x.id == b.last?.id ? Ink.green : Ink.accent.opacity(0.55)).cornerRadius(6)
                        .annotation(position: .top) { if x.sum > 0 { He(Money.plain(x.sum.rounded())).font(.he(12, .medium)).foregroundStyle(Ink.mute) } }
                }
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks { v in AxisValueLabel { if let s = v.as(String.self) { He(s).font(.he(13)).foregroundStyle(Ink.mute) } } } }
                .frame(height: 170)
                He("לפי חודש השיעור, בשקלים").font(.he(13)).foregroundStyle(Ink.mute)
            }
        }
    }
}

struct Debt: Identifiable { var id: String, lessons: [Lesson], sum: Double }

/// One student, everything he owes, and the two things one does about it
struct DebtCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let d: Debt, open: Bool, toggle: () -> Void

    var body: some View {
        let s = store.doc.student(d.id), name = s?.name ?? "תלמיד נמחק"
        Card(pad: 14) {
            VStack(spacing: 12) {
                Button(action: toggle) {
                    HStack(spacing: 12) {
                        Avatar(id: d.id)
                        VStack(alignment: .leading, spacing: 0) {
                            He(name).font(.he(18, .bold)).lineLimit(1)
                            He(d.lessons.count == 1 ? "\(Day.full(d.lessons[0].date))" : "\(d.lessons.count) שיעורים, מ-\(Day.short(d.lessons[0].date))").font(.he(14)).foregroundStyle(Ink.mute)
                            He(age).font(.he(14, .medium)).foregroundStyle(Ink.mute)
                        }
                        Spacer(minLength: 4)
                        He(d.sum > 0 ? Money.shekel(d.sum) : "ללא מחיר").font(.he(d.sum > 0 ? 22 : 15, .black)).foregroundStyle(d.sum > 0 ? Ink.coral : Ink.mute).contentTransition(.numericText())
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute).rotationEffect(.degrees(open ? 180 : 0))
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle())
                if open { VStack(spacing: 0) { ForEach(d.lessons) { l in Rectangle().fill(Ink.line).frame(height: 1); LessonRow(l: l, showDate: true, named: false) } } }
                HStack(spacing: 9) {
                    Button { ui.sheet = d.lessons.count == 1 || s == nil ? .pay(d.lessons[0].id) : .settle(d.id) } label: { label(d.lessons.count == 1 ? "סמן כשולם" : "סמן הכל כשולם", "checkmark").modifier(TealPill(radius: 14)) }.buttonStyle(PressStyle())
                    if let s { remind(s) }
                }
            }
        }
    }

    private var age: String {
        let n = Day.gap(d.lessons[0].date, store.today)
        return n == 0 ? "מהיום" : n == 1 ? "ממתין יום אחד" : n == 2 ? "ממתין יומיים" : "ממתין \(n) ימים"
    }
    private func label(_ t: String, _ icon: String) -> some View {
        HStack(spacing: 7) { Image(systemName: icon).font(.system(size: 14, weight: .bold)); He(t) }.font(.he(16, .bold)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 46)
    }
    /// Opens WhatsApp with a ready message. Nothing is sent until he presses send there.
    @ViewBuilder private func remind(_ s: Student) -> some View {
        let student = Phone.whatsapp(s.phone, text: message(s)), parent = Phone.whatsapp(s.pph, text: message(s))
        let face = label("תזכורת", "message.fill").background(Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).foregroundStyle(Ink.text)
        if let student, let parent {
            Menu { Link("אל \(s.parent.isEmpty ? "ההורה" : s.parent)", destination: parent); Link("אל התלמיד", destination: student) } label: { face }
        } else if let u = parent ?? student { Link(destination: u) { face }.buttonStyle(PressStyle()) }
        else { Button { ui.sheet = .student(s.id) } label: { label("הוסף טלפון", "phone.badge.plus").background(Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).foregroundStyle(Ink.mute) }.buttonStyle(PressStyle()) }
    }
    private func message(_ s: Student) -> String {
        let days = d.lessons.map { Day.short($0.date) }.joined(separator: ", ")
        let what = d.lessons.count == 1 ? "על השיעור של \(s.name) בתאריך \(days)" : "על \(d.lessons.count) שיעורים של \(s.name) (\(days))"
        return "היי, תזכורת קטנה לגבי התשלום \(what)" + (d.sum > 0 ? ", סה״כ \(Money.plain(d.sum)) ש״ח" : "") + ". תודה!"
    }
}

struct SettleSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let s: Student
    @State private var method = ""
    var body: some View {
        let a = store.unpaid.filter { $0.sid == s.id }, sum = a.reduce(0) { $0 + store.doc.cost($1) }, blank = a.filter { store.doc.cost($0) == 0 }.count
        ScrollView {
            VStack(spacing: 18) {
                Avatar(id: s.id, size: 64)
                VStack(spacing: 0) { He(s.name).font(.he(23, .black)); He(Money.shekel(sum)).font(.he(40, .black)).foregroundStyle(Ink.green) }
                Card { VStack(spacing: 9) { ForEach(a) { l in HStack { He("\(Day.full(l.date)) · \(l.hours)").font(.he(15)); Spacer(); He(store.doc.cost(l) > 0 ? Money.shekel(store.doc.cost(l)) : "ללא מחיר").font(.he(16, .bold)) } } } }
                if blank > 0 { He(blank == 1 ? "שיעור אחד יסומן כשולם בלי סכום" : "\(blank) שיעורים יסומנו כשולמו בלי סכום").font(.he(14)).foregroundStyle(Ink.orange) }
                VStack(spacing: 8) { Label2("אופן תשלום"); MethodChips(method: $method) }
                Big(a.count == 1 ? "סמן כשולם" : "סמן \(a.count) שיעורים כשולמו", icon: "checkmark", tint: Ink.green) {
                    dismiss()
                    withAnimation(.snappy) { store.payAll(a.map(\.id), method: method) }
                    store.cheer(s.name, sum)
                }.disabled(a.isEmpty)
                He("שילם סכום אחר? פתח את הרשימה בכרטיס שלו וסמן כל שיעור בנפרד.").font(.he(14)).foregroundStyle(Ink.mute).multilineTextAlignment(.center)
            }.padding(22).padding(.top, 10)
        }.presentationDragIndicator(.visible)
    }
}

struct Total: View {
    let lessons: [Lesson]
    var body: some View {
        let missing = lessons.filter { Money.value($0.amount) == nil }.count
        VStack(alignment: .trailing, spacing: 0) {
            He(Money.shekel(lessons.compactMap { Money.value($0.amount) }.reduce(0, +))).font(.he(18, .bold)).foregroundStyle(Ink.accent)
            if missing > 0 { He("\(missing) ללא סכום").font(.he(12)).foregroundStyle(Ink.mute) }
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
                    He(m).font(.he(16, method == m ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, minHeight: 46)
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
                    Avatar(id: l.sid, size: 64)
                    He(store.name(l)).font(.he(23, .black)).padding(.top, 6)
                    He("\(Day.full(l.date)) · \(l.hours)").font(.he(15)).foregroundStyle(Ink.mute)
                }
                Field(title: "כמה שולם", text: $amount, keys: .decimalPad)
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
