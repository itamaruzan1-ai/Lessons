import SwiftUI

struct LessonEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @Environment(\.dismiss) private var dismiss
    @State private var l: Lesson
    @State private var manual: Bool
    @State private var pickStudent: Bool
    @State private var fixed = false
    @State private var every = 7
    @State private var times = 4
    @State private var q = ""
    @State private var searching = false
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
    private var repeats: Bool { isNew && !payment && fixed }

    private var start: Binding<Date> { Binding(get: { l.start }, set: { d in l.date = Day.key(d); move(Day.minutes(Day.time(d))) }) }
    private var end: Binding<Date> { Binding(get: { l.finish }, set: { l.end = Day.time($0); refresh() }) }
    /// Moves the lesson and keeps its length
    private func move(_ minute: Int) {
        let len = l.length, m = min(minute, 23 * 60 + 58)
        l.time = Day.clock(m); l.end = Day.clock(min(m + len, 1439))
        refresh()
    }
    private func setLength(_ n: Int) {
        let m = Day.minutes(l.time) + n
        if m <= 1439 { l.end = Day.clock(m); refresh() } else { store.say("השיעור צריך להסתיים באותו יום") }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                who
                when
                if let c = store.clash(l), !l.cx, !l.sid.isEmpty { clash(c) }
                VStack(spacing: 8) { Label2("מיקום"); Choice(value: Binding(get: { l.mode }, set: { l.mode = $0; refresh() }), options: [("home", "בבית"), ("zoom", "זום")], art: ["home": "HomeS", "zoom": "ZoomS"]) }
                if !l.sid.isEmpty { price }
                if isNew && !payment { again }
                if !isNew || payment { pay }
                if !isNew { Button("מחיקת השיעור", role: .destructive) { askDelete = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44).padding(.top, 14) }
            }.padding(.horizontal, 20).padding(.bottom, 16)
                .animation(.snappy(duration: 0.28), value: l).animation(.snappy(duration: 0.28), value: pickStudent).animation(.snappy(duration: 0.28), value: fixed)
        }
        .scrollDismissesKeyboard(.interactively).interactiveDismissDisabled(changed)
        .modifier(Pinned(title: payment ? "הוספת תשלום" : isNew ? "שיעור חדש" : "עריכת שיעור", sub: store.doc.student(l.sid).map { "\($0.name) · \(Day.near(l.date, now: store.now)) \(l.time)" } ?? "", close: leave) {
            Big(payment ? "רשום תשלום" : !isNew ? "שמור שינויים" : repeats ? "קבע \(times) שיעורים" : "קבע שיעור", icon: "checkmark") { save() }
        })
        .sheet(isPresented: $addStudent) {
            ZStack { Ink.bg.ignoresSafeArea(); StudentEditor(Student(name: q), isNew: true) { choose($0) } }.foregroundStyle(Ink.text).tint(Ink.accent)
                .overlay(alignment: .bottom) { ToastLine(bottom: 90) }.environmentObject(store).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL"))
        }
        .confirmationDialog("למחוק את השיעור?", isPresented: $askDelete, titleVisibility: .visible) { Button("מחק", role: .destructive) { dismiss(); withAnimation { store.removeLesson(first.id) }; store.say("נמחק") } }
        .confirmationDialog("לשמור את השינויים בשיעור?", isPresented: $askLeave, titleVisibility: .visible) { Button("שמור") { save() }; Button("צא בלי לשמור", role: .destructive) { dismiss() } }
    }

    // MARK: Student

    @ViewBuilder private var who: some View {
        let s = store.doc.student(l.sid)
        VStack(alignment: .leading, spacing: 10) {
            if !l.sid.isEmpty {
                Button { pickStudent.toggle() } label: {
                    HStack(spacing: 12) {
                        Avatar(id: l.sid, size: 48)
                        He(s?.name ?? "תלמיד נמחק").font(.he(21, .black)).foregroundStyle(Ink.text).lineLimit(1)
                        if !pickStudent { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.green) }
                        Spacer(); He(pickStudent ? "סגור" : "החלפה").font(.he(15, .bold)).foregroundStyle(Ink.accent)
                    }.padding(12).panel(Ink.green, radius: 20).contentShape(Rectangle())
                }.buttonStyle(PressStyle())
            }
            if pickStudent { picker }
            if let s, !isNew {
                Card { VStack(spacing: 10) {
                    if s.phone.isEmpty && s.pph.isEmpty { He("אין טלפון שמור לתלמיד").font(.he(15)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
                    if !s.phone.isEmpty { Contact(title: "התלמיד", phone: s.phone) }
                    if !s.pph.isEmpty { Contact(title: s.parent.isEmpty ? "הורה" : "הורה · " + s.parent, phone: s.pph) }
                    if l.isZoom, !s.zl.isEmpty, let u = URL(string: s.zl) { Link(destination: u) { HStack(spacing: 8) { Image(systemName: "video.fill"); He("פתח זום") }.font(.he(17, .bold)).frame(maxWidth: .infinity, minHeight: 46).modifier(TealPill(radius: 14)) } }
                } }
            }
        }
    }

    private var byName: [Student] { store.doc.students.sorted { $0.name.localizedCompare($1.name) == .orderedAscending } }
    @ViewBuilder private var picker: some View {
        let find = q.trimmingCharacters(in: .whitespaces)
        let a = find.isEmpty ? byName : byName.filter { $0.name.localizedCaseInsensitiveContains(find) }
        HStack(spacing: 8) {
            if searching || store.doc.students.count > 12 { SearchBox(text: $q) } else { He("עם מי השיעור?").font(.he(18, .bold)); Spacer() }
            if !searching && store.doc.students.count <= 12 && store.doc.students.count > 6 { small("magnifyingglass", "חיפוש") { searching = true } }
            Button { addStudent = true } label: { HStack(spacing: 5) { Image(systemName: "plus").font(.system(size: 13, weight: .bold)); He("חדש") }.font(.he(15, .bold)).padding(.horizontal, 14).frame(minHeight: 40).modifier(TealPill(radius: 20)).frame(minHeight: 44) }.buttonStyle(PressStyle()).accessibilityLabel("תלמיד חדש")
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74 * max(1, Face.scale)), spacing: 8)], spacing: 8) {
            ForEach(a) { x in
                Button { choose(x) } label: {
                    VStack(spacing: 5) { Avatar(id: x.id, size: 46); He(x.name).font(.he(15, x.id == l.sid ? .bold : .medium)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.7) }
                        .padding(.vertical, 8).padding(.horizontal, 3).frame(maxWidth: .infinity).panel(x.id == l.sid ? Ink.green : nil, radius: 17)
                        .overlay(alignment: .topTrailing) { if x.id == l.sid { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.green).padding(6) } }
                }.buttonStyle(PressStyle()).accessibilityAddTraits(x.id == l.sid ? .isSelected : [])
            }
        }
        if a.isEmpty && !find.isEmpty { He("אין תלמיד בשם הזה. ״חדש״ יוסיף אותו").font(.he(15)).foregroundStyle(Ink.mute) }
    }
    private func small(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text).frame(width: 44, height: 44).background(Ink.card2, in: Circle()) }.buttonStyle(PressStyle()).accessibilityLabel(label)
    }

    private var previous: Lesson? { store.ordered.last { $0.sid == l.sid && !$0.cx && $0.id != first.id } }
    /// Brings the student's place, price and usual length. The hour stays as chosen.
    private func choose(_ x: Student) {
        l.sid = x.id; pickStudent = false; q = ""; searching = false
        if isNew {
            l.mode = x.dm
            if let p = previous { l.end = Day.clock(min(Day.minutes(l.time) + p.length, 1439)) }
            l.fm = store.doc.isFirst(l) && store.doc.firstPrice(l.mode) > 0
        }
        refresh()
    }

    // MARK: Time

    private var when: some View {
        Card { VStack(spacing: 13) {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { n in
                    let d = Day.add(store.today, n)
                    segment(["היום", "מחר", "מחרתיים"][n], l.date == d) { l.date = d; refresh() }
                }
            }
            HStack {
                He("יום \(Day.names[Day.weekday(l.date)])").font(.he(17, .bold)).foregroundStyle(Ink.accent); Spacer()
                DatePicker("תאריך", selection: start, displayedComponents: .date).labelsHidden()
            }
            HStack(spacing: 10) {
                He("משעה").font(.he(15)).foregroundStyle(Ink.mute); DatePicker("משעה", selection: start, displayedComponents: .hourAndMinute).labelsHidden()
                Spacer(minLength: 0)
                He("עד").font(.he(15)).foregroundStyle(Ink.mute); DatePicker("עד שעה", selection: end, in: l.start.addingTimeInterval(60)...Day.date(l.date, "23:59"), displayedComponents: .hourAndMinute).labelsHidden()
            }
            if isNew, let p = previous, p.time != l.time {
                Button { move(Day.minutes(p.time)) } label: { HStack(spacing: 6) { Image(systemName: "clock.arrow.circlepath").font(.system(size: 14, weight: .bold)); He("בשעה של הפעם הקודמת: \(p.time)") }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading) }.buttonStyle(PressStyle())
            }
            HStack(spacing: 7) { ForEach([60, 90, 120], id: \.self) { n in segment(Day.long(n), l.length == n) { setLength(n) } } }
            if ![60, 90, 120].contains(l.length) { He("משך: \(l.length) דקות").font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
        } }
    }
    private func segment(_ t: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            He(t).font(.he(16, on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Ink.accent.opacity(0.24) : Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(on ? Ink.accent.opacity(0.75) : .clear, lineWidth: 1.5))
        }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func clash(_ c: Lesson) -> some View {
        let a = max(Day.minutes(l.time), Day.minutes(c.time)), b = min(Day.minutes(l.time) + l.length, Day.minutes(c.time) + c.length)
        let free = store.doc.freeTime(l.date, from: Day.minutes(l.time), length: l.length, except: l.id)
        return Card(tint: Ink.orange) { VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.orange)
                He("חופף לשיעור עם \(store.name(c)) (\(c.hours)). השעות החופפות: \(Day.range(Day.clock(a), Day.clock(b)))").font(.he(15, .medium)).fixedSize(horizontal: false, vertical: true)
            }
            if let free { Button { move(free) } label: { He("העבר לשעה הפנויה הבאה: \(Day.clock(free))").font(.he(15, .bold)).frame(maxWidth: .infinity, minHeight: 42).modifier(TealPill(radius: 13)) }.buttonStyle(PressStyle()) }
        } }.transition(.opacity)
    }

    // MARK: Price

    private var price: some View {
        let list = store.doc.listPrice(l), rate = store.doc.student(l.sid)?.rate(l.mode) ?? 0, own = Money.value(l.cp) != nil
        return Card { VStack(alignment: .leading, spacing: 11) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    He(own ? "מחיר ידני" : l.fm ? "מחיר מפגש ראשון" : "מחיר השיעור").font(.he(14)).foregroundStyle(own ? Ink.orange : Ink.mute)
                    He(list == 0 && !own ? "לא הוגדר מחיר" : Money.shekel(Money.value(l.cp) ?? list)).font(.he(26, .black)).contentTransition(.numericText())
                    if !own && !l.fm && rate > 0 { He("\(Day.long(l.length)) × \(Money.shekel(rate)) לשעה").font(.he(14)).foregroundStyle(Ink.mute) }
                }
                Spacer()
                Button(manual ? "לפי התעריף" : "שינוי מחיר") { withAnimation(.snappy) { manual.toggle(); if !manual { l.cp = ""; refresh() } } }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44)
            }
            if manual { Field(title: "מחיר לשיעור הזה בלבד", text: Binding(get: { l.cp }, set: { l.cp = $0; refresh() }), keys: .decimalPad) }
            if (l.fm || store.doc.isFirst(l)) && store.doc.firstPrice(l.mode) > 0 {
                Toggle(isOn: Binding(get: { l.fm }, set: { l.fm = $0; refresh() })) {
                    VStack(alignment: .leading, spacing: 0) { He("מחיר מפגש ראשון").font(.he(16, .bold)); He(introText).font(.he(14)).foregroundStyle(Ink.mute) }
                }.tint(Ink.green).disabled(own)
            }
        } }
    }
    private var introText: String {
        let rate = store.doc.student(l.sid)?.rate(l.mode) ?? 0, p = store.doc.firstPrice(l.mode)
        return Money.shekel(p) + (rate > 0 && rate != p ? " במקום \(Money.shekel(rate))" : "") + (l.length > 60 ? " לשעה הראשונה" : "")
    }

    // MARK: Fixed lesson

    private var series: [Lesson] {
        (0..<(repeats ? times : 1)).map { n in
            var y = l
            if n > 0 { y.id = "\(l.id)-\(n)"; y.date = Day.add(l.date, every * n); y.fm = false }
            return y
        }
    }
    private var again: some View {
        Card { VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $fixed) { VStack(alignment: .leading, spacing: 0) { He("שיעור קבוע").font(.he(17, .bold)); He(fixed ? "עד \(Day.full(Day.add(l.date, every * (times - 1))))" : "אותו יום ואותה שעה").font(.he(14)).foregroundStyle(Ink.mute) } }.tint(Ink.green)
            if fixed {
                HStack(spacing: 7) { segment("כל שבוע", every == 7) { every = 7 }; segment("כל שבועיים", every == 14) { every = 14 } }
                Stepper(value: $times, in: 2...26) { VStack(alignment: .leading, spacing: 0) { He("\(times) שיעורים").font(.he(17, .bold)).contentTransition(.numericText()); He("כולל הראשון").font(.he(14)).foregroundStyle(Ink.mute) } }
                let bad = series.compactMap { x in store.clash(x).map { (x.date, store.name($0), $0.hours) } }
                Flow(spacing: 6) { ForEach(series) { x in
                    let hit = bad.contains { $0.0 == x.date }
                    He(Day.short(x.date)).font(.he(14, .bold)).foregroundStyle(hit ? Ink.orange : Ink.text).padding(.horizontal, 11).frame(minHeight: 30).background(hit ? Ink.orange.opacity(0.18) : Ink.card2, in: Capsule())
                } }
                ForEach(bad, id: \.0) { b in He("ב-\(Day.short(b.0)) יש חפיפה עם \(b.1) (\(b.2))").font(.he(14, .medium)).foregroundStyle(Ink.orange) }
            }
        } }
    }

    // MARK: Payment

    private var pay: some View {
        Card { VStack(spacing: 14) {
            if !payment { Toggle(isOn: $l.cx) { He("השיעור בוטל").font(.he(17, .medium)) }.tint(Ink.orange) }
            if !l.cx {
                Toggle(isOn: Binding(get: { l.paid }, set: { l.paid = $0; refresh() })) { He("שולם").font(.he(17, .bold)) }.tint(Ink.green)
                if l.paid {
                    Field(title: "כמה שולם", text: Binding(get: { l.amount }, set: { l.amount = $0; amountTouched = true }), keys: .decimalPad)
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
        var all = series
        for i in all.indices {
            if i > 0 { all[i].id = UUID().uuidString.lowercased() }
            if !all[i].paid { all[i].amount = ""; all[i].method = ""; all[i].note = "" }
            else if all[i].amount.isEmpty && !amountTouched { let c = store.doc.cost(all[i]); all[i].amount = c > 0 ? Money.plain(c) : "" }
        }
        let x = all[0]
        dismiss()
        withAnimation(.snappy) { store.put(all); ui.day = x.date; ui.month = x.date }
        if x.paid && !first.paid || payment { store.celebratePaid(x) } else { store.say(all.count > 1 ? "נקבעו \(all.count) שיעורים" : isNew ? "השיעור נקבע" : "נשמר") }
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
