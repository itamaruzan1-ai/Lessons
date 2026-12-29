import SwiftUI

struct LessonEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @Environment(\.dismiss) private var dismiss
    @State private var l: Lesson
    @State private var manual: Bool
    @State private var pickStudent: Bool
    @State private var weeks = 1
    @State private var timeTouched = false
    @State private var usual = false
    @State private var q = ""
    @State private var addStudent = false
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
        if Day.time(d) != l.time { timeTouched = true; usual = false }
        var m = Day.minutes(Day.time(d))
        m = min(m, 23 * 60 + 58)
        l.date = Day.key(d); l.time = Day.clock(m); l.end = Day.clock(min(m + len, 23 * 60 + 59))
        refresh()
    }) }
    private var end: Binding<Date> { Binding(get: { l.finish }, set: { l.end = Day.time($0); timeTouched = true; usual = false; refresh() }) }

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
                    Label(rtl("באותו זמן יש שיעור עם \(store.name(c)) (\(c.hours))"), systemImage: "exclamationmark.triangle.fill").font(.he(15, .medium)).foregroundStyle(Ink.orange).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
                }
                Big("שמור", icon: "checkmark") { save() }
                if !isNew { Button("מחיקת השיעור", role: .destructive) { askDelete = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44) }
            }.padding(20).animation(.snappy(duration: 0.28), value: l).animation(.snappy(duration: 0.28), value: pickStudent)
        }
        .scrollDismissesKeyboard(.interactively).interactiveDismissDisabled(changed)
        .sheet(isPresented: $addStudent) {
            ZStack { Ink.bg.ignoresSafeArea(); StudentEditor(Student(name: q), isNew: true) { choose($0) } }.foregroundStyle(Ink.text).tint(Ink.accent)
                .overlay(alignment: .bottom) { ToastLine(bottom: 26) }.environmentObject(store).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL"))
        }
        .confirmationDialog("למחוק את השיעור?", isPresented: $askDelete, titleVisibility: .visible) { Button("מחק", role: .destructive) { dismiss(); withAnimation { store.removeLesson(first.id) }; store.say("נמחק") } }
        .confirmationDialog("לשמור את השינויים בשיעור?", isPresented: $askLeave, titleVisibility: .visible) { Button("שמור") { save() }; Button("צא בלי לשמור", role: .destructive) { dismiss() } }
    }

    // MARK: Parts

    @ViewBuilder private var who: some View {
        let s = store.doc.student(l.sid)
        VStack(alignment: .leading, spacing: 10) {
            if !l.sid.isEmpty {
                Button { pickStudent.toggle() } label: {
                    HStack(spacing: 12) { Avatar(name: s?.name ?? "?", size: 50); He(s?.name ?? "תלמיד נמחק").font(.he(23, .black)); Spacer(); He(pickStudent ? "סגור" : "החלפה").font(.he(15, .medium)).foregroundStyle(Ink.accent) }.contentShape(Rectangle())
                }.buttonStyle(PressStyle())
            } else { He("עם מי השיעור?").font(.he(18, .bold)) }
            if pickStudent { picker }
            if let s, !isNew {
                if !s.phone.isEmpty { Contact(title: "התלמיד", phone: s.phone) }
                if !s.pph.isEmpty { Contact(title: s.parent.isEmpty ? "הורה" : "הורה · " + s.parent, phone: s.pph) }
                if l.isZoom, !s.zl.isEmpty, let u = URL(string: s.zl) { Link(destination: u) { Label("פתח זום", systemImage: "video.fill").font(.he(17, .bold)).frame(maxWidth: .infinity, minHeight: 48).background(Ink.palette("7").opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous)) } }
            }
        }
    }

    /// Whoever he teaches lately comes first
    private var ranked: [Student] {
        let from = Day.add(store.today, -45)
        var n = [String: Int](), last = [String: String]()
        for x in store.doc.lessons where !x.cx { if x.date >= from { n[x.sid, default: 0] += 1 }; last[x.sid] = max(last[x.sid] ?? "", x.date) }
        return store.doc.students.sorted {
            let a = (n[$0.id] ?? 0, last[$0.id] ?? ""), b = (n[$1.id] ?? 0, last[$1.id] ?? "")
            return a == b ? $0.name.localizedCompare($1.name) == .orderedAscending : a > b
        }
    }
    @ViewBuilder private var picker: some View {
        let find = q.trimmingCharacters(in: .whitespaces)
        let a = find.isEmpty ? ranked : ranked.filter { $0.name.localizedCaseInsensitiveContains(find) }
        if store.doc.students.count > 12 { SearchBox(text: $q) }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74 * max(1, Face.scale)), spacing: 8)], spacing: 8) {
            ForEach(a) { x in
                Button { choose(x) } label: {
                    VStack(spacing: 5) { Avatar(name: x.name, size: 50); He(x.name).font(.he(15, x.id == l.sid ? .bold : .medium)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.7) }
                        .padding(.vertical, 9).padding(.horizontal, 3).frame(maxWidth: .infinity).background(x.id == l.sid ? Ink.accent.opacity(0.2) : Ink.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                }.buttonStyle(PressStyle()).accessibilityAddTraits(x.id == l.sid ? .isSelected : [])
            }
            Button { addStudent = true } label: {
                VStack(spacing: 5) { Image(systemName: "plus").font(.system(size: 21, weight: .bold)).foregroundStyle(Ink.accent).frame(width: 50, height: 50).background(Ink.accent.opacity(0.16), in: Circle()); He("חדש").font(.he(15, .medium)).foregroundStyle(Ink.accent) }
                    .padding(.vertical, 9).frame(maxWidth: .infinity)
            }.buttonStyle(PressStyle()).accessibilityLabel("תלמיד חדש")
        }
    }
    /// Fills in what is usual for this student
    private func choose(_ x: Student) {
        l.sid = x.id; pickStudent = false; q = ""
        if isNew {
            l.mode = x.dm
            if !timeTouched, let p = store.ordered.last(where: { $0.sid == x.id && !$0.cx }) {
                let m = Day.minutes(p.time)
                l.time = p.time; l.end = Day.clock(min(m + p.length, 1439)); usual = true
            }
            l.fm = store.doc.isFirst(l) && store.doc.firstPrice(l.mode) > 0
        }
        refresh()
    }

    private var when: some View {
        Card { VStack(spacing: 12) {
            HStack { He(Day.near(l.date, now: store.now) == "יום " + Day.names[Day.weekday(l.date)] ? Day.near(l.date, now: store.now) : "\(Day.near(l.date, now: store.now)), יום \(Day.names[Day.weekday(l.date)])").font(.he(17, .bold)).foregroundStyle(Ink.accent); Spacer(); DatePicker("תאריך", selection: start, displayedComponents: .date).labelsHidden() }
            HStack {
                VStack(alignment: .leading, spacing: 4) { He("משעה").font(.he(14)).foregroundStyle(Ink.mute); DatePicker("משעה", selection: start, displayedComponents: .hourAndMinute).labelsHidden() }
                Spacer()
                VStack(alignment: .leading, spacing: 4) { He("עד שעה").font(.he(14)).foregroundStyle(Ink.mute); DatePicker("עד שעה", selection: end, in: l.start.addingTimeInterval(60)...Day.date(l.date, "23:59"), displayedComponents: .hourAndMinute).labelsHidden() }
            }
            if usual { He("השעה מולאה לפי השיעור הקודם שלו").font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 8) { ForEach([(60, "רגיל"), (90, "שעה וחצי"), (120, "כפול")], id: \.0) { n, t in
                Chip(text: t, on: l.length == n) { let m = Day.minutes(l.time) + n; if m <= 1439 { l.end = Day.clock(m); timeTouched = true; usual = false; refresh() } else { store.say("השיעור צריך להסתיים באותו יום") } }.frame(maxWidth: .infinity)
            } }
        } }
    }

    @ViewBuilder private var cost: some View {
        let list = store.doc.listPrice(l)
        if !l.sid.isEmpty {
            if (l.fm || store.doc.isFirst(l)) && store.doc.firstPrice(l.mode) > 0 {
                Card { Toggle(isOn: Binding(get: { l.fm }, set: { l.fm = $0; refresh() })) {
                    VStack(alignment: .leading, spacing: 0) { He("מחיר מפגש ראשון").font(.he(17, .bold)); He(introText).font(.he(14)).foregroundStyle(Ink.mute) }
                }.tint(Ink.green).disabled(Money.value(l.cp) != nil) }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        He(Money.value(l.cp) != nil ? "מחיר ידני" : l.fm ? "מחיר מפגש ראשון" : "מחיר לפי המחירון").font(.he(14)).foregroundStyle(Ink.mute)
                        He(list == 0 && Money.value(l.cp) == nil ? "לא הוגדר מחיר" : Money.shekel(Money.value(l.cp) ?? list)).font(.he(24, .black)).contentTransition(.numericText())
                    }
                    Spacer()
                    Button(manual ? "לפי המחירון" : "שינוי מחיר") { withAnimation(.snappy) { manual.toggle(); if !manual { l.cp = ""; refresh() } } }.font(.he(15, .bold)).frame(minHeight: 44)
                }
                if manual { Field(title: "מחיר לשיעור הזה (₪)", text: Binding(get: { l.cp }, set: { l.cp = $0; refresh() }), keys: .decimalPad) }
                if l.units > 1 && Money.value(l.cp) == nil && list > 0 && !l.fm { He("\(l.units) שיעורים × \(Money.shekel(list / Double(l.units)))").font(.he(14)).foregroundStyle(Ink.mute) }
            }
        }
    }

    private var introText: String {
        let rate = store.doc.student(l.sid)?.rate(l.mode) ?? 0, p = store.doc.firstPrice(l.mode)
        return Money.shekel(p) + (rate > 0 && rate != p ? " במקום \(Money.shekel(rate))" : "") + (l.units > 1 ? " לשעה הראשונה" : "")
    }

    private var again: some View {
        Card { VStack(spacing: 6) {
            Stepper(value: $weeks, in: 1...26) { VStack(alignment: .leading, spacing: 0) {
                He("חזרה שבועית").font(.he(17, .bold))
                He(weeks == 1 ? "שיעור אחד בלבד" : "\(weeks) שבועות, עד \(Day.short(Day.add(l.date, 7 * (weeks - 1))))").font(.he(14)).foregroundStyle(Ink.mute).contentTransition(.numericText())
            } }
        } }
    }

    private var pay: some View {
        Card { VStack(spacing: 14) {
            if !payment { Toggle(isOn: $l.cx) { He("השיעור בוטל").font(.he(17, .medium)) }.tint(Ink.orange) }
            if !l.cx {
                Toggle(isOn: Binding(get: { l.paid }, set: { l.paid = $0; refresh() })) { He("שולם").font(.he(17, .bold)) }.tint(Ink.green)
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
        if isNew && !payment { for w in 1..<max(1, weeks) { var y = x; y.id = UUID().uuidString.lowercased(); y.date = Day.add(x.date, 7 * w); y.fm = false; all.append(y) } }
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
