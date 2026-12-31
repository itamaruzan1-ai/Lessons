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
    @AppStorage("halfHour") private var halfHour = true
    @AppStorage("askLuck") private var askLuck = true
    @AppStorage("liveOn") private var liveOn = true
    @AppStorage("liveSky") private var liveSky = "time"
    @AppStorage("walletOff") private var walletOff = false
    @AppStorage("liveLead") private var liveLead = 120
    @AppStorage("backupName") private var backupName = ""
    @AppStorage("backupFailed") private var backupFailed = false
    @State private var allowed = true
    @State private var typed = ""
    @State private var shareFile: URL?
    @AppStorage("buzz") private var buzzOn = true
    @AppStorage("buzz.strength") private var buzzStrength = 1.0
    @AppStorage("backupLive") private var backupLive = true
    @State private var copies = [Backup.Copy]()
    @State private var past: Doc?
    @State private var more = false

    private let before = [(0, "ללא"), (5, "5 דק׳"), (10, "10 דק׳"), (15, "רבע שעה"), (30, "חצי שעה"), (60, "שעה"), (120, "שעתיים"), (1440, "יום")]

    enum Page: String, CaseIterable, Hashable {
        case bell = "תזכורות", hours = "שעות הוראה", intro = "מחיר מפגש ראשון", live = "ספירה לאחור חיה", meet = "Google Meet", link = "חיבור אייפון ואייפד", backup = "גיבוי", looks = "מראה", colors = "צבעים", buzz = "רטט"
        var icon: String { switch self { case .bell: "bell.badge.fill"; case .hours: "clock.fill"; case .intro: "gift.fill"; case .live: "timer"; case .meet: "video.fill"; case .link: "link"; case .backup: "externaldrive.fill"; case .looks: "paintbrush.fill"; case .colors: "paintpalette.fill"; case .buzz: "iphone.radiowaves.left.and.right" } }
        var tone: UInt32 { switch self { case .bell: 0xDE4F26; case .hours: 0x7A4BD8; case .intro: 0x0F9F8E; case .live: 0xB87800; case .meet: 0x1E8E3E; case .link: 0x2F74E8; case .backup: 0x1389B3; case .looks: 0x6242E0; case .colors: 0xCC3D7A; case .buzz: 0x3D5AFE } }
    }
    @State private var path: [Page]
    init(_ p: Page? = nil) { _path = State(initialValue: p.map { [$0] } ?? []) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 10) {
                    BackupCard().padding(.bottom, 4)
                    ForEach(Page.allCases.filter { $0 != .backup && ($0 != .buzz || Buzz.possible) }, id: \.self) { p in
                        NavigationLink(value: p) {
                            HStack(spacing: 13) {
                                Image(systemName: p.icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 40, height: 40).background(Color(rgb: p.tone).gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 0) { He(p.rawValue).font(.he(18, .bold)).foregroundStyle(Ink.text); He(state(p).0).font(.he(14)).foregroundStyle(state(p).1 ? Ink.orange : Ink.mute).lineLimit(1) }
                                Spacer(); Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute)
                            }.padding(13).panel(radius: 18).contentShape(Rectangle())
                        }.buttonStyle(PressStyle())
                    }
                    He("גרסה \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · הכל נשמר במכשיר").font(.he(13)).foregroundStyle(Ink.mute).padding(.top, 10)
                }.padding(20)
            }
            .background(Ink.bg).navigationTitle("הגדרות").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("סיום") { dismiss() } } }
            .navigationDestination(for: Page.self) { p in
                ScrollView { Card { VStack(alignment: .leading, spacing: 14) { page(p) } }.padding(20) }
                    .scrollDismissesKeyboard(.interactively).background(Ink.bg).navigationTitle(p.rawValue).navigationBarTitleDisplayMode(.inline)
            }
        }
        .task { shareFile = Backup.export(store.doc); allowed = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus != .denied }
    }

    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p { case .bell: reminders; case .hours: hours; case .intro: intro; case .live: live; case .meet: MeetPage(); case .link: link; case .backup: backup; case .looks: looks; case .colors: colors; case .buzz: BuzzPage() }
    }
    /// What is set now, and whether it needs attention
    private func state(_ p: Page) -> (String, Bool) {
        switch p {
        case .bell: return !allowed ? ("ההתראות כבויות באייפון", true) : (store.doc.before == 0 ? "בלי תזכורת לפני שיעור" : "\(Day.span(store.doc.before)) לפני כל שיעור", false)
        case .hours:
            let own = (0..<7).filter { !store.doc.setting("w\($0)").isEmpty }.count
            return (own == 0 ? "נלמדות מהשיעורים שלך" : own == 1 ? "יום אחד נקבע ביד, השאר נלמדים" : "\(own) ימים נקבעו ביד", false)
        case .intro:
            let h = store.doc.firstPrice("home"), z = store.doc.firstPrice("zoom")
            return (h == 0 && z == 0 ? "כבוי" : [h > 0 ? "\(Money.shekel(h)) בבית" : nil, z > 0 ? "\(Money.shekel(z)) אונליין" : nil].compactMap { $0 }.joined(separator: " · "), false)
        case .live: return (liveOn ? "\(Day.span(liveLead)) לפני השיעור" : "כבויה", false)
        case .meet: return (Meet.shared.linked ? "מחובר, לשימוש כשתבחר" : "לא חובה, רק אם תצטרך", false)
        case .link: switch peer.state { case .off: return ("לא מחובר", false); case .searching: return ("מחפש את המכשיר השני", false); case .connected(let n): return ("מחובר ל\(n)", false) }
        case .backup: return backupFailed ? ("בחר תיקייה מחדש", true) : backupName.isEmpty ? ("עוד לא נבחרה תיקייה", true) : ("אחרי כל שינוי, אל \(backupName)", false)
        case .looks: return (theme == "light" ? "בהיר" : theme == "auto" ? "אוטומטי" : "כהה", false)
        case .buzz: return (buzzOn ? Buzz.strengths.first { $0.0 == buzzStrength }?.1 ?? "רגיל" : "כבוי", false)
        case .colors: return ("בלוח ובווידג׳טים", false)
        }
    }

    private func note(_ t: String) -> some View { He(t).font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true) }

    @ViewBuilder private var looks: some View {
            if UIDevice.current.userInterfaceIdiom == .pad { Button { UserDefaults.standard.set(true, forKey: Companion.key); dismiss(); Task { await store.settle() } } label: { He("חזרה למסך השקט, בלי שעונים").font(.he(17, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44) }.buttonStyle(PressStyle()) }
            Choice(value: $theme, options: [("dark", "כהה"), ("light", "בהיר"), ("auto", "אוטומטי")])
            VStack(spacing: 6) { Label2("גודל טקסט"); Choice(value: $fs, options: [(0.9, "קטן"), (1.0, "רגיל"), (1.15, "גדול"), (1.3, "ענק")]) }
            Field(title: "השם בברכה", text: $owner)
    }

    @ViewBuilder private var reminders: some View {
            if !allowed {
                Button { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } label: { Label("ההתראות כבויות. לחץ כדי להפעיל בהגדרות האייפון", systemImage: "bell.slash.fill").font(.he(15, .bold)).foregroundStyle(Ink.red).multilineTextAlignment(.leading) }.buttonStyle(PressStyle())
            }
            row("לפני השיעור") {
                Picker("לפני השיעור", selection: Binding(get: { store.doc.before }, set: { store.set("rb", "\($0)") }).ticking()) {
                    ForEach(before, id: \.0) { He($0.1).tag($0.0) }
                    if !before.contains(where: { $0.0 == store.doc.before }) { He("\(store.doc.before) דק׳").tag(store.doc.before) }
                }
            }
            Toggle(isOn: Binding(get: { !store.doc.morning.isEmpty }, set: { store.set("rm", $0 ? "08:00" : "") })) { He("סיכום בבוקר יום שיש בו שיעורים").font(.he(17)) }.tint(Ink.green)
            if !store.doc.morning.isEmpty {
                row("שעת הסיכום") { DatePicker("שעת הסיכום", selection: Binding(get: { Day.date(store.today, store.doc.morning) }, set: { store.set("rm", Day.time($0)) }).ticking(), displayedComponents: .hourAndMinute).labelsHidden() }
            }
            Toggle(isOn: $askPaid) { He("עשר דקות אחרי הסוף לשאול אם ממשיכים").font(.he(17)) }.tint(Ink.green).onChange(of: askPaid) { Task { await store.settle() } }
            if store.doc.before != 30 { Toggle(isOn: $halfHour) { He("רטט חצי שעה לפני שיעור, בלי צליל").font(.he(17)) }.tint(Ink.green).onChange(of: halfHour) { Task { await store.settle() } } }
            Toggle(isOn: $askLuck) { He("בבוקר של מבחן להזכיר לאחל בהצלחה").font(.he(17)) }.tint(Ink.green).onChange(of: askLuck) { Task { await store.settle() } }
            note("בלחיצה ארוכה על ההתראה אפשר לענות בלי לפתוח את האפליקציה. סכומים ותשלומים לא מופיעים במסך הנעילה.")
    }

    @ViewBuilder private var hours: some View {
        note("לפי השעות האלה האפליקציה מציעה שעה לשיעור חדש. היא לומדת אותן מהשיעורים שלך בארבעת החודשים האחרונים, ומה שתקבע כאן ביד תמיד קודם. אפשר לקבוע שיעור בכל שעה בכל מקרה.")
        ForEach(0..<7, id: \.self) { i in hourRow(i) }
    }
    private func hourRow(_ i: Int) -> some View {
        let k = "w\(i)", v = store.doc.setting(k), own = Doc.span(v), known = store.doc.learned(i, today: store.today)
        let kind = v == "off" ? 1 : own != nil ? 2 : 0
        return VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Ink.line).frame(height: 1)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    He("יום \(Day.names[i])").font(.he(17, .bold))
                    if kind == 0 { He(known.map { "בדרך כלל \(Day.range(Day.clock($0.0), Day.clock($0.1)))" } ?? "עוד אין מספיק שיעורים ללמוד מהם").font(.he(14)).foregroundStyle(Ink.mute) }
                }
                Spacer(minLength: 4)
                Picker("יום \(Day.names[i])", selection: Binding(get: { kind }, set: { n in
                    let s = known ?? (16 * 60, 20 * 60)
                    store.set(k, n == 1 ? "off" : n == 2 ? "\(Day.clock(s.0))-\(Day.clock(s.1))" : "")
                }).ticking()) { He("לומדת לבד").tag(0); He("לא מלמד").tag(1); He("שעות קבועות").tag(2) }
            }
            if let own {
                HStack(spacing: 10) {
                    He("מ").foregroundStyle(Ink.mute); hour(own.0) { t in if t < own.1 { store.set(k, "\(Day.clock(t))-\(Day.clock(own.1))") } }
                    He("עד").foregroundStyle(Ink.mute); hour(own.1) { t in if t > own.0 { store.set(k, "\(Day.clock(own.0))-\(Day.clock(t))") } }
                    Spacer(minLength: 0)
                }.font(.he(15))
            }
        }
    }
    private func hour(_ m: Int, _ set: @escaping (Int) -> Void) -> some View {
        DatePicker("שעה", selection: Binding(get: { Day.date(store.today, Day.clock(m)) }, set: { set(Day.minutes(Day.time($0))) }).ticking(), displayedComponents: .hourAndMinute).labelsHidden()
    }

    @ViewBuilder private var intro: some View {
        HStack(spacing: 10) {
            Field(title: "בבית", text: Binding(get: { store.doc.setting("fh") }, set: { store.set("fh", $0) }), keys: .decimalPad)
            Field(title: "אונליין", text: Binding(get: { store.doc.setting("fz") }, set: { store.set("fz", $0) }), keys: .decimalPad)
        }
        note("בשיעור הראשון של תלמיד חדש יופיע מתג להפעלת המחיר הזה. הוא כבוי עד שתדליק אותו. בשיעור ארוך יותר הוא חל רק על השעה הראשונה. שדה ריק מבטל.")
    }

    private let leads = [(15, "15 דק׳ לפני"), (30, "30 דק׳ לפני"), (60, "שעה לפני"), (120, "שעתיים לפני"), (0, "כבוי")]
    @ViewBuilder private var live: some View {
            row("מתי תופיע") {
                Picker("מתי תופיע", selection: Binding(get: { liveOn ? liveLead : 0 }, set: { liveOn = $0 > 0; if $0 > 0 { liveLead = $0 } }).ticking()) {
                    ForEach(leads, id: \.0) { He($0.1).tag($0.0) }
                    if liveOn && !leads.contains(where: { $0.0 == liveLead }) { He("\(liveLead) דק׳ לפני").tag(liveLead) }
                }.onChange(of: liveLead) { Task { await LiveLessons.restart(store.doc) } }.onChange(of: liveOn) { Task { await LiveLessons.update(store.doc); await store.settle() } }
            }
            note("עד אז מסך הנעילה נשאר נקי. היא נעלמת כשהשיעור מסתיים.")
            if liveOn {
                row("רקע") { Picker("רקע", selection: $liveSky.ticking()) { ForEach([("time", "לפי שעת השיעור"), ("dark", "כהה קבוע"), ("kind", "לפי סוג השיעור")], id: \.0) { He($0.1).tag($0.0) } }.onChange(of: liveSky) { Task { await LiveLessons.update(store.doc) } } }
                if !LiveLessons.allowed { note("הפעילויות החיות כבויות לאפליקציה הזו בהגדרות האייפון.") }
                if #available(iOS 26.0, *) { note("מתוזמנת מראש לשיעורים הקרובים. פתח את האפליקציה פעם בכמה ימים כדי שגם הבאים יתוזמנו.") }
                else { note("בגרסת iOS הזו היא מתחילה רק כשפותחים את האפליקציה סמוך לשיעור. מ-iOS 26 היא עולה לבד. ההתראות הרגילות עובדות בכל מקרה.") }
            }
    }

    @ViewBuilder private var colors: some View {
            Toggle(isOn: Binding(get: { !walletOff }, set: { walletOff = !$0; Task { await store.settle() } })) { He("להציג בווידג׳טים כמה שיעורים ממתינים לתשלום").font(.he(17)) }.tint(Ink.green)
            swatches("ch", "שיעור בבית"); swatches("cz", "שיעור אונליין"); swatches("cc", "שיעור שבוטל")
    }
    private func swatches(_ k: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            He(t).font(.he(15)).foregroundStyle(Ink.mute)
            Flow(spacing: 4) { ForEach(Ink.palette, id: \.id) { c in
                let on = store.doc.setting(k) == c.id
                Button { withAnimation(.snappy) { store.set(k, c.id) } } label: {
                    Circle().fill(Color(rgb: c.rgb).gradient).frame(width: 32, height: 32).overlay { if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .black)).foregroundStyle(.white) } }
                        .padding(3).overlay(Circle().strokeBorder(on ? Ink.text : .clear, lineWidth: 2)).frame(width: 44, height: 44)
                }.buttonStyle(PressStyle()).accessibilityLabel(c.name).accessibilityAddTraits(on ? .isSelected : [])
            } }
        }
    }

    @ViewBuilder private var link: some View {
            if peer.code.isEmpty {
                note("החיבור ישיר בין המכשירים, מוצפן ובלי שרת. צור קוד במכשיר אחד והקלד אותו בשני.")
                Big("יצירת קוד", icon: "key.fill") { peer.pair(PeerSync.make()) }
                HStack(alignment: .bottom, spacing: 8) {
                    Field(title: "או קוד מהמכשיר השני", text: $typed, ltr: true)
                    Button { let c = PeerSync.clean(typed); if c.count == 8 { peer.pair(c); typed = "" } else { store.fail("בקוד יש 8 אותיות וספרות") } } label: { He("חבר").font(.he(17, .bold)).padding(.horizontal, 18).frame(height: 48).background(Ink.accent, in: RoundedRectangle(cornerRadius: 13)).foregroundStyle(Ink.onAccent) }.buttonStyle(PressStyle())
                }
            } else {
                HStack { PeerLine(); Spacer(); Text(verbatim: "\(peer.code.prefix(4))-\(peer.code.suffix(4))").font(.system(size: 21, weight: .bold, design: .monospaced)).environment(\.layoutDirection, .leftToRight).textSelection(.enabled) }
                note(peer.last.map { "סונכרן לאחרונה: \(Day.near(Day.key($0))) \(Day.time($0))" } ?? "הקלד את הקוד הזה במכשיר השני, בהגדרות.")
                note("הדרך המהירה: כששני המכשירים קרובים והאפליקציה פתוחה בשניהם.")
                Button("ניתוק") { peer.unpair() }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44).buttonStyle(PressStyle())
            }
            Rectangle().fill(Ink.line).frame(height: 1)
            He("גם דרך iCloud").font(.he(17, .bold))
            note(CloudSync.on ? "פעיל, דרך התיקייה \(UserDefaults.standard.string(forKey: "backupName") ?? ""). בחר את אותה תיקייה גם במכשיר השני." : "כדי שהשינויים יעברו גם כשהאפליקציה סגורה במכשיר השני: בחר בשני המכשירים את אותה תיקייה ב־iCloud Drive. שם יישמרו גם הגיבויים.")
            Button { FilePicker.folder { u in
                guard Backup.choose(u) else { store.fail("אי אפשר להשתמש בתיקייה הזו"); return }
                store.backupNow(); CloudSync.start()
            } } label: { HStack(spacing: 8) { Image(systemName: "icloud"); He(CloudSync.on ? "החלפת תיקייה" : "בחירת תיקייה") }.font(.he(16, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle())
    }

    @ViewBuilder private var backup: some View {
        He("מתי לגבות").font(.he(17, .bold))
        Choice(value: $backupLive, options: [(true, "אחרי כל שינוי"), (false, "ביציאה מהאפליקציה")])
        Rectangle().fill(Ink.line).frame(height: 1)
        He("לאן לגבות").font(.he(17, .bold))
        Button {
            FilePicker.folder { u in
                guard Backup.choose(u) else { store.fail("אי אפשר להשתמש בתיקייה הזו"); return }
                store.backupNow()
            }
        } label: {
            HStack { Image(systemName: "folder.fill").foregroundStyle(Ink.accent); He(backupName.isEmpty ? "בחירת תיקייה" : backupName).font(.he(17, .medium)).foregroundStyle(Ink.text); Spacer(); He(backupName.isEmpty ? "בחירה" : "החלפה").font(.he(16, .bold)) }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
        note("בלי תיקייה, העותק נשמר רק בתוך האפליקציה ויימחק איתה. בחר ״ב-iPhone שלי״ כדי שיישאר במכשיר. שם נשמר קובץ לכל יום, ל-60 הימים האחרונים. גם אייפד מחובר נחשב גיבוי.")
        Rectangle().fill(Ink.line).frame(height: 1)
        if let u = shareFile { ShareLink(item: u) { Label("שליחת הגיבוי", systemImage: "square.and.arrow.up").font(.he(17, .medium)).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) } }
        Rectangle().fill(Ink.line).frame(height: 1)
        HStack { He("היסטוריית גיבויים").font(.he(17, .bold)); Spacer(); if !copies.isEmpty { He(copies.count == 1 ? "עותק אחד" : "\(copies.count) עותקים").font(.he(14)).foregroundStyle(Ink.mute) } }
            .onAppear { copies = Backup.copies() }.onChange(of: store.backup) { copies = Backup.copies() }
        if copies.isEmpty { note("העותק הראשון יופיע כאן אחרי השינוי הבא.") }
        ForEach(copies.prefix(more ? 60 : 7)) { c in
            Button { if let d = Backup.load(c) { past = d } else { store.fail("הקובץ הזה לא נקרא") } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 0) { He("\(Day.near(c.day, now: store.now)), \(Day.short(c.day))").font(.he(16, .medium)).foregroundStyle(Ink.text); He("\(Backup.size(c.bytes)) · \(c.outside ? "בתיקייה" : "בתוך האפליקציה")").font(.he(14)).foregroundStyle(Ink.mute) }
                    Spacer(); He("שחזור").font(.he(15, .bold)).foregroundStyle(Ink.accent)
                }.frame(minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(PressStyle())
        }
        if copies.count > 7 && !more { Button("הצג הכל") { withAnimation(.snappy) { more = true } }.font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).buttonStyle(PressStyle()) }
        Color.clear.frame(height: 0).restoreDialog($past) { d, replace in store.restore(d, replace) }
        note("אם האייפון לא נותן לבחור תיקייה, ״גיבוי עכשיו״ במסך ההגדרות עובד תמיד.")
    }

    private func row<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View { HStack { He(t).font(.he(17)); Spacer(); c() }.frame(minHeight: 40) }
}

