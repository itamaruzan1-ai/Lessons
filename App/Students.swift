import SwiftUI

struct StudentsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let wide: Bool
    @State private var name = ""
    @FocusState private var focus: Bool

    var body: some View {
        let q = name.trimmingCharacters(in: .whitespaces)
        let all = store.doc.students.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        let a = q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Head(title: "תלמידים", wide: wide)
                HStack(spacing: 8) {
                    TextField("חיפוש או שם תלמיד חדש", text: $name).font(.he(17)).focused($focus).submitLabel(.done).onSubmit(add)
                        .padding(.horizontal, 14).frame(height: 50).background(Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    Button(action: add) { He("הוסף").font(.he(17, .bold)).padding(.horizontal, 20).frame(height: 50).background(Ink.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous)).foregroundStyle(Ink.onAccent) }.buttonStyle(PressStyle()).disabled(q.isEmpty).opacity(q.isEmpty ? 0.45 : 1)
                }
                if all.isEmpty { Empty(icon: "person.badge.plus", title: "עוד אין תלמידים", text: "הוסף תלמיד כאן, או טען גיבוי מהאתר דרך ההגדרות") }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: wide ? 2 : 1), spacing: 10) {
                    ForEach(Array(a.enumerated()), id: \.element.id) { i, s in row(s).rise(i) }
                }
            }.padding(.horizontal, wide ? 26 : 16).padding(.bottom, 120)
        }.scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        if store.doc.students.contains(where: { $0.name == n }) { store.say("כבר יש תלמיד בשם הזה"); return }
        let s = Student(name: n)
        withAnimation(.snappy) { store.put(s) }
        name = ""; focus = false
        ui.sheet = .student(s.id)
    }

    private func row(_ s: Student) -> some View {
        let mine = store.doc.lessons.filter { $0.sid == s.id }
        let debt = mine.filter { store.status($0) == .unpaid }.reduce(0) { $0 + store.doc.cost($1) }
        let h = s.rate("home"), z = s.rate("zoom")
        let price = h == 0 && z == 0 ? "ללא מחיר" : [h > 0 ? "\(Money.shekel(h)) בבית" : nil, z > 0 ? "\(Money.shekel(z)) זום" : nil].compactMap { $0 }.joined(separator: " · ")
        return Card(pad: 0) {
            HStack(spacing: 6) {
                Button { ui.sheet = .stats(s.id) } label: {
                    HStack(spacing: 12) {
                        Avatar(name: s.name, size: 48)
                        VStack(alignment: .leading, spacing: 1) {
                            He(s.name).font(.he(18, .bold)).lineLimit(1)
                            He(s.grade.isEmpty ? price : s.grade).font(.he(14)).foregroundStyle(Ink.mute).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if debt > 0 { He(Money.shekel(debt)).font(.he(16, .bold)).foregroundStyle(Ink.red).accessibilityLabel("ממתין לתשלום \(Money.shekel(debt))") }
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle())
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
            }.padding(13)
        }
    }
}

struct StudentPage: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let s: Student

    var body: some View {
        let mine = store.ordered.filter { $0.sid == s.id }
        let past = mine.filter { !$0.cx && $0.finish <= store.now }
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Avatar(name: s.name, size: 74); He(s.name).font(.he(26, .black)).padding(.top, 6)
                    if !s.grade.isEmpty { He(s.grade).font(.he(16)).foregroundStyle(Ink.mute) }
                }.padding(.top, 22)
                contacts
                HStack(spacing: 10) {
                    Big("שיעור חדש", icon: "plus") { ui.sheet = mine.last.map { .repeatLesson($0.id) } ?? .new(store.today) }
                    Big("עריכה", icon: "pencil", tint: Ink.card2, on: Ink.text) { ui.sheet = .student(s.id) }
                }
                if !s.notes.isEmpty { Card { VStack(alignment: .leading, spacing: 5) { Label2("רקע, מה לומדים, קשיים"); He(s.notes).font(.he(16)).textSelection(.enabled) } } }
                Card { HStack { He("מחיר לשיעור").font(.he(15)).foregroundStyle(Ink.mute); Spacer(); He([s.rate("home") > 0 ? "\(Money.shekel(s.rate("home"))) בבית" : nil, s.rate("zoom") > 0 ? "\(Money.shekel(s.rate("zoom"))) זום" : nil].compactMap { $0 }.joined(separator: " · ").ifEmpty("לא הוגדר")).font(.he(16, .bold)) } }
                HStack(spacing: 10) {
                    fact("סה״כ שולם", Money.shekel(mine.filter { $0.paid && !$0.cx }.compactMap { Money.value($0.amount) }.reduce(0, +)))
                    fact("שיעורים שהיו", "\(past.count)")
                }
                HStack(spacing: 10) { fact("אורך נפוץ", usual(past)); fact("בשבוע בממוצע", weekly(past)) }
                if !mine.isEmpty {
                    VStack(alignment: .leading, spacing: 9) { He("כל השיעורים").font(.he(19, .bold)); LazyVStack(spacing: 9) { ForEach(mine.reversed()) { LessonRow(l: $0, showDate: true, named: false) } } }
                }
            }.padding(20)
        }.presentationDragIndicator(.visible)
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
    private func usual(_ a: [Lesson]) -> String {
        let c = Dictionary(grouping: a, by: \.length).mapValues(\.count)
        guard let top = c.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) })?.key else { return "—" }
        return top == 60 ? "רגיל" : top == 120 ? "כפול" : "\(top) דקות"
    }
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
            if let u = Phone.whatsapp(phone) { IconLink(url: u, icon: "message.fill", tint: Color(rgb: 0x1FA855), label: "וואטסאפ אל \(title)") }
        }
    }
}

