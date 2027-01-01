import SwiftUI

struct StudentsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @State private var name = ""
    @State private var archive = false

    var body: some View {
        let q = name.trimmingCharacters(in: .whitespaces)
        let all = store.active, gone = store.doc.students.filter(\.ar).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        let a = q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
        let old = q.isEmpty ? (archive ? gone : []) : gone.filter { $0.name.localizedCaseInsensitiveContains(q) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Head(title: "תלמידים", wide: wide)
                if !all.isEmpty && q.isEmpty {
                    let from = Day.add(store.today, -30), active = Set(store.doc.lessons.filter { !$0.cx && $0.date >= from }.map(\.sid)).count
                    He("\(all.count == 1 ? "תלמיד אחד" : "\(all.count) תלמידים"), \(active) למדו או קבעו בחודש האחרון").font(.he(15)).foregroundStyle(Ink.mute)
                }
                if all.count > 6 { SearchBox(text: $name) }
                if a.isEmpty && old.isEmpty && !q.isEmpty { Big("הוסף את \(q)", icon: "plus", tint: Ink.accent.opacity(0.16), on: Ink.accent) { ui.sheet = .newStudent(q); name = "" } }
                if all.isEmpty && gone.isEmpty { Empty(art: "empty-students", title: "עוד אין תלמידים", text: "לחץ על כפתור הפלוס למטה, או טען גיבוי מהאתר דרך ההגדרות") }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: wide ? 2 : 1), spacing: 10) {
                    ForEach(Array(a.enumerated()), id: \.element.id) { i, s in row(s).rise(i) }
                }
                if !gone.isEmpty && q.isEmpty {
                    Button { withAnimation(.snappy) { archive.toggle() } } label: {
                        HStack(spacing: 8) { Image(systemName: "archivebox.fill"); He("ארכיון (\(gone.count))"); Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).rotationEffect(.degrees(archive ? 180 : 0)) }.font(.he(16, .bold)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
                ForEach(old) { s in row(s).opacity(0.7) }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 120)
        }.scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
    }

    private func row(_ s: Student) -> some View {
        let mine = store.doc.lessons.filter { $0.sid == s.id }
        let debt = mine.filter { store.status($0) == .unpaid }.reduce(0) { $0 + store.due($1) }, credit = store.credit(s.id)
        let next = mine.filter { !$0.cx && $0.finish > store.now }.min { $0.startKey < $1.startKey }
        let exam = store.doc.exams.filter { $0.sid == s.id && $0.date >= store.today && Day.gap(store.today, $0.date) <= 21 }.min { $0.date < $1.date }
        let free = s.rate("home") == 0 && s.rate("zoom") == 0
        let when = next.map { n in "\(Day.near(n.date, now: store.now))\(Day.gap(store.today, n.date) < 7 ? "" : " " + Day.short(n.date)) ב-\(n.time)" }
        return Card(pad: 0) {
            HStack(spacing: 6) {
                Button { ui.sheet = .stats(s.id) } label: {
                    HStack(spacing: 12) {
                        Avatar(id: s.id, size: 50)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) { He(s.name).font(.he(18, .bold)); if !s.grade.isEmpty { He(s.grade).font(.he(13)).foregroundStyle(Ink.mute) } }.lineLimit(1)
                            He(when ?? "אין שיעור קרוב").font(.he(14)).foregroundStyle(Ink.mute).lineLimit(1)
                            if let exam { HStack(spacing: 4) { LuckArt(name: "exam-clover", spare: "🍀", size: 16); He("\(exam.title), \(Day.near(exam.date, now: store.now)) \(Day.short(exam.date))") }.font(.he(14, .medium)).foregroundStyle(Ink.green).lineLimit(1) }
                            if free { He("לא הוגדר מחיר").font(.he(14, .medium)).foregroundStyle(Ink.orange) }
                        }
                        Spacer(minLength: 0)
                        if debt > 0 { He(Money.shekel(debt)).font(.he(17, .bold)).foregroundStyle(Ink.coral).accessibilityLabel("ממתין לתשלום \(Money.shekel(debt))") }
                        else if credit > 0 { He("יתרה \(Money.shekel(credit))").font(.he(15, .bold)).foregroundStyle(Ink.green) }
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle())
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
            }.padding(13)
        }
    }
}