/// Picks a backup file, shows what is in it, and asks before replacing anything
struct ImportButton<L: View>: View {
    @EnvironmentObject var store: Store
    var done: () -> Void = {}
    @ViewBuilder var label: L
    @State private var found: Doc?
    @State private var problem: String?
    @State private var inFolder: URL?

    var body: some View {
        VStack(spacing: 10) {
            Button { FilePicker.open(take) } label: { label }
            if let u = inFolder {
                Button { take(u) } label: {
                    HStack(spacing: 10) { Image(systemName: "doc.badge.arrow.up.fill"); VStack(alignment: .leading, spacing: 0) { He("נמצא קובץ בתיקיית האפליקציה").font(.he(16, .bold)); He(u.lastPathComponent).font(.he(13)).foregroundStyle(Ink.mute).lineLimit(1) }; Spacer(); He("טען").font(.he(16, .bold)) }
                        .padding(13).frame(maxWidth: .infinity).background(Ink.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 15, style: .continuous)).foregroundStyle(Ink.green)
                }.buttonStyle(PressStyle())
            }
        }
        .task { while !Task.isCancelled { inFolder = Backup.dropped(); try? await Task.sleep(nanoseconds: 2_000_000_000) } }
        .restoreDialog($found) { d, replace in finish(d, replace) }
        .alert("הקובץ לא נטען", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("הבנתי") {} } message: { He(problem ?? "") }
    }
    private func take(_ u: URL) {
        do {
            let d = try Backup.read(u)
            if store.doc.students.isEmpty && store.doc.lessons.isEmpty { finish(d, false) } else { found = d }
        } catch { problem = (error as? BadFile)?.why ?? "לא הצלחתי לקרוא את הקובץ"; Buzz.shared.play(.error) }
    }
    private func finish(_ d: Doc, _ replace: Bool) { store.restore(d, replace); done() }
}

