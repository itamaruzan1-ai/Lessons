import SwiftUI

/// Art that may not have arrived from the illustrator yet
struct LuckArt: View {
    let name: String, spare: String, size: CGFloat
    var body: some View {
        if UIImage(named: name) != nil { Image(name).resizable().scaledToFit().frame(width: size, height: size) }
        else if !spare.isEmpty { Text(verbatim: spare).font(.system(size: size * 0.72)).frame(width: size, height: size) }
    }
}

/// A clover that lands and sways, with stars around it. When the wish is sent it flies off and the stars burst.
struct LuckScene: View {
    let sent: Bool
    @State private var landed = false
    @State private var sway = false
    @Environment(\.accessibilityReduceMotion) private var still
    private let stars: [(x: CGFloat, y: CGFloat, size: CGFloat, wait: Double)] = [(-52, -34, 17, 0), (44, -38, 25, 0.5), (56, -8, 13, 0.9), (-46, 40, 19, 1.3)]

    var body: some View {
        ZStack {
            LuckArt(name: "exam-paper", spare: "", size: 88).rotationEffect(.degrees(landed ? -4 : -14)).offset(x: -10, y: landed ? -6 : 34).opacity(landed ? 1 : 0)
            ForEach(0..<stars.count, id: \.self) { i in star(i) }
            LuckArt(name: "exam-clover", spare: "🍀", size: 66)
                .rotationEffect(.degrees(landed ? (sway ? 7 : -7) : -160))
                .scaleEffect(sent ? 1.5 : landed ? 1 : 0.2)
                .offset(x: 24, y: sent ? -110 : 20).opacity(sent ? 0 : landed ? 1 : 0)
                .shadow(color: .black.opacity(0.3), radius: 8, y: 6)
        }
        .frame(width: 116, height: 108).accessibilityHidden(true)
        .animation(.easeIn(duration: 0.75), value: sent)
        .onAppear {
            if still { landed = true; return }
            withAnimation(.spring(duration: 0.9, bounce: 0.45).delay(0.15)) { landed = true }
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true).delay(1.1)) { sway = true }
        }
    }
    private func star(_ i: Int) -> some View {
        let s = stars[i], far: CGFloat = sent ? 2.3 : 1
        let glow: Double = sent ? 0 : landed ? (sway ? 1 : 0.35) : 0
        return LuckArt(name: "exam-star", spare: "✨", size: s.size)
            .scaleEffect(sent ? 1.6 : sway ? 1.1 : 0.7).opacity(glow)
            .offset(x: s.x * far, y: s.y * far)
            .animation(still ? nil : .easeInOut(duration: 1.3).repeatForever(autoreverses: true).delay(s.wait), value: sway)
            .animation(.easeOut(duration: 0.7), value: sent)
    }
}

/// On the home screen from the evening before the exam until it begins
struct LuckCard: View {
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL
    let e: Exam
    @State private var sent = false
    @State private var askWho = false

    var body: some View {
        if let s = store.doc.student(e.sid) {
            let phone = s.phone.isEmpty ? s.pph : s.phone
            let day = e.date == store.today ? "היום" : "מחר"
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    He("ל\(s.name) יש \(day)").font(.he(16, .medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
                    He(e.title).font(.he(23, .black)).lineLimit(2).minimumScaleFactor(0.7)
                    if !e.time.isEmpty { He("בשעה \(e.time)").font(.he(15)).foregroundStyle(.white.opacity(0.9)) }
                    Button { if s.viaParent && s.parentIs.isEmpty { askWho = true } else { wish(s, phone) } } label: {
                        HStack(spacing: 7) {
                            if sent { Image(systemName: "checkmark").font(.system(size: 14, weight: .black)) } else if !phone.isEmpty { Glyph(name: "whatsapp", size: 14) }
                            He(sent ? "בהצלחה!" : phone.isEmpty ? "איחלתי" : "לאחל בהצלחה")
                        }.font(.he(16, .bold)).foregroundStyle(Color(rgb: 0x07353A)).padding(.horizontal, 16).frame(minHeight: 44).background(.white, in: Capsule()).contentTransition(.opacity)
                    }.buttonStyle(PressStyle(quiet: true)).disabled(sent).padding(.top, 7)
                }
                Spacer(minLength: 0)
                LuckScene(sent: sent)
            }
            .foregroundStyle(.white).padding(16)
            .background(LinearGradient(colors: [Color(rgb: 0x0E8F7F), Color(rgb: 0x2A3BC8)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)))
            .overlay(alignment: .topTrailing) {
                Button { done() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.75)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel("לא עכשיו")
            }
            .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
            .confirmationDialog("יש רק את המספר של \(s.parent.isEmpty ? "ההורה" : s.parent). מי זה?", isPresented: $askWho, titleVisibility: .visible) {
                Button("אמא") { know(s, "f", phone) }
                Button("אבא") { know(s, "m", phone) }
            }
        }
    }
    /// Asked once, and kept with the student
    private func know(_ s: Student, _ who: String, _ phone: String) { var x = s; x.pg = who; store.put(x); wish(x, phone) }
    /// The clover flies first, and only then WhatsApp opens
    private func wish(_ s: Student, _ phone: String) {
        let url = Phone.whatsapp(phone, text: e.wish(s, now: store.now))
        Buzz.shared.play(.placed)
        withAnimation(.snappy) { sent = true }
        Task {
            try? await Task.sleep(nanoseconds: 850_000_000)
            if let url { openURL(url) }
            try? await Task.sleep(nanoseconds: 500_000_000)
            done()
        }
    }
    private func done() { var x = e; x.wished = true; withAnimation(.snappy) { store.put(x) } }
}