struct SearchBox: View {
    @Binding var text: String
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(Ink.mute)
            Input(text: $text, hint: "חיפוש תלמיד").frame(height: 48)
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.mute).frame(width: 40, height: 44) }.buttonStyle(PressStyle()).accessibilityLabel("ניקוי") }
        }.padding(.horizontal, 14).background(Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

struct StudentPage: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let s: Student

    var body: some View {
        let mine = store.ordered.filter { $0.sid == s.id }
        let past = mine.filter { !$0.cx && $0.finish <= store.now }, next = mine.first { !$0.cx && $0.finish > store.now }
        let owed = store.owed(s.id), credit = store.credit(s.id), hours = past.reduce(0.0) { $0 + Double($1.taught) / 60 }
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Avatar(id: s.id, size: 82); He(s.name).font(.he(27, .black)).padding(.top, 6)
                    if !s.grade.isEmpty || s.ar { He(s.ar ? "בארכיון" : s.grade).font(.he(16)).foregroundStyle(.white.opacity(0.88)) }
                }.foregroundStyle(.white).padding(.vertical, 20).frame(maxWidth: .infinity).background(Ink.night, in: RoundedRectangle(cornerRadius: 28, style: .continuous)).padding(.top, 14)
                HStack(spacing: 10) {
                    Big("שיעור חדש", icon: "plus") { ui.sheet = mine.last.map { .repeatLesson($0.id) } ?? .new(store.today) }
                    Big("עריכה", icon: "pencil", tint: Ink.card2, on: Ink.text) { ui.sheet = .student(s.id) }
                }
                if let next {
                    Button { ui.sheet = .lesson(next.id) } label: {
                        HStack(spacing: 12) {
                            PlaceArt(zoom: next.isZoom, size: 40, meet: !next.link.isEmpty)
                            VStack(alignment: .leading, spacing: 0) { He(next.start <= store.now ? "מתקיים עכשיו" : "השיעור הבא").font(.he(14)).foregroundStyle(Ink.mute); He("\(Day.near(next.date, now: store.now)) \(Day.short(next.date)), \(next.hours)").font(.he(17, .bold)).foregroundStyle(Ink.text) }
                            Spacer(minLength: 0); Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
                        }.padding(14).panel(radius: 20).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
                if let p = store.doc.lastNote(s.id, before: next?.startKey ?? "9999") { LastNote(p: p) }
                Card(tint: owed > 0 ? Ink.coral : nil) { HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        He(owed > 0 ? "ממתין לתשלום" : credit > 0 ? "יתרה לשיעור הבא" : "תשלומים").font(.he(14)).foregroundStyle(Ink.mute)
                        He(owed > 0 ? Money.shekel(owed) : credit > 0 ? Money.shekel(credit) : "הכל שולם").font(.he(24, .black)).foregroundStyle(owed > 0 ? Ink.coral : Ink.green)
                    }
                    Spacer()
                    Button { ui.sheet = .settle(s.id) } label: { He("רישום תשלום").font(.he(15, .bold)).padding(.horizontal, 15).frame(minHeight: 44).modifier(TealPill(radius: 22)) }.buttonStyle(PressStyle())
                } }
                ExamList(s: s)
                if !store.bills(s.id).isEmpty {
                    Button { ui.sheet = .bills(s.id) } label: {
                        HStack(spacing: 12) { Image("WalletS").resizable().scaledToFit().frame(width: 36, height: 36); He("סיכומים ששלחתי").font(.he(17, .bold)).foregroundStyle(Ink.text); Spacer(); He("\(store.bills(s.id).count)").font(.he(16, .bold)).foregroundStyle(Ink.mute); Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute) }.padding(14).panel(radius: 20).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
                contacts
                if !s.notes.isEmpty { Card { VStack(alignment: .leading, spacing: 5) { Label2("רקע, מה לומדים, קשיים"); He(s.notes).font(.he(16)).textSelection(.enabled) } } }
                Card { HStack { He("תעריף לשעה").font(.he(15)).foregroundStyle(Ink.mute); Spacer(); He(rates).font(.he(16, .bold)) } }
                HStack(spacing: 10) { fact("סה״כ שולם", Money.shekel(total(mine))); fact("שיעורים שהיו", "\(past.count)") }
                HStack(spacing: 10) { fact("שעות לימוד", Money.plain((hours * 10).rounded() / 10)); fact("בשבוע בממוצע", weekly(past)) }
                if !mine.isEmpty {
                    VStack(alignment: .leading, spacing: 9) { He("כל השיעורים").font(.he(19, .bold)); LazyVStack(spacing: 9) { ForEach(mine.reversed()) { LessonRow(l: $0, showDate: true, named: false) } } }
                }
            }.padding(20)
        }.presentationDragIndicator(.visible)
    }
    private var rates: String {
        [s.rate("home") > 0 ? "\(Money.shekel(s.rate("home"))) בבית" : nil, s.rate("zoom") > 0 ? "\(Money.shekel(s.rate("zoom"))) אונליין" : nil].compactMap { $0 }.joined(separator: " · ").ifEmpty("לא הוגדר")
    }
    private func total(_ mine: [Lesson]) -> Double {
        let marked = mine.filter { $0.paid && !$0.cx }.reduce(0) { $0 + (Money.value($1.amount) ?? 0) }
        return Doc.cents(store.doc.pays.filter { $0.sid == s.id }.reduce(marked) { $0 + $1.amount })
    }

    @ViewBuilder private var contacts: some View {
        if !s.phone.isEmpty || !s.pph.isEmpty {
            Card { VStack(spacing: 10) {
                if !s.phone.isEmpty { Contact(title: "התלמיד", phone: s.phone) }
                if !s.pph.isEmpty { Contact(title: s.parent.isEmpty ? "הורה" : s.parent, phone: s.pph) }
            } }
        }
    }
    private func fact(_ t: String, _ v: String) -> some View { Card { VStack(alignment: .leading, spacing: 2) { He(t).font(.he(14)).foregroundStyle(Ink.mute); He(v).font(.he(22, .black)).lineLimit(1).minimumScaleFactor(0.6) } } }
    private func weekly(_ a: [Lesson]) -> String {
        guard let f = a.first else { return "—" }
        return Money.plain(Double(a.count) / max(1, Double(Day.gap(f.date, store.today) + 1) / 7))
    }
}

