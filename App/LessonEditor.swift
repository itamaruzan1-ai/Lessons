import SwiftUI

struct LessonEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @Environment(\.dismiss) private var dismiss
    @State private var l: Lesson
    @State private var manual: Bool
    @State private var pickStudent: Bool
    @State private var weeks = 1
    @State private var askDelete = false
    @State private var askLeave = false
    @State private var amountTouched: Bool
    private let first: Lesson, isNew: Bool, payment: Bool

    init(_ x: Lesson, isNew: Bool, payment: Bool = false) {
        var y = x; y.end = x.endTime
        first = y; self.isNew = isNew; self.payment = payment
        _l = State(initialValue: y); _manual = State(initialValue: !y.cp.isEmpty)
        _pickStudent = State(initialValue: isNew && y.sid.isEmpty); _amountTouched = State(initialValue: !y.amount.isEmpty)
    }
    private var changed: Bool { l != first }

    private var start: Binding<Date> { Binding(get: { l.start }, set: { d in
        let len = l.length
        var m = Day.minutes(Day.time(d))
        m = min(m, 23 * 60 + 58)
        l.date = Day.key(d); l.time = Day.clock(m); l.end = Day.clock(min(m + len, 23 * 60 + 59))
        refresh()
    }) }
    private var end: Binding<Date> { Binding(get: { l.finish }, set: { l.end = Day.time($0); refresh() }) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                SheetTitle(payment ? "הוספת תשלום" : isNew ? "שיעור חדש" : "עריכת שיעור") { leave() }
                who
                when
                VStack(spacing: 8) { Label2("מיקום"); Choice(value: Binding(get: { l.mode }, set: { l.mode = $0; refresh() }), options: [("home", "🏠 פרונטלי בבית"), ("zoom", "💻 זום")]) }
                cost
                if isNew && !payment { again }
                if !isNew || payment { pay }
                if let c = store.clash(l), !l.cx, !l.sid.isEmpty {
                    Label("באותו זמן יש שיעור עם \(store.name(c)) (\(c.time)–\(c.endTime))", systemImage: "exclamationmark.triangle.fill").font(.he(15, .medium)).foregroundStyle(Ink.orange).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
                }
                Big("שמור", icon: "checkmark") { save() }
                if !isNew { Button("מחיקת השיעור", role: .destructive) { askDelete = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44) }
            }.padding(20).animation(.snappy(duration: 0.28), value: l).animation(.snappy(duration: 0.28), value: pickStudent)
        }
        .scrollDismissesKeyboard(.interactively).interactiveDismissDisabled(changed)
        .confirmationDialog("למחוק את השיעור?", isPresented: $askDelete, titleVisibility: .visible) { Button("מחק", role: .destructive) { dismiss(); withAnimation { store.removeLesson(first.id) }; store.say("נמחק") } }
        .confirmationDialog("לשמור את השינויים בשיעור?", isPresented: $askLeave, titleVisibility: .visible) { Button("שמור") { save() }; Button("צא בלי לשמור", role: .destructive) { dismiss() } }
    }

    // MARK: Parts

    @ViewBuilder private var who: some View {
        let s = store.doc.student(l.sid)
        VStack(alignment: .leading, spacing: 10) {
            if !l.sid.isEmpty {
                Button { pickStudent.toggle() } label: {
                    HStack(spacing: 12) { Avatar(name: s?.name ?? "?", size: 50); Text(s?.name ?? "תלמיד נמחק").font(.he(23, .black)); Spacer(); Text(pickStudent ? "סגור" : "החלפה").font(.he(15, .medium)).foregroundStyle(Ink.accent) }.contentShape(Rectangle())
                }.buttonStyle(PressStyle())
            } else { Label2("תלמיד") }
            if pickStudent {
                Flow(spacing: 8) { ForEach(store.doc.students.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }) { x in
                    Chip(text: x.name, on: x.id == l.sid) { l.sid = x.id; if isNew { l.mode = x.dm }; pickStudent = false; refresh() }
                } }
            }
            if let s, !isNew {
                if !s.phone.isEmpty { Contact(title: "התלמיד", phone: s.phone) }
                if !s.pph.isEmpty { Contact(title: s.parent.isEmpty ? "הורה" : "הורה · " + s.parent, phone: s.pph) }
                if l.isZoom, !s.zl.isEmpty, let u = URL(string: s.zl) { Link(destination: u) { Label("פתח זום", systemImage: "video.fill").font(.he(17, .bold)).frame(maxWidth: .infinity, minHeight: 48).background(Ink.palette("7").opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous)) } }
            }
        }
    }

    private var when: some View {
        Card { VStack(spacing: 12) {
            HStack { Text(Day.near(l.date, now: store.now) == "יום " + Day.names[Day.weekday(l.date)] ? Day.near(l.date, now: store.now) : "\(Day.near(l.date, now: store.now)), יום \(Day.names[Day.weekday(l.date)])").font(.he(17, .bold)).foregroundStyle(Ink.accent); Spacer(); DatePicker("תאריך", selection: start, displayedComponents: .date).labelsHidden() }
            HStack {
                VStack(alignment: .leading, spacing: 4) { Text("משעה").font(.he(14)).foregroundStyle(Ink.mute); DatePicker("משעה", selection: start, displayedComponents: .hourAndMinute).labelsHidden() }
                Spacer()
                VStack(alignment: .leading, spacing: 4) { Text("עד שעה").font(.he(14)).foregroundStyle(Ink.mute); DatePicker("עד שעה", selection: end, in: l.start.addingTimeInterval(60)...Day.date(l.date, "23:59"), displayedComponents: .hourAndMinute).labelsHidden() }
            }
            HStack(spacing: 8) { ForEach([(60, "רגיל"), (90, "שעה וחצי"), (120, "כפול")], id: \.0) { n, t in
                Chip(text: t, on: l.length == n) { let m = Day.minutes(l.time) + n; if m <= 1439 { l.end = Day.clock(m); refresh() } else { store.say("השיעור צריך להסתיים באותו יום") } }.frame(maxWidth: .infinity)
            } }
        } }
    }

    @ViewBuilder private var cost: some View {
        let list = store.doc.listPrice(l)
        if !l.sid.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Money.value(l.cp) != nil ? "מחיר ידני" : "מחיר לפי המחירון").font(.he(14)).foregroundStyle(Ink.mute)
                        Text(list == 0 && Money.value(l.cp) == nil ? "לא הוגדר מחיר" : Money.shekel(Money.value(l.cp) ?? list)).font(.he(24, .black)).contentTransition(.numericText())
                    }
                    Spacer()
                    Button(manual ? "לפי המחירון" : "שינוי מחיר") { withAnimation(.snappy) { manual.toggle(); if !manual { l.cp = ""; refresh() } } }.font(.he(15, .bold)).frame(minHeight: 44)
                }
                if manual { Field(title: "מחיר לשיעור הזה (₪)", text: Binding(get: { l.cp }, set: { l.cp = $0; refresh() }), keys: .decimalPad) }
                if l.units > 1 && Money.value(l.cp) == nil && list > 0 { Text("\(l.units) שיעורים × \(Money.shekel(list / Double(l.units)))").font(.he(14)).foregroundStyle(Ink.mute) }
            }
        }
    }

    private var again: some View {
        Card { VStack(spacing: 6) {
            Stepper(value: $weeks, in: 1...26) { VStack(alignment: .leading, spacing: 0) {
                Text("חזרה שבועית").font(.he(17, .bold))
                Text(weeks == 1 ? "שיעור אחד בלבד" : "\(weeks) שבועות, עד \(Day.short(Day.add(l.date, 7 * (weeks - 1))))").font(.he(14)).foregroundStyle(Ink.mute).contentTransition(.numericText())
            } }
        } }
    }

    private var pay: some View {
        Card { VStack(spacing: 14) {
            if !payment { Toggle(isOn: $l.cx) { Text("השיעור בוטל").font(.he(17, .medium)) }.tint(Ink.orange) }
            if !l.cx {
                Toggle(isOn: Binding(get: { l.paid }, set: { l.paid = $0; refresh() })) { Text("שולם").font(.he(17, .bold)) }.tint(Ink.green)
                if l.paid {
                    Field(title: "כמה שולם (₪)", text: Binding(get: { l.amount }, set: { l.amount = $0; amountTouched = true }), keys: .decimalPad)
                    MethodChips(method: $l.method)
                    Field(title: "הערה", text: $l.note)
                }
            }
        } }
    }

    // MARK: Actions

    /// Keeps the suggested amount up to date until it is typed by hand
    private func refresh() {
        guard l.paid, !amountTouched else { return }
        let c = store.doc.cost(l); l.amount = c > 0 ? Money.plain(c) : ""
    }
    private func leave() { if changed && !(isNew && l.sid.isEmpty) { askLeave = true } else { dismiss() } }
    private func save() {
        guard store.doc.student(l.sid) != nil else { store.say("בחר תלמיד"); withAnimation { pickStudent = true }; return }
        guard l.cp.isEmpty || Money.value(l.cp) != nil else { store.say("המחיר לא תקין"); return }
        guard !l.paid || l.amount.isEmpty || Money.value(l.amount) != nil else { store.say("הסכום לא תקין"); return }
        guard Day.minutes(l.end) > Day.minutes(l.time) else { store.say("שעת הסיום צריכה להיות אחרי ההתחלה"); return }
        var x = l
        if x.paid && x.amount.isEmpty && !amountTouched { let c = store.doc.cost(x); x.amount = c > 0 ? Money.plain(c) : "" }
        if !x.paid { x.amount = ""; x.method = ""; x.note = "" }
        var all = [x]
        if isNew && !payment { for w in 1..<max(1, weeks) { var y = x; y.id = UUID().uuidString.lowercased(); y.date = Day.add(x.date, 7 * w); all.append(y) } }
        dismiss()
        withAnimation(.snappy) { store.put(all); ui.day = x.date; ui.month = x.date }
        if x.paid && !first.paid || payment { store.celebratePaid(x) } else { store.say(all.count > 1 ? "נקבעו \(all.count) שיעורים" : "נשמר") }
    }
}

/// Chips that wrap to new lines
struct Flow: Layout {
    var spacing: CGFloat = 8
    private func rows(_ w: CGFloat, _ v: Subviews) -> [(CGPoint, CGSize)] {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, out: [(CGPoint, CGSize)] = []
        for s in v {
            let z = s.sizeThatFits(ProposedViewSize(width: w, height: nil))
            if x > 0 && x + z.width > w { x = 0; y += h + spacing; h = 0 }
            out.append((CGPoint(x: x, y: y), z)); x += z.width + spacing; h = max(h, z.height)
        }
        return out
    }
    func sizeThatFits(proposal p: ProposedViewSize, subviews v: Subviews, cache: inout ()) -> CGSize {
        let w = p.width ?? 320
        return CGSize(width: w, height: rows(w, v).map { $0.0.y + $0.1.height }.max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews v: Subviews, cache: inout ()) {
        for (s, r) in zip(v, rows(b.width, v)) { s.place(at: CGPoint(x: b.minX + r.0.x, y: b.minY + r.0.y), proposal: ProposedViewSize(r.1)) }
    }
}
