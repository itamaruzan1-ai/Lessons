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
        let paid = entries
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Head(title: "תשלומים", wide: wide)
                if wide { HStack(alignment: .top, spacing: 22) { VStack(spacing: 14) { list(wait, paid) }.frame(maxWidth: .infinity); chart(paid).frame(maxWidth: 400) } }
                else { list(wait, paid); if done && !paid.isEmpty { chart(paid) } }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 170)
        }.scrollIndicators(.hidden)
    }

    @ViewBuilder private func list(_ wait: [Lesson], _ paid: [Entry]) -> some View {
        Choice(value: $done, options: [(false, "ממתינים"), (true, "שולמו")])
        if !done {
            if wait.isEmpty { Empty(art: "empty-payments", title: "הכל שולם", text: "אין שיעורים שממתינים לתשלום") }
            else {
                let sum = wait.reduce(0) { $0 + store.due($1) }
                Banner(title: "ממתין לתשלום", value: Money.shekel(sum), sub: wait.count == 1 ? "שיעור אחד" : "\(wait.count) שיעורים, \(Set(wait.map(\.sid)).count) תלמידים", art: "wallet-waiting", fill: Ink.sunset).rise(0)
                ForEach(Array(debts(wait).enumerated()), id: \.element.id) { i, d in DebtCard(d: d, open: open == d.id) { withAnimation(.snappy(duration: 0.3)) { open = open == d.id ? "" : d.id } }.rise(i).transition(.move(edge: .leading).combined(with: .opacity)) }
            }
        } else if paid.isEmpty { Empty(icon: "tray", title: "עוד אין תשלומים", text: "שיעור שתסמן כשולם יופיע כאן") }
        else {
            Banner(title: "שולם עד היום", value: Money.shekel(paid.reduce(0) { $0 + ($1.sum ?? 0) }), sub: "\(paid.count) תשלומים. " + "לחיצה על תלמיד מציגה את כל התשלומים שלו", art: "paid").rise(0)
            ledger(paid)
        }
    }

    /// Every sum that came in: payments, and lessons that were marked as paid before there were payments
    private struct Entry: Identifiable { var id: String, sid: String, date: String, sum: Double?, line: String, sheet: Sheet }
    private var entries: [Entry] {
        let days = Dictionary(store.doc.lessons.map { ($0.id, Day.short($0.date)) }, uniquingKeysWith: { a, _ in a })
        var a = store.doc.lessons.filter { $0.paid && !$0.cx }.map { l in
            Entry(id: l.id, sid: l.sid, date: l.date, sum: Money.value(l.amount), line: [l.hours, l.method].filter { !$0.isEmpty }.joined(separator: " · "), sheet: .fixPay(l.id))
        }
        for p in store.doc.pays {
            let parts = store.book.parts[p.id] ?? [], given = parts.reduce(0) { $0 + $1.sum }
            var t = [String]()
            if !parts.isEmpty { t.append((parts.count == 1 ? "על השיעור של " : "על ") + parts.map { days[$0.lesson] ?? "" }.joined(separator: ", ")) }
            if p.amount - given > 0.005 { t.append("\(Money.shekel(Doc.cents(p.amount - given))) ביתרה") }
            if !p.method.isEmpty { t.append(p.method) }
            a.append(Entry(id: p.id, sid: p.sid, date: p.date, sum: p.amount, line: t.joined(separator: " · "), sheet: .payment(p.id)))
        }
        return a.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
    }

    /// The largest debt first
    private func debts(_ wait: [Lesson]) -> [Debt] {
        Dictionary(grouping: wait, by: \.sid).map { Debt(id: $0.key, lessons: $0.value, sum: $0.value.reduce(0) { $0 + store.due($1) }) }
            .sorted { ($0.sum, $1.id) > ($1.sum, $0.id) }
    }

    @ViewBuilder private func ledger(_ paid: [Entry]) -> some View {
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
                            He(Money.shekel(a.reduce(0) { $0 + ($1.sum ?? 0) })).font(.he(18, .bold)).foregroundStyle(Ink.accent)
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute).rotationEffect(.degrees(on ? 180 : 0))
                        }.padding(14).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                    if on {
                        ForEach(a) { x in
                            Rectangle().fill(Ink.line).frame(height: 1)
                            Button { ui.sheet = x.sheet } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 0) { He("\(Day.full(x.date)).\(String(x.date.prefix(4)))").font(.he(16, .medium)); He(x.line).font(.he(14)).foregroundStyle(Ink.mute).lineLimit(2) }
                                    Spacer(minLength: 4)
                                    He(x.sum.map(Money.shekel) ?? "ללא סכום").font(.he(16, .bold)).foregroundStyle(Ink.accent)
                                    Image(systemName: "pencil").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
                                }.padding(.horizontal, 16).padding(.vertical, 10).contentShape(Rectangle())
                            }.buttonStyle(PressStyle()).accessibilityHint("תיקון או ביטול התשלום")
                        }
                    }
                }
            }
        }
    }
    private func nameOf(_ id: String) -> String { store.doc.student(id)?.name ?? "תלמיד נמחק" }

    private struct Bar: Identifiable { var id: String, label: String, sum: Double }
    private func bars() -> [Bar] {
        let base = Day.date(String(store.today.prefix(7)) + "-01", "12:00")
        return (0..<6).reversed().map { back in
            let k = String(Day.key(Day.cal.date(byAdding: .month, value: -back, to: base)!).prefix(7))
            return Bar(id: k, label: String(Day.months[(Int(k.suffix(2)) ?? 1) - 1].prefix(3)), sum: store.doc.lessons.filter { $0.date.hasPrefix(k) }.reduce(0) { $0 + store.received($1) })
        }
    }
    private func chart(_ paid: [Entry]) -> some View {
        let b = bars(), this = b.last?.sum ?? 0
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
                            let part = Doc.cents(d.lessons.reduce(0) { $0 + store.received($1) })
                            if part > 0 { He("כבר שולמו \(Money.shekel(part))").font(.he(14, .medium)).foregroundStyle(Ink.green) }
                        }
                        Spacer(minLength: 4)
                        He(d.sum > 0 ? Money.shekel(d.sum) : "ללא מחיר").font(.he(d.sum > 0 ? 22 : 15, .black)).foregroundStyle(d.sum > 0 ? Ink.coral : Ink.mute).contentTransition(.numericText())
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute).rotationEffect(.degrees(open ? 180 : 0))
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle())
                if open { VStack(spacing: 0) { ForEach(d.lessons) { l in Rectangle().fill(Ink.line).frame(height: 1); LessonRow(l: l, showDate: true, named: false) } } }
                Button { ui.sheet = .settle(d.id) } label: { label("רישום תשלום", "checkmark").modifier(TealPill(radius: 14)) }.buttonStyle(PressStyle())
                if let s {
                    HStack(spacing: 9) {
                        remind(s)
                        Button { ui.sheet = .slip(d.id) } label: { label("סיכום להורה", "photo").foregroundStyle(Ink.text).background(Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous)) }.buttonStyle(PressStyle())
                    }
                }
            }
        }
    }

    private var age: String {
        let n = Day.gap(d.lessons[0].date, store.today)
        return n == 0 ? "מהיום" : n == 1 ? "ממתין יום אחד" : n == 2 ? "ממתין יומיים" : "ממתין \(n) ימים"
    }
    private func label(_ t: String, _ icon: String) -> some View {
        HStack(spacing: 7) { Glyph(name: icon, size: 14); He(t) }.font(.he(16, .bold)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 46)
    }
    /// Opens WhatsApp with a ready message. Nothing is sent until he presses send there.
    @ViewBuilder private func remind(_ s: Student) -> some View {
        let student = Phone.whatsapp(s.phone, text: message(s)), parent = Phone.whatsapp(s.pph, text: message(s))
        let face = label("תזכורת", "whatsapp").background(Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).foregroundStyle(Ink.text)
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
        }
    }
}