struct Contact: View {
    let title: String, phone: String
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) { He(title).font(.he(16, .bold)); Text(verbatim: phone).font(.he(14)).foregroundStyle(Ink.mute).environment(\.layoutDirection, .leftToRight) }
            Spacer()
            if let u = Phone.call(phone) { IconLink(url: u, icon: "phone.fill", tint: Color(rgb: 0x2563EB), label: "חיוג אל \(title)") }
            if let u = Phone.whatsapp(phone) { IconLink(url: u, icon: "whatsapp", tint: Color(rgb: 0x1FA855), label: "וואטסאפ אל \(title)") }
        }
    }
}

struct StudentEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var s: Student
    @State private var ask = false
    @State private var colors = false
    @State private var box = false
    @State private var when = false
    /// The parent of another student: whose
    @State private var joined = false
    @State private var kin = ""
    private let first: Student, isNew: Bool, saved: (Student) -> Void
    init(_ s: Student, isNew: Bool = false, saved: @escaping (Student) -> Void = { _ in }) {
        self.isNew = isNew; self.saved = saved
        var x = s
        // The old general price is shown in both fields, as on the site
        if x.ph.isEmpty { x.ph = x.price }; if x.pz.isEmpty { x.pz = x.price }
        if isNew && x.tone.isEmpty { var d = Store.shared.doc; d.students.append(x); x.tone = d.colored().student(x.id)?.tone ?? "0" }
        first = x; _s = State(initialValue: x)
        let k = Store.shared.doc.siblings(x).first?.id ?? ""
        _joined = State(initialValue: !k.isEmpty); _kin = State(initialValue: k)
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Card { VStack(spacing: 14) {
                    HStack(alignment: .bottom, spacing: 12) {
                        Button { withAnimation(.snappy) { colors.toggle() } } label: {
                            Clay(letter: String(s.name.prefix(1)), tone: Int(s.tone) ?? 0, size: 56).overlay(alignment: .bottomTrailing) {
                                Image(systemName: "paintpalette.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Ink.onAccent).frame(width: 22, height: 22).background(Ink.accent, in: Circle()).overlay(Circle().strokeBorder(Ink.card, lineWidth: 2)).offset(x: 4, y: 3)
                            }
                        }.buttonStyle(PressStyle()).accessibilityLabel("בחירת צבע")
                        Field(title: "שם", text: $s.name)
                    }
                    if colors {
                        Flow(spacing: 0) { ForEach(0..<Ink.tones.count, id: \.self) { i in
                            swatch(i)
                        } }.transition(.opacity)
                    }
                    Field(title: "כיתה", text: $s.grade)
                } }
                Card { VStack(spacing: 12) {
                    head("תעריף לשעה")
                    HStack(spacing: 10) { Field(title: "בבית", text: $s.ph, keys: .decimalPad); Field(title: "אונליין", text: $s.pz, keys: .decimalPad) }
                    if (s.ph.isEmpty && s.pz.isEmpty), let u = usual { Button { withAnimation(.snappy) { s.ph = u.0; s.pz = u.1 } } label: { He("כמו אצל רוב התלמידים: ₪\(u.0) בבית, ₪\(u.1) אונליין").font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }.buttonStyle(PressStyle()) }
                    Label2("מיקום רגיל"); Choice(value: $s.dm, options: [("home", "בבית"), ("zoom", "אונליין")], art: ["home": "HomeS", "zoom": "ZoomS"])
                    if !s.zl.isEmpty { Field(title: "קישור זום קיים", text: $s.zl, keys: .URL, ltr: true) }
                } }
                Card { VStack(spacing: 12) {
                    head("פרטי קשר")
                    Field(title: "טלפון התלמיד", text: $s.phone, keys: .phonePad, ltr: true)
                    if !others.isEmpty {
                        Toggle(isOn: Binding(get: { joined }, set: { v in withAnimation(.snappy) { joined = v; if !v { kin = "" } } })) {
                            VStack(alignment: .leading, spacing: 0) { He("הורה קיים").font(.he(16, .bold)); He("אח או אחות של תלמיד אחר").font(.he(14)).foregroundStyle(Ink.mute) }
                        }.tint(Ink.green)
                        if joined {
                            Menu { ForEach(others) { o in Button(o.name) { join(o) } } } label: {
                                HStack { He(store.doc.student(kin).map { "אותו הורה כמו \($0.name)" } ?? "של מי ההורה?").font(.he(16, .bold)); Spacer(); Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .bold)) }
                                    .foregroundStyle(kin.isEmpty ? Ink.accent : Ink.text).padding(.horizontal, 14).frame(minHeight: 48).background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            }
                            He("בסיכום להורה תופיע אפשרות לצרף את שניהם לתמונה אחת.").font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 10) { Field(title: "שם ההורה", text: $s.parent); Field(title: "טלפון ההורה", text: $s.pph, keys: .phonePad, ltr: true) }
                    if !s.pph.isEmpty || !s.parent.isEmpty { Choice(value: Binding(get: { s.parentIs }, set: { s.pg = $0 }), options: [("f", "אמא"), ("m", "אבא")]) }
                } }
                Card { VStack(spacing: 8) {
                    head("רקע, מה לומדים, קשיים")
                    TextField("", text: $s.notes, axis: .vertical).lineLimit(4...12).font(.he(17)).padding(14).background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).accessibilityLabel("רקע")
                } }
                if !isNew {
                    Button { box = true } label: { HStack(spacing: 8) { Image(systemName: first.ar ? "tray.and.arrow.up.fill" : "archivebox.fill"); He(first.ar ? "החזרה מהארכיון" : "העברה לארכיון") }.font(.he(16, .bold)).foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 50).background(Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous)) }.buttonStyle(PressStyle()).padding(.top, 8)
                }
                if !isNew { Button("מחיקת התלמיד", role: .destructive) { ask = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44).buttonStyle(PressStyle()).padding(.top, 18) }
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }
        .modifier(Pinned(title: isNew ? "תלמיד חדש" : "עריכת תלמיד", sub: s.name, close: { dismiss() }) { Big(isNew ? "הוסף תלמיד" : "שמור שינויים", icon: "checkmark", quiet: true) { save() } })
        .scrollDismissesKeyboard(.interactively).interactiveDismissDisabled(s != first || joined && kin.isEmpty)
        .sheet(isPresented: $when) {
            RateSheet(old: first, new: s) { day in
                when = false
                withAnimation(.snappy) { store.reprice(s, from: day); tell() }; saved(s); dismiss(); store.say("המחיר עודכן"); Buzz.shared.play(.placed)
            }.environmentObject(store)
        }
        .confirmationDialog(first.ar ? "להחזיר את \(first.name) לרשימה?" : ahead > 0 ? "להעביר את \(first.name) לארכיון? \(ahead == 1 ? "שיעור אחד שכבר נקבע יישאר" : "\(ahead) שיעורים שכבר נקבעו יישארו") בלוח" : "להעביר את \(first.name) לארכיון? השיעורים והתשלומים נשמרים", isPresented: $box, titleVisibility: .visible) {
            Button(first.ar ? "החזר" : "העבר לארכיון") { archive() }
        }
        .confirmationDialog(count == 0 ? "למחוק את \(first.name)?" : count == 1 ? "למחוק את \(first.name) ואת השיעור שלו?" : "למחוק את \(first.name) ואת \(count) השיעורים שלו?", isPresented: $ask, titleVisibility: .visible) {
            Button("מחק", role: .destructive) { let old = store.doc; dismiss(); store.removeStudent(first.id); store.say("נמחק", Store.Act(title: "ביטול") { store.undo(old) }); Buzz.shared.play(.removed) }
        }
    }
    private var others: [Student] { store.active.filter { $0.id != first.id } }
    /// The others get the same parent, only once this one is really saved
    private func tell() { for k in store.doc.family(s, with: kin).dropFirst() { store.put(k) } }
    private func join(_ o: Student) {
        withAnimation(.snappy) {
            kin = o.id
            // Whatever is already known about that parent, from either side
            if !o.parent.isEmpty { s.parent = o.parent }; if !o.pph.isEmpty { s.pph = o.pph }; if !o.pg.isEmpty { s.pg = o.pg }
        }
    }
    private var ahead: Int { store.doc.lessons.filter { $0.sid == first.id && !$0.cx && $0.start > store.now }.count }
    private func archive() {
        var x = first; x.ar.toggle()
        dismiss(); withAnimation(.snappy) { store.put(x) }; store.say(x.ar ? "\(x.name) בארכיון" : "\(x.name) חזר לרשימה")
    }
    private func swatch(_ i: Int) -> some View {
        let id = String(i), on = s.tone == id
        return Button { withAnimation(.snappy) { s.tone = id } } label: {
            Clay(letter: "", tone: i, size: 32).padding(4)
                .overlay(Circle().strokeBorder(on ? Ink.text : Color.clear, lineWidth: 2))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(PressStyle()).accessibilityLabel("צבע \(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func head(_ t: String) -> some View { He(t).font(.he(17, .bold)).frame(maxWidth: .infinity, alignment: .leading) }
    /// The most common price of each kind
    private var usual: (String, String)? {
        func top(_ m: String) -> String? {
            let a = store.doc.students.map { $0.rate(m) }.filter { $0 > 0 }
            return Dictionary(grouping: a) { $0 }.max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }.map { Money.plain($0.key) }
        }
        guard let h = top("home"), let z = top("zoom") else { return nil }
        return (h, z)
    }
    private var count: Int { store.doc.lessons.filter { $0.sid == first.id }.count }
    private func save() {
        s.name = s.name.trimmingCharacters(in: .whitespaces)
        guard !s.name.isEmpty else { store.fail("חסר שם"); return }
        if isNew && store.doc.students.contains(where: { $0.name == s.name }) { store.fail("כבר יש תלמיד בשם הזה"); return }
        for p in [s.ph, s.pz] where !p.isEmpty && Money.value(p) == nil { store.fail("המחיר לא תקין"); return }
        s.zl = s.zl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.zl.isEmpty && !s.zl.contains("://") { s.zl = "https://" + s.zl }
        s.price = ""
        if joined && kin.isEmpty { store.fail("בחר של מי ההורה"); return }
        let all = store.doc.family(s, with: kin); s = all[0]
        // A price that was there and is another one now: from when?
        if !isNew, ["home", "zoom"].contains(where: { first.rate($0) > 0 && first.rate($0) != s.rate($0) }), store.doc.lessons.contains(where: { $0.sid == s.id }) { when = true; return }
        withAnimation(.snappy) { store.put(s); tell() }; saved(s); dismiss(); store.say(isNew ? "\(s.name) נוסף" : "נשמר"); Buzz.shared.play(.placed)
    }
}

struct SheetTitle: View {
    let t: String, close: () -> Void
    init(_ t: String, close: @escaping () -> Void) { self.t = t; self.close = close }
    var body: some View {
        HStack { He(t).font(.he(24, .black)); Spacer(); Button(action: close) { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.mute).frame(width: 44, height: 44).background(Ink.card2, in: Circle()) }.buttonStyle(PressStyle()).accessibilityLabel("סגור") }
    }
}

extension String { func ifEmpty(_ o: String) -> String { isEmpty ? o : self } }