struct StudentEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var s: Student
    @State private var ask = false
    private let first: Student
    init(_ s: Student) {
        var x = s
        // The old general price is shown in both fields, as on the site
        if x.ph.isEmpty { x.ph = x.price }; if x.pz.isEmpty { x.pz = x.price }
        first = x; _s = State(initialValue: x)
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                SheetTitle("תלמיד") { dismiss() }
                Field(title: "שם", text: $s.name)
                Card { VStack(spacing: 12) {
                    He("מחירון לשיעור").font(.he(17, .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 10) { Field(title: "בבית (₪)", text: $s.ph, keys: .decimalPad); Field(title: "זום (₪)", text: $s.pz, keys: .decimalPad) }
                    Label2("מיקום רגיל"); Choice(value: $s.dm, options: [("home", "פרונטלי בבית"), ("zoom", "זום")])
                } }
                Field(title: "כיתה", text: $s.grade)
                Field(title: "טלפון תלמיד", text: $s.phone, keys: .phonePad, ltr: true)
                HStack(spacing: 10) { Field(title: "איש קשר (הורה)", text: $s.parent); Field(title: "טלפון הורה", text: $s.pph, keys: .phonePad, ltr: true) }
                Field(title: "קישור זום קבוע (לא חובה)", text: $s.zl, keys: .URL, ltr: true)
                VStack(spacing: 6) {
                    Label2("רקע, מה לומדים, קשיים")
                    TextField("", text: $s.notes, axis: .vertical).lineLimit(4...12).font(.he(17)).padding(14).background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).accessibilityLabel("רקע")
                }
                Big("שמור", icon: "checkmark") { save() }
                Button("מחיקת התלמיד", role: .destructive) { ask = true }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44)
            }.padding(20)
        }
        .scrollDismissesKeyboard(.interactively).interactiveDismissDisabled(s != first)
        .confirmationDialog(count == 0 ? "למחוק את \(first.name)?" : count == 1 ? "למחוק את \(first.name) ואת השיעור שלו?" : "למחוק את \(first.name) ואת \(count) השיעורים שלו?", isPresented: $ask, titleVisibility: .visible) {
            Button("מחק", role: .destructive) { dismiss(); store.removeStudent(first.id); store.say("נמחק") }
        }
    }
    private var count: Int { store.doc.lessons.filter { $0.sid == first.id }.count }
    private func save() {
        s.name = s.name.trimmingCharacters(in: .whitespaces)
        guard !s.name.isEmpty else { store.say("חסר שם"); return }
        for p in [s.ph, s.pz] where !p.isEmpty && Money.value(p) == nil { store.say("המחיר לא תקין"); return }
        s.zl = s.zl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.zl.isEmpty && !s.zl.contains("://") { s.zl = "https://" + s.zl }
        s.price = ""
        store.put(s); dismiss(); store.say("נשמר")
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