/// In the student's page
struct ExamList: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let s: Student
    var body: some View {
        let a = store.doc.exams.filter { $0.sid == s.id && $0.date >= store.today }.sorted { ($0.date, $0.time) < ($1.date, $1.time) }
        Card { VStack(spacing: 6) {
            HStack {
                He("מבחנים").font(.he(17, .bold)); Spacer()
                Button { ui.sheet = .exam(s.id) } label: { HStack(spacing: 5) { Image(systemName: "plus").font(.system(size: 12, weight: .bold)); He("הוספת מבחן") }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle())
            }
            ForEach(a) { e in
                Rectangle().fill(Ink.line).frame(height: 1)
                Button { ui.sheet = .editExam(e.id) } label: {
                    HStack(spacing: 11) {
                        LuckArt(name: "exam-clover", spare: "🍀", size: 30)
                        VStack(alignment: .leading, spacing: 0) { He(e.title).font(.he(16, .bold)).foregroundStyle(Ink.text); He(Day.full(e.date) + (e.time.isEmpty ? "" : " בשעה \(e.time)")).font(.he(14)).foregroundStyle(Ink.mute) }
                        Spacer(minLength: 4)
                        He(left(e)).font(.he(14, .bold)).foregroundStyle(Ink.green)
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(PressStyle())
            }
        } }
    }
    private func left(_ e: Exam) -> String {
        let n = Day.gap(store.today, e.date)
        return n == 0 ? "היום" : n == 1 ? "מחר" : n == 2 ? "בעוד יומיים" : "בעוד \(n) ימים"
    }
}

struct ExamSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var e: Exam
    @State private var timed: Bool
    private let isNew: Bool
    init(_ e: Exam, isNew: Bool) { _e = State(initialValue: e); _timed = State(initialValue: !e.time.isEmpty); self.isNew = isNew }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Card { VStack(spacing: 13) {
                    HStack { He("יום \(Day.names[Day.weekday(e.date)])").font(.he(17, .bold)).foregroundStyle(Ink.accent); Spacer()
                        DatePicker("תאריך המבחן", selection: Binding(get: { Day.date(e.date, "12:00") }, set: { e.date = Day.key($0) }).ticking(), displayedComponents: .date).labelsHidden()
                    }
                    Toggle(isOn: $timed) { He("ידוע באיזו שעה").font(.he(17)) }.tint(Ink.green).onChange(of: timed) { e.time = timed ? "09:00" : "" }
                    if timed {
                        HStack { He("שעה").font(.he(17)); Spacer()
                            DatePicker("שעת המבחן", selection: Binding(get: { Day.date(e.date, e.time.isEmpty ? "09:00" : e.time) }, set: { e.time = Day.time($0) }).ticking(), displayedComponents: .hourAndMinute).labelsHidden()
                        }
                    }
                } }
                Card { Field(title: "באיזה מקצוע? (לא חובה)", text: $e.subject) }
                He("בערב שלפני וביום המבחן יופיע במסך הבית כרטיס לאחל בהצלחה, ובבוקר תגיע תזכורת.").font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !isNew { Button("מחיקת המבחן", role: .destructive) { remove() }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44).buttonStyle(PressStyle(quiet: true)) }
            }.padding(.horizontal, 20).padding(.bottom, 20).animation(.snappy, value: timed)
        }
        .scrollDismissesKeyboard(.interactively)
        .modifier(Pinned(title: isNew ? "מבחן חדש" : "עריכת מבחן", sub: store.doc.student(e.sid)?.name ?? "", close: { dismiss() }) {
            Big(isNew ? "הוסף מבחן" : "שמור שינויים", icon: "checkmark", quiet: true) { save() }
        })
    }
    private func save() {
        guard e.date >= store.today else { store.fail("התאריך כבר עבר"); return }
        var x = e; x.subject = x.subject.trimmingCharacters(in: .whitespaces); x.wished = false
        dismiss(); withAnimation(.snappy) { store.put(x) }; store.say(isNew ? "המבחן נוסף" : "נשמר"); Buzz.shared.play(.placed)
    }
    private func remove() {
        let old = store.doc
        dismiss(); withAnimation(.snappy) { store.removeExam(e.id) }
        store.say("נמחק", Store.Act(title: "ביטול") { store.undo(old) }); Buzz.shared.play(.removed)
    }
}
