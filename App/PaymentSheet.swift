import SwiftUI

/// One screen for all the money that comes in: for one lesson, for several, a part of the price, or ahead of time.
/// It opens empty, for a student, or on a payment that has to be corrected.
struct PaymentSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var sid: String
    @State private var picked: Set<String>
    @State private var amount: String
    @State private var typed: Bool
    @State private var day: Date
    @State private var method: String
    @State private var note: String
    @State private var agreed = false
    @State private var q = ""
    @State private var ask = false
    /// A second tap while the sheet is closing is not a second payment
    @State private var saved = false
    private let edit: Pay?
    /// A lesson that was marked as paid the old way, being turned into a payment
    private let old: Lesson?
    private let first: Set<String>

    init(sid: String = "", picked: Set<String> = [], edit: Pay? = nil, old: Lesson? = nil) {
        self.edit = edit; self.old = old
        let p = edit.map { Set($0.ls) } ?? picked
        first = p
        _sid = State(initialValue: edit?.sid ?? sid); _picked = State(initialValue: p)
        _amount = State(initialValue: edit.map { $0.amount > 0 ? Money.plain($0.amount) : "" } ?? ""); _typed = State(initialValue: edit != nil)
        _day = State(initialValue: edit.map { Day.date($0.date, "12:00") } ?? Store.shared.now)
        _method = State(initialValue: edit?.method ?? ""); _note = State(initialValue: edit?.note ?? "")
    }
    init(old l: Lesson, pay p: Pay?) {
        self.init(edit: p ?? Pay(id: Store.shared.payID(l), sid: l.sid, date: l.date, amount: 0, method: l.method, note: l.note, ls: [l.id]), old: l)
    }

    /// Everything as it would be without this payment
    private var base: Doc {
        var d = store.doc
        if let edit { d.pays.removeAll { $0.id == edit.id } }
        if let old, let i = d.lessons.firstIndex(where: { $0.id == old.id }) { d.lessons[i] = store.opened(d.lessons[i]).0 }
        return d
    }
    private struct Plan { var open: [Lesson], due: [String: Double], sum: Double, credit: Double, parts: [Book.Part], left: Double, over: Double, blank: Int }
    private func plan() -> Plan {
        let d = base, now = store.now, b = d.book(now)
        let open = d.lessons.filter { $0.sid == sid && (d.status($0, now: now, b) == .unpaid || first.contains($0.id)) && !$0.cx }.sorted { ($0.startKey, $0.id) < ($1.startKey, $1.id) }
        let due = Dictionary(open.map { ($0.id, d.due($0, b)) }, uniquingKeysWith: { a, _ in a })
        let sum = Doc.cents(open.filter { picked.contains($0.id) }.reduce(0) { $0 + (due[$1.id] ?? 0) })
        // The truth about the split comes from the same calculation that the whole app uses
        let (after, _) = apply(to: d, sum: sum, value: value(sum))
        let a = after.book(now)
        let left = after.lessons.filter { $0.sid == sid && after.status($0, now: now, a) == .unpaid }.reduce(0) { $0 + after.due($1, a) }
        return Plan(open: open, due: due, sum: sum, credit: b.credit[sid] ?? 0, parts: a.parts["now"] ?? [], left: Doc.cents(left), over: a.credit[sid] ?? 0,
                    blank: open.filter { picked.contains($0.id) && d.cost($0) == 0 }.count)
    }
    private func value(_ sum: Double) -> Double { typed ? Money.value(amount) ?? 0 : sum }

    /// The document with this payment in it, and the lessons that had to change
    private func apply(to d: Doc, sum: Double, value v: Double) -> (Doc, [Lesson]) {
        var d = d, changed = [Lesson]()
        let chosen = d.lessons.filter { picked.contains($0.id) }, b = d.book(store.now)
        for var l in chosen where !l.cx {
            let c = d.cost(l)
            if c == 0 {
                // No price was ever set: one lesson takes the sum as its price, otherwise it is only marked
                if chosen.count == 1 && v > 0 { l.cp = Money.plain(v) } else { l.paid = true; l.method = method }
                changed.append(l)
            } else if chosen.count == 1 && agreed && v > 0 {
                l.cp = Money.plain(Doc.cents(v + (b.got[l.id] ?? 0) + l.discount)); changed.append(l)
            }
        }
        for l in changed { if let i = d.lessons.firstIndex(where: { $0.id == l.id }) { d.lessons[i] = l } }
        if v > 0 { d.pays.append(Pay(id: "now", sid: sid, date: Day.key(day), amount: v, ls: order(d))) }
        return (d, changed)
    }
    private func order(_ d: Doc) -> [String] { d.lessons.filter { picked.contains($0.id) }.sorted { ($0.startKey, $0.id) < ($1.startKey, $1.id) }.map(\.id) }

    var body: some View {
        let s = store.doc.student(sid)
        Group {
            if let s { form(s, plan()) } else { chooser }
        }.animation(.snappy(duration: 0.28), value: picked).animation(.snappy(duration: 0.28), value: sid)
    }

    // MARK: Who paid

    private var chooser: some View {
        let find = q.trimmingCharacters(in: .whitespaces)
        let debt = Dictionary(grouping: store.unpaid, by: \.sid).mapValues { $0.reduce(0) { $0 + store.due($1) } }
        let all = store.doc.students.filter { (!$0.ar || debt[$0.id] != nil) && (find.isEmpty || $0.name.localizedCaseInsensitiveContains(find)) }.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        let owe = all.filter { debt[$0.id] != nil }, rest = all.filter { debt[$0.id] == nil }
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if store.doc.students.count > 8 { SearchBox(text: $q) }
                if !owe.isEmpty { Label2("ממתינים לתשלום") }
                ForEach(owe) { x in who(x, Money.shekel(debt[x.id] ?? 0)) }
                if !rest.isEmpty { Label2(owe.isEmpty ? "תלמידים" : "כל השאר").padding(.top, owe.isEmpty ? 0 : 8) }
                ForEach(rest) { x in who(x, store.credit(x.id) > 0 ? "יתרה \(Money.shekel(store.credit(x.id)))" : "") }
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .modifier(Pinned(title: "ממי התקבל התשלום?", sub: "", close: { dismiss() }) { Color.clear.frame(height: 1) })
    }
    private func who(_ x: Student, _ side: String) -> some View {
        Button {
            sid = x.id; picked = Set(store.unpaid.filter { $0.sid == x.id }.map(\.id))
        } label: {
            HStack(spacing: 12) {
                Avatar(id: x.id, size: 44); He(x.name).font(.he(18, .bold)).lineLimit(1); Spacer(minLength: 4)
                He(side).font(.he(17, .bold)).foregroundStyle(side.hasPrefix("₪") ? Ink.coral : Ink.green)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
            }.foregroundStyle(Ink.text).padding(11).panel(radius: 18).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }

    // MARK: The payment

    private func form(_ s: Student, _ p: Plan) -> some View {
        let v = value(p.sum), one = picked.count == 1 ? p.open.first { picked.contains($0.id) } : nil
        return ScrollView {
            VStack(spacing: 14) {
                if !p.open.isEmpty { lessons(p) }
                Card { VStack(spacing: 13) {
                    Field(title: "כמה התקבל", text: Binding(get: { typed ? amount : p.sum > 0 ? Money.plain(p.sum) : "" }, set: { amount = $0; typed = true }), keys: .decimalPad)
                    if let one, store.doc.cost(one) > 0, v > 0, abs(v - p.sum) > 0.005 {
                        Toggle(isOn: $agreed) { VStack(alignment: .leading, spacing: 0) { He("זה המחיר שסיכמנו לשיעור הזה").font(.he(16, .bold)); He("השיעור ייסגר בלי יתרה").font(.he(14)).foregroundStyle(Ink.mute) } }.tint(Ink.green)
                    }
                    split(p, v)
                } }
                Card { VStack(spacing: 13) {
                    HStack { He("התקבל בתאריך").font(.he(16, .medium)); Spacer(); DatePicker("התקבל בתאריך", selection: $day.ticking(), in: ...max(store.now, day), displayedComponents: .date).labelsHidden() }
                    MethodChips(method: $method)
                    Field(title: "הערה", text: $note)
                } }
                if edit != nil { Button("ביטול התשלום הזה", role: .destructive) { ask = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44).buttonStyle(PressStyle()).padding(.top, 10) }
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .modifier(Pinned(title: edit == nil ? "רישום תשלום" : "תיקון תשלום", sub: s.name, close: { dismiss() }) {
            Big(edit == nil ? "רשום תשלום" : "שמור שינויים", icon: "checkmark", quiet: true) { save(s, p) }
        })
        .confirmationDialog("לבטל את התשלום? השיעורים שהוא כיסה יחזרו לרשימת הממתינים", isPresented: $ask, titleVisibility: .visible) {
            Button("בטל את התשלום", role: .destructive) {
                let before = store.doc
                dismiss()
                withAnimation(.snappy) {
                    if let old, let l = store.doc.lesson(old.id) { store.record([], lessons: [store.opened(l).0]) } else if let edit { store.removePay(edit.id) }
                }
                store.say("התשלום בוטל", Store.Act(title: "ביטול") { store.undo(before) }); Buzz.shared.play(.removed)
            }
        }
    }

    private func lessons(_ p: Plan) -> some View {
        Card(pad: 0) { VStack(spacing: 0) {
            HStack {
                He(p.open.count == 1 ? "עבור השיעור" : "עבור אילו שיעורים?").font(.he(17, .bold)); Spacer()
                if p.open.count > 1 { Button(picked.count == p.open.count ? "נקה" : "בחר הכל") { picked = picked.count == p.open.count ? [] : Set(p.open.map(\.id)); agreed = false }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).buttonStyle(PressStyle()) }
            }.padding(.horizontal, 16).padding(.top, 8)
            ForEach(p.open) { l in
                let on = picked.contains(l.id), due = p.due[l.id] ?? 0, cost = base.cost(l)
                Rectangle().fill(Ink.line).frame(height: 1)
                Button { if on { picked.remove(l.id) } else { picked.insert(l.id) }; agreed = false } label: {
                    HStack(spacing: 11) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(on ? Ink.green : Ink.mute)
                        VStack(alignment: .leading, spacing: 0) {
                            He(Day.full(l.date)).font(.he(16, .medium)).foregroundStyle(Ink.text)
                            He(due < cost && cost > 0 ? "כבר שולמו \(Money.shekel(cost - due)) מתוך \(Money.shekel(cost))" : l.hours).font(.he(14)).foregroundStyle(Ink.mute)
                        }
                        Spacer(minLength: 4)
                        He(cost == 0 ? "ללא מחיר" : Money.shekel(due)).font(.he(17, .bold)).foregroundStyle(on ? Ink.text : Ink.mute)
                    }.padding(.horizontal, 16).frame(minHeight: 56).contentShape(Rectangle())
                }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
            }
        } }
    }

    /// Says in words what this sum will do
    @ViewBuilder private func split(_ p: Plan, _ v: Double) -> some View {
        let names = Dictionary(store.doc.lessons.map { ($0.id, Day.short($0.date)) }, uniquingKeysWith: { a, _ in a })
        VStack(alignment: .leading, spacing: 5) {
            if p.parts.count > 1 || p.parts.contains(where: { !picked.contains($0.lesson) }) {
                ForEach(p.parts, id: \.lesson) { x in HStack { He("לשיעור של \(names[x.lesson] ?? "")").foregroundStyle(Ink.mute); Spacer(); He(Money.shekel(x.sum)) }.font(.he(15, .medium)) }
            }
            if v > 0 || p.credit > 0 {
                HStack(spacing: 7) {
                    Image(systemName: p.left > 0 ? "clock.fill" : "checkmark.circle.fill")
                    He(p.left > 0 ? "אחרי התשלום יישאר חוב של \(Money.shekel(p.left))" : p.over > 0 ? "\(Money.shekel(p.over)) יישמרו לשיעור הבא" : "אחרי התשלום הכל סגור").fixedSize(horizontal: false, vertical: true)
                }.font(.he(15, .bold)).foregroundStyle(p.left > 0 ? Ink.coral : Ink.green)
            }
            if p.blank > 1 || p.blank == 1 && picked.count > 1 { He(p.blank == 1 ? "שיעור אחד בלי מחיר יסומן כשולם" : "\(p.blank) שיעורים בלי מחיר יסומנו כשולמו").font(.he(14)).foregroundStyle(Ink.orange) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save(_ s: Student, _ p: Plan) {
        if typed && !amount.isEmpty { guard let x = Money.value(amount), x >= 0 else { store.fail("הסכום לא תקין"); return } }
        let v = Doc.cents(value(p.sum))
        guard v > 0 || p.blank > 0 else { store.fail("כמה התקבל?"); return }
        guard !saved else { return }
        saved = true
        var (_, changed) = apply(to: base, sum: p.sum, value: v)
        // The old mark on the lesson gives way to the payment
        if let old, !changed.contains(where: { $0.id == old.id }), let l = base.lesson(old.id) { changed.append(l) }
        var pays = [Pay]()
        if v > 0 {
            let ls = order(base)
            var x = edit ?? Pay(sid: s.id, date: "", amount: 0)
            if edit == nil, ls.count == 1, let l = store.doc.lesson(ls[0]) { x.id = store.payID(l) }
            x.date = Day.key(day); x.amount = v; x.method = method; x.note = note.trimmingCharacters(in: .whitespacesAndNewlines); x.ls = ls
            pays = [x]
        }
        dismiss()
        withAnimation(.snappy) { store.record(pays, lessons: changed) }
        if v == 0, let edit, old == nil { store.removePay(edit.id) }
        if edit == nil { store.cheer(s.name, v) } else { store.say("נשמר"); Buzz.shared.play(.placed) }
    }
}

/// After a lesson: how long it really was, what to charge, and what was learned
struct WrapSheet: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @Environment(\.dismiss) private var dismiss
    @State private var l: Lesson
    /// The length to charge for. It follows the real times until he picks one himself.
    @State private var charge: Int
    @State private var picked: Bool
    private let first: Lesson
    init(_ l: Lesson) { first = l; _l = State(initialValue: l); _charge = State(initialValue: Int(l.bm) ?? l.proposed); _picked = State(initialValue: !l.bm.isEmpty) }

    var body: some View {
        let extra = l.taught - l.length
        ScrollView {
            VStack(spacing: 14) {
                Card { VStack(spacing: 12) {
                    row("התחיל", Binding(get: { l.start }, set: { let e = l.finish, old = l.taught; l.ts = Day.time($0); l.te = Day.time(e); fit(); Buzz.shared.length(old, l.taught) }), Day.date(l.date, "00:00")...Day.date(l.date, "23:58"))
                    row("הסתיים", Binding(get: { l.finish }, set: { let old = l.taught; l.te = Day.time($0); fit(); Buzz.shared.length(old, l.taught) }), l.start.addingTimeInterval(60)...Day.date(l.date, "23:59"))
                    if l.start != l.planStart || l.finish != l.planEnd {
                        Button { withAnimation(.snappy) { l.ts = l.time; l.te = Day.time(l.planEnd); fit() } } label: { He("התחיל והסתיים בזמן המתוכנן").font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(PressStyle())
                    }
                    HStack { He("משך בפועל").font(.he(17, .medium)); Spacer(); He(Day.span(l.taught)).font(.he(20, .black)) }
                    if extra != 0 { He(extra > 0 ? "\(extra) דק׳ יותר מהמתוכנן" : "\(-extra) דק׳ פחות מהמתוכנן").font(.he(14, .medium)).foregroundStyle(extra > 0 ? Ink.orange : Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
                } }
                Card { VStack(alignment: .leading, spacing: 10) {
                    He("לכמה זמן לחייב?").font(.he(17, .bold))
                    HStack(spacing: 8) { ForEach(l.charges, id: \.self) { n in option(n) } }
                    if Money.value(l.cp) != nil { He("לשיעור הזה נקבע מחיר קבוע, והוא לא משתנה לפי המשך.").font(.he(14)).foregroundStyle(Ink.mute) }
                } }
                NoteCard(l: $l)
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .modifier(Pinned(title: "סיכום השיעור", sub: "\(store.name(l)) · \(Day.near(l.date, now: store.now))", close: { dismiss() }) {
            Big("אישור החיוב\(sum(charge) > 0 ? " · \(Money.shekel(sum(charge)))" : "")", icon: "checkmark", quiet: true) { save() }
        })
    }
    private func option(_ n: Int) -> some View {
        let on = charge == n
        return Button { picked = true; Buzz.shared.play(.tick); withAnimation(.snappy) { charge = n } } label: {
            VStack(spacing: 1) {
                He(Day.long(n)).font(.he(16, .bold)); if sum(n) > 0 { He(Money.shekel(sum(n))).font(.he(14, .medium)).opacity(0.85) }
                if n == l.proposed { He("מתאים").font(.he(11, .bold)).foregroundStyle(on ? Ink.onAccent : Ink.green) }
            }.foregroundStyle(on ? Ink.onAccent : Ink.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 66)
                .background(on ? Ink.accent : Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(PressStyle(quiet: true)).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func sum(_ n: Int) -> Double { var x = l; x.bm = String(n); x.ba = false; return store.doc.cost(x) }
    private func fit() { if !picked { withAnimation(.snappy) { charge = l.proposed } } }
    private func row(_ t: String, _ v: Binding<Date>, _ range: ClosedRange<Date>) -> some View {
        HStack { He(t).font(.he(17, .medium)); Spacer(); DatePicker(t, selection: v, in: range, displayedComponents: .hourAndMinute).labelsHidden() }
    }
    /// After the charge, straight to the payment, if one is still missing
    private func save() {
        withAnimation(.snappy) { store.approve(l, charge) }
        Buzz.shared.play(.placed); store.say("החיוב אושר")
        if let x = store.doc.lesson(l.id), !store.covered(x), store.due(x) > 0 { ui.sheet = .pay(l.id) } else { dismiss() }
    }
}

/// What was learned, if he wants to write it
struct NoteCard: View {
    @Binding var l: Lesson
    var body: some View {
        Card { VStack(alignment: .leading, spacing: 10) {
            area("מה למדנו (לא חובה)", $l.ln)
        } }
    }
    private func area(_ t: String, _ v: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            He(t).font(.he(15, .bold))
            TextField("", text: v, axis: .vertical).lineLimit(1...8).font(.he(17)).padding(13).background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).accessibilityLabel(t)
        }
    }
}
