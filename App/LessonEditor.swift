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
    @State private var askSeries = false
    /// The offered hour follows the student and the day until he picks an hour himself
    @State private var auto: Bool
    /// The discount fields are open
    @State private var off: Bool
    private let first: Lesson, isNew: Bool

    init(_ x: Lesson, isNew: Bool, auto: Bool = false) {
        var y = x; y.end = x.endTime
        first = y; self.isNew = isNew; _auto = State(initialValue: auto)
        _l = State(initialValue: y); _manual = State(initialValue: !y.cp.isEmpty); _off = State(initialValue: !y.dc.isEmpty)
        _pickStudent = State(initialValue: isNew && y.sid.isEmpty)
    }
    private var changed: Bool { l != first }
    private var repeats: Bool { isNew && fixed }

    private var start: Binding<Date> { Binding(get: { l.planStart }, set: { d in
        let day = Day.key(d)
        if d != l.planStart { Buzz.shared.play(.tick) }
        if day != l.date { pick(day) } else { auto = false; move(Day.minutes(Day.time(d))) }
    }) }
    private var end: Binding<Date> { Binding(get: { l.planEnd }, set: { let old = l.length; l.end = Day.time($0); let t = l.ts; l.reset(); l.ts = t; Buzz.shared.length(old, l.length) }) }
    /// Moves the lesson and keeps its length. A new plan clears what was marked about the old one.
    private func move(_ minute: Int) {
        let len = l.length, m = min(minute, 23 * 60 + 58)
        l.time = Day.clock(m); l.end = Day.clock(min(m + len, 1439)); l.reset()
    }
    private func pick(_ day: String) {
        l.date = day; l.reset()
        propose()
    }
    private func setLength(_ n: Int) {
        let m = Day.minutes(l.time) + n, old = l.length
        if m <= 1439 { Buzz.shared.length(old, n); l.end = Day.clock(m); let t = l.ts; l.reset(); l.ts = t; propose() } else { store.fail("השיעור צריך להסתיים באותו יום") }
    }
    private func propose() {
        guard auto, let s = store.doc.suggest(l.date, sid: l.sid, length: l.length, now: store.now, except: l.id) else { return }
        move(s.time)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if !isNew { live; online }
                who
                when
                if let c = store.clash(l), !l.cx, !l.sid.isEmpty { clash(c) }
                VStack(spacing: 8) { Label2("מיקום"); Choice(value: $l.mode, options: [("home", "בבית"), ("zoom", "אונליין")], art: ["home": "HomeS", "zoom": "ZoomS"]) }
                if !l.sid.isEmpty { price }
                if isNew { again } else { pay; notes }
                if !isNew { Button("מחיקת השיעור", role: .destructive) { askDelete = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44).buttonStyle(PressStyle()).padding(.top, 14) }
            }.padding(.horizontal, 20).padding(.bottom, 16)
                .animation(.snappy(duration: 0.28), value: l).animation(.snappy(duration: 0.28), value: pickStudent).animation(.snappy(duration: 0.28), value: fixed)
        }
        .scrollDismissesKeyboard(.interactively).interactiveDismissDisabled(changed)
        .modifier(Pinned(title: isNew ? "שיעור חדש" : "עריכת שיעור", sub: store.doc.student(l.sid).map { "\($0.name) · \(Day.near(l.date, now: store.now)) \(l.time)" } ?? "", close: leave) {
            Big(!isNew ? "שמור שינויים" : repeats ? "קבע \(times) שיעורים" : "קבע שיעור", icon: "checkmark", quiet: true) { save() }
        })
        .sheet(isPresented: $addStudent) {
            ZStack { Ink.bg.ignoresSafeArea(); StudentEditor(Student(name: q), isNew: true) { choose($0) } }.foregroundStyle(Ink.text).tint(Ink.accent)
                .overlay(alignment: .bottom) { ToastLine(bottom: 90) }.environmentObject(store).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL"))
        }
        .confirmationDialog(money > 0 ? "למחוק את השיעור? כבר שולמו עליו \(Money.shekel(money))" : "למחוק את השיעור?", isPresented: $askDelete, titleVisibility: .visible) {
            if money > 0 {
                Button("מחק והשאר את הכסף ליתרה", role: .destructive) { remove(true) }
                Button("מחק גם את התשלום", role: .destructive) { remove(false) }
            } else { Button("מחק", role: .destructive) { remove(false) } }
            if !later.isEmpty { Button("מחק גם את \(later.count == 1 ? "השיעור הקבוע הבא" : "\(later.count) השיעורים הקבועים הבאים")", role: .destructive) { remove(true, series: true) } }
        }
        .confirmationDialog("יש עוד \(later.count == 1 ? "שיעור אחד" : "\(later.count) שיעורים") באותו יום ובאותה שעה", isPresented: $askSeries, titleVisibility: .visible) {
            Button(l.cx ? "בטל רק את השיעור הזה" : "שנה רק את השיעור הזה") { commit([]) }
            Button(l.cx ? "בטל גם את כל הבאים" : "שנה גם את כל הבאים") { commit(later) }
        }
        .confirmationDialog("לשמור את השינויים בשיעור?", isPresented: $askLeave, titleVisibility: .visible) { Button("שמור") { Task { try? await Task.sleep(nanoseconds: 400_000_000); save() } }; Button("צא בלי לשמור", role: .destructive) { dismiss() } }
    }

    private var money: Double { isNew ? 0 : store.received(first) }
    /// The rest of the same fixed hour
    private var later: [Lesson] { isNew ? [] : store.doc.followers(first, now: store.now) }
    private func remove(_ keep: Bool, series: Bool = false) {
        let old = store.doc, all = [first] + (series ? later : [])
        dismiss()
        withAnimation { for x in all { store.removeLesson(x.id, keepMoney: keep) } }
        store.say(all.count > 1 ? "נמחקו \(all.count) שיעורים" : "נמחק", Store.Act(title: "ביטול") { store.undo(old) }); Buzz.shared.play(.removed)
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
                    if first.start > store.now && !l.cx { remind(s) }
                } }
            }
        }
    }

    /// WhatsApp with a ready reminder. Nothing is sent until he presses send there.
    @ViewBuilder private func remind(_ s: Student) -> some View {
        let student = Phone.whatsapp(s.phone, text: LessonText.reminder(first, s, parent: false, now: store.now)), parent = Phone.whatsapp(s.pph, text: LessonText.reminder(first, s, parent: true, now: store.now))
        let face = HStack(spacing: 8) { Glyph(name: "whatsapp", size: 15); He("שליחת תזכורת על השיעור") }.font(.he(16, .bold)).foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 46).background(Ink.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        if let student, let parent {
            Menu { Link("אל התלמיד", destination: student); Link("אל \(s.parent.isEmpty ? "ההורה" : s.parent)", destination: parent) } label: { face }
        } else if let u = student ?? parent { Link(destination: u) { face }.buttonStyle(PressStyle()) }
    }

    private var byName: [Student] { store.active }
    @ViewBuilder private var picker: some View {
        let find = q.trimmingCharacters(in: .whitespaces)
        let a = find.isEmpty ? byName : byName.filter { $0.name.localizedCaseInsensitiveContains(find) }
        HStack(spacing: 8) {
            if searching || store.active.count > 12 { SearchBox(text: $q) } else { He("עם מי השיעור?").font(.he(18, .bold)); Spacer() }
            if !searching && store.active.count <= 12 && store.active.count > 6 { small("magnifyingglass", "חיפוש") { searching = true } }
            Button { addStudent = true } label: { HStack(spacing: 5) { Image(systemName: "plus").font(.system(size: 13, weight: .bold)); He("חדש") }.font(.he(15, .bold)).padding(.horizontal, 14).frame(minHeight: 40).modifier(TealPill(radius: 20)).frame(minHeight: 44) }.buttonStyle(PressStyle()).accessibilityLabel("תלמיד חדש")
        }
        let top = find.isEmpty && byName.count > 5 ? store.doc.likely(today: store.today).compactMap { id in byName.first { $0.id == id } } : []
        if !top.isEmpty { Label2("קבועים ואחרונים"); grid(top, hour: true); Label2("כל התלמידים").padding(.top, 4) }
        grid(a, hour: false)
        if a.isEmpty && !find.isEmpty { He("אין תלמיד בשם הזה. ״חדש״ יוסיף אותו").font(.he(15)).foregroundStyle(Ink.mute) }
    }
    /// The usual students also show their usual hour
    private func grid(_ a: [Student], hour: Bool) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74 * max(1, Face.scale)), spacing: 8)], spacing: 8) { ForEach(a) { x in tile(x, hour) } }
    }
    private func tile(_ x: Student, _ hour: Bool) -> some View {
        let on = x.id == l.sid, h = hour ? store.doc.habit(x.id, today: store.today) : nil
        return Button { choose(x) } label: {
            VStack(spacing: 5) {
                Avatar(id: x.id, size: 46)
                VStack(spacing: 0) {
                    He(x.name).font(.he(15, on ? .bold : .medium)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.7)
                    if hour { He(h.map { "\(Day.letters[$0.weekday]) \(Day.clock($0.time))" } ?? " ").font(.he(12)).foregroundStyle(Ink.mute).lineLimit(1).minimumScaleFactor(0.8) }
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 3).frame(maxWidth: .infinity).panel(on ? Ink.green : nil, radius: 17)
            .overlay(alignment: .topTrailing) { if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.green).padding(6) } }
        }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func small(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text).frame(width: 44, height: 44).background(Ink.card2, in: Circle()) }.buttonStyle(PressStyle()).accessibilityLabel(label)
    }

    private var previous: Lesson? { store.ordered.last { $0.sid == l.sid && !$0.cx && $0.id != first.id } }
    /// Brings the student's place, price and usual length. The hour stays as chosen.
    private func choose(_ x: Student) {
        if l.sid != x.id { l.rt = "" }
        l.sid = x.id; pickStudent = false; q = ""; searching = false
        if isNew {
            l.mode = x.dm
            if let p = previous { l.end = Day.clock(min(Day.minutes(l.time) + p.length, 1439)) }
            l.fm = false      // the discount is his decision, never on by itself
        }
        propose()
    }

    // MARK: Time

    private var when: some View {
        Card { VStack(spacing: 13) {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { n in
                    let d = Day.add(store.today, n)
                    segment(["היום", "מחר", "מחרתיים"][n], l.date == d) { pick(d) }
                }
            }
            HStack {
                He("יום \(Day.names[Day.weekday(l.date)])").font(.he(17, .bold)).foregroundStyle(Ink.accent); Spacer()
                DatePicker("תאריך", selection: start, displayedComponents: .date).labelsHidden()
            }
            HStack(spacing: 10) {
                He("משעה").font(.he(15)).foregroundStyle(Ink.mute); DatePicker("משעה", selection: start, displayedComponents: .hourAndMinute).labelsHidden()
                Spacer(minLength: 0)
                He("עד").font(.he(15)).foregroundStyle(Ink.mute); DatePicker("עד שעה", selection: end, in: l.planStart.addingTimeInterval(60)...Day.date(l.date, "23:59"), displayedComponents: .hourAndMinute).labelsHidden()
            }
            if isNew, let h = habit, h.0 != l.date || h.1 != Day.minutes(l.time) {
                Button { auto = false; l.date = h.0; move(h.1) } label: { HStack(spacing: 6) { Image(systemName: "clock.arrow.circlepath").font(.system(size: 14, weight: .bold)); He("השעה הרגילה: \(Day.full(h.0)) ב-\(Day.clock(h.1))") }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading) }.buttonStyle(PressStyle())
            }
            if isNew, let h = hint { He(h).font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 7) { ForEach([60, 90, 120], id: \.self) { n in segment(Day.long(n), l.length == n, quiet: true) { setLength(n) } } }
            if ![60, 90, 120].contains(l.length) { He("משך: \(l.length) דקות").font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
        } }
    }
    /// The next time that this student's usual hour is free
    private var habit: (String, Int)? {
        guard !l.sid.isEmpty, let h = store.doc.habit(l.sid, today: store.today) else { return nil }
        for n in 0..<15 {
            let d = Day.add(store.today, n)
            if Day.weekday(d) == h.weekday, Day.date(d, Day.clock(h.time)) > store.now, store.doc.isFree(d, h.time, l.length, except: l.id) { return (d, h.time) }
        }
        return nil
    }
    /// Says where the offered hour came from, or why there is none
    private var hint: String? {
        let w = store.doc.window(l.date, today: store.today)
        if w == .off { return "סימנת שאתה לא מלמד ביום הזה" }
        guard auto, l.date >= store.today else { return nil }
        if let s = store.doc.suggest(l.date, sid: l.sid, length: l.length, now: store.now, except: l.id), s.time == Day.minutes(l.time) {
            return s.why == .habit ? "השעה הרגילה של \(store.name(l))" : "השעה הפנויה הבאה בשעות שאתה מלמד"
        }
        return w == .unknown ? "עוד לא למדתי את השעות שלך ביום הזה, אז בחר שעה" : "אין יותר שעה פנויה בשעות שאתה מלמד ביום הזה"
    }
    private func segment(_ t: String, _ on: Bool, quiet: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            He(t).font(.he(16, on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Ink.accent.opacity(0.24) : Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(on ? Ink.accent.opacity(0.75) : .clear, lineWidth: 1.5))
        }.buttonStyle(PressStyle(quiet: quiet)).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func clash(_ c: Lesson) -> some View {
        let a = Day.time(max(l.start, c.start)), b = Day.time(min(l.finish, c.finish))
        let free = store.doc.freeTime(l.date, from: Day.minutes(l.time), length: l.length, except: l.id)
        return Card(tint: Ink.orange) { VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.orange)
                He("חופף לשיעור עם \(store.name(c)) (\(c.hours)). השעות החופפות: \(Day.range(a, b))").font(.he(15, .medium)).fixedSize(horizontal: false, vertical: true)
            }
            if let free { Button { auto = false; move(free) } label: { He("העבר לשעה הפנויה הבאה: \(Day.clock(free))").font(.he(15, .bold)).frame(maxWidth: .infinity, minHeight: 42).modifier(TealPill(radius: 13)) }.buttonStyle(PressStyle()) }
        } }.transition(.opacity)
    }

    // MARK: Price

    private var price: some View {
        let p = store.doc.price(l), own = Money.value(l.cp) != nil, was = Doc.cents(p.full)
        return Card { VStack(alignment: .leading, spacing: 11) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    He(own ? "מחיר ידני" : l.fm ? "מחיר מפגש ראשון" : "מחיר השיעור").font(.he(14)).foregroundStyle(own ? Ink.orange : Ink.mute)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        He(was == 0 && !own ? "לא הוגדר מחיר" : Money.shekel(l.cx ? was : p.sum)).font(.he(26, .black)).contentTransition(.numericText())
                        if !p.off.isEmpty { He(Money.shekel(was)).font(.he(17, .medium)).strikethrough().foregroundStyle(Ink.mute).accessibilityLabel("במקום \(Money.shekel(was))") }
                    }
                    if !p.fixed && p.rate > 0 { He("\(Day.long(l.billed)) × \(Money.shekel(p.rate)) לשעה").font(.he(14)).foregroundStyle(Ink.mute) }
                }
                Spacer()
                Button(manual ? "לפי התעריף" : "שינוי מחיר") { withAnimation(.snappy) { manual.toggle(); if !manual { l.cp = "" } } }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).buttonStyle(PressStyle())
            }
            if manual { Field(title: "מחיר לשיעור הזה בלבד", text: $l.cp, keys: .decimalPad) }
            if (l.fm || store.doc.isFirst(l)) && store.doc.intro(l) > 0 {
                Toggle(isOn: $l.fm) {
                    VStack(alignment: .leading, spacing: 0) { He("מחיר מפגש ראשון").font(.he(16, .bold)); He(introText).font(.he(14)).foregroundStyle(Ink.mute) }
                }.tint(Ink.green).disabled(own)
            }
            Rectangle().fill(Ink.line).frame(height: 1)
            Toggle(isOn: Binding(get: { off }, set: { v in withAnimation(.snappy) { off = v; if !v { l.dc = ""; l.dr = "" } } })) {
                HStack(spacing: 9) { Image("LessonDiscount").resizable().scaledToFit().frame(width: 34, height: 34); He("הנחה").font(.he(16, .bold)) }
            }.tint(Ink.green)
            if off {
                Field(title: "כמה להוריד", text: $l.dc, keys: .decimalPad)
                Flow(spacing: 7) { ForEach(["הנחת אחים", "הנחת היכרות", "הנחה מיוחדת"], id: \.self) { t in Chip(text: t, on: l.dr == t) { withAnimation(.snappy) { l.dr = l.dr == t ? "" : t } } } }
                Field(title: "מה ייכתב להורה", text: $l.dr)
            }
        } }
    }
    private var introText: String {
        let rate = store.doc.rate(l), p = store.doc.intro(l)
        return Money.shekel(p) + (rate > 0 && rate != p ? " במקום \(Money.shekel(rate))" : "") + (l.length > 60 ? " לשעה הראשונה" : "")
    }

    // MARK: Fixed lesson

    private var series: [Lesson] {
        (0..<(repeats ? times : 1)).map { n in
            var y = l
            if n > 0 { y.id = "\(l.id)-\(n)"; y.date = Day.add(l.date, every * n); y.fm = false; y.dc = ""; y.dr = "" }
            return y
        }
    }
    private var again: some View {
        Card { VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $fixed) { VStack(alignment: .leading, spacing: 0) { He("שיעור קבוע").font(.he(17, .bold)); He(fixed ? "עד \(Day.full(Day.add(l.date, every * (times - 1))))" : "אותו יום ואותה שעה").font(.he(14)).foregroundStyle(Ink.mute) } }.tint(Ink.green)
            if fixed {
                HStack(spacing: 7) { segment("כל שבוע", every == 7) { every = 7 }; segment("כל שבועיים", every == 14) { every = 14 } }
                Stepper(value: $times.ticking(), in: 2...26) { VStack(alignment: .leading, spacing: 0) { He("\(times) שיעורים").font(.he(17, .bold)).contentTransition(.numericText()); He("כולל הראשון").font(.he(14)).foregroundStyle(Ink.mute) } }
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

    /// Opens another screen on the same lesson, after keeping what was changed here
    private func go(_ to: Sheet) {
        if changed { guard check() else { return }; store.put([clean(l)]) }
        ui.sheet = to
    }
    private var pay: some View {
        let done = store.covered(first), got = store.received(first), left = store.due(first)
        return Card { VStack(spacing: 14) {
            if !l.cx {
                HStack(spacing: 10) {
                    Image(systemName: done ? "checkmark.circle.fill" : "shekelsign.circle.fill").font(.system(size: 24)).foregroundStyle(done ? Ink.green : got > 0 ? Ink.orange : Ink.mute)
                    VStack(alignment: .leading, spacing: 0) {
                        He(done ? "שולם" : got > 0 ? "שולם חלק" : "עוד לא שולם").font(.he(17, .bold))
                        if got > 0 { He(done ? Money.shekel(got) + (first.paid && !first.method.isEmpty ? " · " + first.method : "") : "\(Money.shekel(got)) שולמו, נשאר \(Money.shekel(left))").font(.he(14)).foregroundStyle(Ink.mute) }
                    }
                    Spacer(minLength: 4)
                    if !done { Button { go(.pay(l.id)) } label: { He("רישום תשלום").font(.he(15, .bold)).padding(.horizontal, 14).frame(minHeight: 42).modifier(TealPill(radius: 21)) }.buttonStyle(PressStyle()) }
                    else if first.paid { Button("תיקון") { go(.fixPay(l.id)) }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).buttonStyle(PressStyle()) }
                }
                ForEach(store.doc.pays.filter { p in (store.book.parts[p.id] ?? []).contains { $0.lesson == l.id } }) { p in
                    Button { go(.payment(p.id)) } label: {
                        HStack { He("התקבלו \(Money.shekel(p.amount)) ב-\(Day.short(p.date))" + (p.method.isEmpty ? "" : " · " + p.method)).font(.he(15)); Spacer(minLength: 4); He("תיקון").font(.he(15, .bold)).foregroundStyle(Ink.accent) }.frame(minHeight: 40).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
            }
            Toggle(isOn: $l.cx) { VStack(alignment: .leading, spacing: 0) { He("השיעור בוטל").font(.he(17, .medium)); if l.cx && got > 0 { He("\(Money.shekel(got)) יעברו ליתרה של התלמיד").font(.he(14)).foregroundStyle(Ink.mute) } } }.tint(Ink.orange)
        } }
    }
    /// What the lock screen offers, here as well. It opens from there with a tap.
    @ViewBuilder private var live: some View {
        let now = store.now, stage = store.doc.stage(first, now)
        if !l.cx && !changed && LessonActions.shown(stage, first, now, early: 7200) {
            Card { VStack(alignment: .leading, spacing: 10) {
                He(stage == .before ? "מתחילים מוקדם?" : LessonActions.head(stage, first, now)).font(.he(17, .bold))
                LessonActions(l: first, early: 7200) { dismiss() }
            } }
        }
    }
    @ViewBuilder private var online: some View {
        // The link may arrive from the other device while the page is open
        if let x = store.doc.lesson(first.id), !changed, OnlineRow.shown(x, store.doc.stage(x, store.now), store.now) { OnlineRow(l: x) }
    }
    @ViewBuilder private var notes: some View {
        if first.start <= store.now && !l.cx {
            Button { go(.wrap(l.id)) } label: {
                HStack(spacing: 11) {
                    Image(systemName: "clock.badge.checkmark").font(.system(size: 19, weight: .semibold)).foregroundStyle(Ink.accent)
                    VStack(alignment: .leading, spacing: 0) { He("מה היה בפועל").font(.he(17, .bold)).foregroundStyle(Ink.text); He("\(first.hours) · \(Day.long(first.taught))").font(.he(14)).foregroundStyle(Ink.mute) }
                    Spacer(); He("תיקון").font(.he(15, .bold)).foregroundStyle(Ink.accent)
                }.padding(14).panel(radius: 20).contentShape(Rectangle())
            }.buttonStyle(PressStyle())
        }
        if let p = store.doc.lastNote(l.sid, before: l.startKey) { LastNote(p: p) }
        NoteCard(l: $l)
    }

    // MARK: Actions

    private func leave() { if changed && !(isNew && l.sid.isEmpty) { askLeave = true } else { dismiss() } }
    private func check() -> Bool {
        guard store.doc.student(l.sid) != nil else { store.fail("בחר תלמיד"); withAnimation { pickStudent = true }; return false }
        guard l.cp.isEmpty || Money.value(l.cp) != nil else { store.fail("המחיר לא תקין"); return false }
        if off {
            l.dr = l.dr.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let d = Money.value(l.dc), d > 0 else { store.fail("כמה להוריד?"); return false }
            var x = l; x.dc = ""; x.cx = false
            guard d <= store.doc.cost(x) + 0.005 else { store.fail("ההנחה גדולה מהמחיר"); return false }
        }
        guard Day.minutes(l.end) > Day.minutes(l.time) else { store.fail("שעת הסיום צריכה להיות אחרי ההתחלה"); return false }
        return true
    }
    private func clean(_ x: Lesson) -> Lesson {
        var y = x
        y.ln = y.ln.trimmingCharacters(in: .whitespacesAndNewlines)
        if y.ml == first.ml, let now = store.doc.lesson(y.id) { y.ml = now.ml }
        return y
    }
    private func save() {
        guard check() else { return }
        let moved = l.date != first.date || l.time != first.time || l.endTime != first.endTime || l.mode != first.mode || l.cp != first.cp || l.cx && !first.cx
        if moved && !later.isEmpty && l.sid == first.sid { askSeries = true } else { commit([]) }
    }
    /// `also`: the later lessons of the fixed hour, which get the same change
    private func commit(_ also: [Lesson]) {
        let old = store.doc, name = store.doc.student(l.sid)
        let shift = Day.gap(first.date, l.date)
        let others = also.map { o -> Lesson in
            var y = o
            y.date = Day.add(o.date, shift); y.time = l.time; y.end = l.endTime; y.mode = l.mode; y.cp = l.cp; y.cx = l.cx
            return y
        }
        var all = series, pays = [Pay]()
        for i in all.indices where i > 0 { all[i].id = UUID().uuidString.lowercased() }
        // A canceled lesson, or one that became dearer, gives its old mark back as money
        if first.paid, !isNew, all[0].cx || store.doc.cost(all[0]) > store.doc.cost(first) + 0.005 {
            let (x, p) = store.opened(all[0]); if let p { all[0] = x; pays = [p] }
        }
        let x = all[0]
        dismiss()
        withAnimation(.snappy) {
            if isNew { store.put(all) } else { store.record(pays, lessons: [clean(x)] + others) }
            ui.day = x.date; ui.month = x.date
        }
        let hits = others.filter { store.clash($0) != nil && !$0.cx }.count
        let text = all.count > 1 ? "נקבעו \(all.count) שיעורים" : isNew ? "השיעור נקבע" : others.isEmpty ? (x.cx && !first.cx ? "השיעור בוטל" : "נשמר") : "\(others.count + 1) שיעורים עודכנו" + (hits > 0 ? ", \(hits) חופפים" : "")
        let time = !isNew && !x.cx && x.start > store.now && (x.date != first.date || x.time != first.time)
        if !isNew && x.cx && !first.cx { store.say(text, Store.Act(title: "החזרה") { store.undo(old) }) }
        else if time, let s = name, let u = Phone.whatsapp(s.anyPhone, text: LessonText.moved(x, s, also: !others.isEmpty, now: store.now)) { store.say(text, Store.Act(title: "לעדכן בוואטסאפ") { UIApplication.shared.open(u) }) }
        else { store.say(text) }
        Buzz.shared.play(x.cx && !first.cx ? .removed : .placed)
    }
}

/// Ready messages about a lesson
enum LessonText {
    private static func when(_ l: Lesson, _ now: Date) -> String { "\(Day.near(l.date, now: now)) (\(Day.short(l.date))) בשעה \(l.time)" }
    private static func place(_ l: Lesson, _ s: Student) -> String { l.isZoom ? (l.link.isEmpty ? " אונליין" : " אונליין: \(l.link)") : "" }
    /// Sent by him, from WhatsApp, after he looked at it
    static func meet(_ l: Lesson, _ s: Student, now: Date) -> String {
        let day = Day.near(l.date, now: now) == "היום" ? "היום" : "ב\(Day.full(l.date))"
        return s.viaParent ? "היי\(s.parentName.isEmpty ? "" : " " + s.parentName) 👋\nמצרף קישור לשיעור של \(s.name) \(day) בשעה \(l.time)\n\(l.link)" : "היי \(s.name) 👋\nמצרף לך קישור לשיעור שלנו \(day) בשעה \(l.time)\n\(l.link)"
    }
    static func reminder(_ l: Lesson, _ s: Student, parent: Bool, now: Date) -> String {
        parent ? "היי\(s.parent.isEmpty ? "" : " " + s.parent), מזכיר את השיעור של \(s.name) \(when(l, now))\(place(l, s))" : "היי \(s.name), מזכיר את השיעור שלנו \(when(l, now))\(place(l, s))"
    }
    static func moved(_ l: Lesson, _ s: Student, also: Bool, now: Date) -> String {
        let head = s.phone.isEmpty ? "היי, השיעור של \(s.name)" : "היי \(s.name), השיעור שלנו"
        return also ? "\(head) עובר לשעה קבועה חדשה: יום \(Day.names[Day.weekday(l.date)]) בשעה \(l.time), החל מ-\(Day.short(l.date))\(place(l, s))" : "\(head) עבר ל\(when(l, now))\(place(l, s))"
    }
}

/// What was written after the previous lesson
struct LastNote: View {
    let p: Lesson
    var body: some View {
        Card { VStack(alignment: .leading, spacing: 3) {
            if !p.ln.isEmpty { He("מה למדתם ב-\(Day.short(p.date))").font(.he(14)).foregroundStyle(Ink.mute); He(p.ln).font(.he(16)).fixedSize(horizontal: false, vertical: true) }
        }.textSelection(.enabled) }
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