extension View {
    func restoreDialog(_ found: Binding<Doc?>, _ go: @escaping (Doc, Bool) -> Void) -> some View {
        confirmationDialog(found.wrappedValue.map { "בקובץ: \($0.students.count) תלמידים, \($0.lessons.count) שיעורים" } ?? "", isPresented: Binding(get: { found.wrappedValue != nil }, set: { if !$0 { found.wrappedValue = nil } }), titleVisibility: .visible, presenting: found.wrappedValue) { d in
            Button("מיזוג עם מה שיש כאן") { go(d, false) }
            Button("החלפת הכל בקובץ", role: .destructive) { go(d, true) }
        } message: { _ in He("במיזוג העדכון החדש יותר נשמר. החלפה מוחקת מה שלא בקובץ, גם במכשיר המחובר.") }
    }
}

extension Store {
    func restore(_ d: Doc, _ replace: Bool) {
        withAnimation(.snappy) { importFile(d, replace: replace) }
        say("נטענו \(d.students.count) תלמידים ו-\(d.lessons.count) שיעורים")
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
                    ZStack { Sky(hour: 10); Image("welcome").resizable().scaledToFit().frame(height: 176).shadow(color: .black.opacity(0.35), radius: 14, y: 10).offset(x: 34, y: 8) }.frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous)).rise(0)
                    He("השיעורים שלך, במכשיר שלך").font(.he(28, .black)).multilineTextAlignment(.center).rise(1)
                    He("הכל נשמר כאן, בלי שרת ובלי חשבון. אם יש לך גיבוי מהאתר, טען אותו עכשיו.").font(.he(17)).foregroundStyle(Ink.mute).multilineTextAlignment(.center).rise(2)
                    ImportButton(done: finish) { HStack(spacing: 8) { Image(systemName: "square.and.arrow.down"); He("טעינת גיבוי מהאתר") }.font(.he(18, .bold)).frame(maxWidth: .infinity, minHeight: 54).background(Ink.accent, in: RoundedRectangle(cornerRadius: 17, style: .continuous)).foregroundStyle(Ink.onAccent) }.buttonStyle(PressStyle()).rise(3)
                    Big("להתחיל בלי גיבוי", tint: Ink.card2, on: Ink.text, action: finish).rise(4)
                    He("בשלב הבא האייפון ישאל אם לאשר התראות. בלי אישור לא יגיעו תזכורות.").font(.he(14)).foregroundStyle(Ink.mute).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
        }.foregroundStyle(Ink.text).tint(Ink.accent)
    }
    private func finish() { Task { _ = await Reminders.shared.ask(); await store.settle(); close() } }
}
