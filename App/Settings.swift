import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var peer: PeerSync
    @Environment(\.dismiss) private var dismiss
    @AppStorage("theme") private var theme = "dark"
    @AppStorage("fs") private var fs = 1.0
    @AppStorage("owner") private var owner = "איתמר"
    @AppStorage("askPaid") private var askPaid = true
    @AppStorage("liveOn") private var liveOn = true
    @AppStorage("liveLead") private var liveLead = 30
    @AppStorage("backupName") private var backupName = ""
    @AppStorage("backupFailed") private var backupFailed = false
    @State private var allowed = true
    @State private var typed = ""
    @State private var picking = false
    @State private var shareFile: URL?

    private let before = [(0, "ללא"), (5, "5 דק׳"), (10, "10 דק׳"), (15, "רבע שעה"), (30, "חצי שעה"), (60, "שעה"), (120, "שעתיים"), (1440, "יום")]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                SheetTitle("הגדרות") { dismiss() }
                looks; reminders; live; colors; link; backup
                Text("גרסה \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · הכל נשמר במכשיר").font(.he(13)).foregroundStyle(Ink.mute).padding(.bottom, 20)
            }.padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .task { shareFile = Backup.export(store.doc); allowed = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus != .denied }
    }

    private func section<C: View>(_ t: String, _ icon: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(t, systemImage: icon).font(.he(17, .bold)).foregroundStyle(Ink.accent)
            Card { VStack(alignment: .leading, spacing: 14) { c() } }
        }
    }
    private func note(_ t: String) -> some View { Text(t).font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true) }

    private var looks: some View {
        section("מראה", "paintbrush.fill") {
            Choice(value: $theme, options: [("dark", "כהה"), ("light", "בהיר"), ("auto", "אוטומטי")])
            VStack(spacing: 6) { Label2("גודל טקסט"); Choice(value: $fs, options: [(0.9, "קטן"), (1.0, "רגיל"), (1.15, "גדול"), (1.3, "ענק")]) }
            Field(title: "השם בברכה", text: $owner)
        }
    }

    private var reminders: some View {
        section("תזכורות", "bell.badge.fill") {
            if !allowed {
                Button { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } label: { Label("ההתראות כבויות. לחץ כדי להפעיל בהגדרות האייפון", systemImage: "bell.slash.fill").font(.he(15, .bold)).foregroundStyle(Ink.red).multilineTextAlignment(.leading) }
            }
            row("לפני השיעור") {
                Picker("לפני השיעור", selection: Binding(get: { store.doc.before }, set: { store.set("rb", "\($0)") })) {
                    ForEach(before, id: \.0) { Text($0.1).tag($0.0) }
                    if !before.contains(where: { $0.0 == store.doc.before }) { Text("\(store.doc.before) דק׳").tag(store.doc.before) }
                }
            }
            Toggle(isOn: Binding(get: { !store.doc.morning.isEmpty }, set: { store.set("rm", $0 ? "08:00" : "") })) { Text("סיכום בבוקר יום שיש בו שיעורים").font(.he(17)) }.tint(Ink.green)
            if !store.doc.morning.isEmpty {
                row("שעת הסיכום") { DatePicker("שעת הסיכום", selection: Binding(get: { Day.date(store.today, store.doc.morning) }, set: { store.set("rm", Day.time($0)) }), displayedComponents: .hourAndMinute).labelsHidden() }
            }
            Toggle(isOn: $askPaid) { Text("בסוף שיעור לשאול אם שולם").font(.he(17)) }.tint(Ink.green).onChange(of: askPaid) { Task { await store.settle() } }
            note("בלחיצה ארוכה על ההתראה אפשר לסמן ביט, מזומן או פייבוקס בלי לפתוח את האפליקציה.")
        }
    }

    private var live: some View {
        section("ספירה לאחור חיה", "timer") {
            Toggle(isOn: $liveOn) { Text("\u{200F}Dynamic Island ומסך הנעילה").font(.he(17)) }.tint(Ink.green).onChange(of: liveOn) { Task { await LiveLessons.update(store.doc) } }
            if liveOn {
                row("מתי תופיע") { Picker("מתי תופיע", selection: $liveLead) { ForEach([10, 15, 30, 45, 60, 90], id: \.self) { Text("\($0) דק׳ לפני").tag($0) } }.onChange(of: liveLead) { Task { await LiveLessons.restart(store.doc) } } }
                if !LiveLessons.allowed { note("הפעילויות החיות כבויות לאפליקציה הזו בהגדרות האייפון.") }
                if #available(iOS 26.0, *) { note("מתוזמנת מראש לשיעורים הקרובים. פתח את האפליקציה פעם בכמה ימים כדי שגם הבאים יתוזמנו.") }
                else { note("בגרסת iOS הזו היא מתחילה רק כשפותחים את האפליקציה סמוך לשיעור. מ-iOS 26 היא עולה לבד. ההתראות הרגילות עובדות בכל מקרה.") }
            }
        }
    }

    private var colors: some View {
        section("צבעי שיעורים", "paintpalette.fill") {
            swatches("ch", "שיעור בבית"); swatches("cz", "שיעור בזום"); swatches("cc", "שיעור שבוטל")
        }
    }
    private func swatches(_ k: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(t).font(.he(15)).foregroundStyle(Ink.mute)
            Flow(spacing: 4) { ForEach(Ink.palette, id: \.id) { c in
                let on = store.doc.setting(k) == c.id
                Button { withAnimation(.snappy) { store.set(k, c.id) } } label: {
                    Circle().fill(Color(rgb: c.rgb).gradient).frame(width: 32, height: 32).overlay { if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .black)).foregroundStyle(.white) } }
                        .padding(3).overlay(Circle().strokeBorder(on ? Ink.text : .clear, lineWidth: 2)).frame(width: 44, height: 44)
                }.buttonStyle(PressStyle()).accessibilityLabel(c.name).accessibilityAddTraits(on ? .isSelected : [])
            } }
        }
    }

    private var link: some View {
        section("חיבור אייפון ואייפד", "link") {
            if peer.code.isEmpty {
                note("החיבור ישיר בין המכשירים, מוצפן ובלי שרת. צור קוד במכשיר אחד והקלד אותו בשני.")
                Big("יצירת קוד", icon: "key.fill") { peer.pair(PeerSync.make()) }
                HStack(alignment: .bottom, spacing: 8) {
                    Field(title: "או קוד מהמכשיר השני", text: $typed, ltr: true)
                    Button { let c = PeerSync.clean(typed); if c.count == 8 { peer.pair(c); typed = "" } else { store.say("בקוד יש 8 אותיות וספרות") } } label: { Text("חבר").font(.he(17, .bold)).padding(.horizontal, 18).frame(height: 48).background(Ink.accent, in: RoundedRectangle(cornerRadius: 13)).foregroundStyle(Ink.onAccent) }.buttonStyle(PressStyle())
                }
            } else {
                HStack { PeerLine(); Spacer(); Text(verbatim: "\(peer.code.prefix(4))-\(peer.code.suffix(4))").font(.system(size: 21, weight: .bold, design: .monospaced)).environment(\.layoutDirection, .leftToRight).textSelection(.enabled) }
                note(peer.last.map { "סונכרן לאחרונה: \(Day.near(Day.key($0))) \(Day.time($0))" } ?? "הקלד את הקוד הזה במכשיר השני, בהגדרות.")
                note("הסנכרון קורה כששני המכשירים קרובים והאפליקציה פתוחה בשניהם.")
                Button("ניתוק") { peer.unpair() }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44)
            }
        }
    }

    private var backup: some View {
        section("גיבוי ושחזור", "externaldrive.fill") {
            Button { picking = true } label: {
                HStack { VStack(alignment: .leading, spacing: 1) { Text("תיקיית גיבוי אוטומטי").font(.he(17, .medium)).foregroundStyle(Ink.text); Text(backupName.isEmpty ? "לא נבחרה" : backupName).font(.he(14)).foregroundStyle(backupName.isEmpty ? Ink.orange : Ink.mute) }; Spacer(); Text(backupName.isEmpty ? "בחירה" : "החלפה").font(.he(16, .bold)) }.contentShape(Rectangle())
            }.fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { r in
                guard case .success(let u) = r else { return }
                if Backup.choose(u) { Backup.daily(store.doc); store.say(backupFailed ? "אי אפשר לכתוב לתיקייה הזו" : "הגיבוי נשמר") } else { store.say("אי אפשר להשתמש בתיקייה הזו") }
            }
            if backupFailed { Label("הגיבוי האחרון נכשל. בחר תיקייה מחדש", systemImage: "exclamationmark.triangle.fill").font(.he(15, .bold)).foregroundStyle(Ink.red) }
            note("בחר תיקייה תחת ״ב-iPhone שלי״ כדי שהגיבוי יישאר במכשיר גם אם האפליקציה תימחק. נשמר קובץ אחד לכל יום שימוש.")
            Rectangle().fill(Ink.line).frame(height: 1)
            if let u = shareFile { ShareLink(item: u) { Label("ייצוא גיבוי עכשיו", systemImage: "square.and.arrow.up").font(.he(17, .medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) } }
            ImportButton { Label("טעינת גיבוי (גם מהאתר)", systemImage: "square.and.arrow.down").font(.he(17, .medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
        }
    }

    private func row<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View { HStack { Text(t).font(.he(17)); Spacer(); c() }.frame(minHeight: 40) }
}

/// Picks a backup file, shows what is in it, and asks before replacing anything
struct ImportButton<L: View>: View {
    @EnvironmentObject var store: Store
    var done: () -> Void = {}
    @ViewBuilder var label: L
    @State private var picking = false
    @State private var found: Doc?
    @State private var problem: String?

    var body: some View {
        Button { picking = true } label: { label }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .plainText]) { r in
                guard case .success(let u) = r else { return }
                let open = u.startAccessingSecurityScopedResource()
                defer { if open { u.stopAccessingSecurityScopedResource() } }
                do {
                    let d = try Doc.read(Data(contentsOf: u))
                    if store.doc.students.isEmpty && store.doc.lessons.isEmpty { finish(d, false) } else { found = d }
                } catch { problem = (error as? BadFile)?.why ?? "לא הצלחתי לקרוא את הקובץ" }
            }
            .confirmationDialog(found.map { "בקובץ: \($0.students.count) תלמידים, \($0.lessons.count) שיעורים" } ?? "", isPresented: Binding(get: { found != nil }, set: { if !$0 { found = nil } }), titleVisibility: .visible, presenting: found) { d in
                Button("מיזוג עם מה שיש כאן") { finish(d, false) }
                Button("החלפת הכל בקובץ", role: .destructive) { finish(d, true) }
            } message: { _ in Text("במיזוג העדכון החדש יותר נשמר. החלפה מוחקת מה שלא בקובץ, גם במכשיר המחובר.") }
            .alert("הקובץ לא נטען", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("הבנתי") {} } message: { Text(problem ?? "") }
    }
    private func finish(_ d: Doc, _ replace: Bool) {
        withAnimation(.snappy) { store.importFile(d, replace: replace) }
        store.say("נטענו \(d.students.count) תלמידים ו-\(d.lessons.count) שיעורים")
        done()
    }
}

struct Welcome: View {
    @EnvironmentObject var store: Store
    let close: () -> Void
    var body: some View {
        ZStack {
            Ink.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    ZStack { Sky(hour: 10); Image(systemName: "calendar.badge.clock").font(.system(size: 74, weight: .semibold)).foregroundStyle(.white) }.frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous)).rise(0)
                    Text("השיעורים שלך, במכשיר שלך").font(.he(28, .black)).multilineTextAlignment(.center).rise(1)
                    Text("הכל נשמר כאן, בלי שרת ובלי חשבון. אם יש לך גיבוי מהאתר, טען אותו עכשיו.").font(.he(17)).foregroundStyle(Ink.mute).multilineTextAlignment(.center).rise(2)
                    ImportButton(done: finish) { HStack(spacing: 8) { Image(systemName: "square.and.arrow.down"); Text("טעינת גיבוי מהאתר") }.font(.he(18, .bold)).frame(maxWidth: .infinity, minHeight: 54).background(Ink.accent, in: RoundedRectangle(cornerRadius: 17, style: .continuous)).foregroundStyle(Ink.onAccent) }.buttonStyle(PressStyle()).rise(3)
                    Big("להתחיל בלי גיבוי", tint: Ink.card2, on: Ink.text, action: finish).rise(4)
                    Text("בשלב הבא האייפון ישאל אם לאשר התראות. בלי אישור לא יגיעו תזכורות.").font(.he(14)).foregroundStyle(Ink.mute).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
        }.foregroundStyle(Ink.text).tint(Ink.accent)
    }
    private func finish() { Task { _ = await Reminders.shared.ask(); await store.settle(); close() } }
}
