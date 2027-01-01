#if targetEnvironment(macCatalyst)
import SwiftUI

/// Draws the screens to PNG files on the build Mac, with made-up data. Not part of the iPhone app.
struct ShotsView: View {
    var body: some View { Text("shots").task { await Shots.run() } }
}

@MainActor enum Shots {
    static func run() async {
        let out = ProcessInfo.processInfo.environment["LESSONS_SHOTS"] ?? NSTemporaryDirectory()
        let day = Day.today(), now = Day.date(day, "15:12")
        let store = Store.shared
        UserDefaults.standard.set("dark", forKey: "theme"); UserDefaults.standard.set(1.0, forKey: "fs"); UserDefaults.standard.set(true, forKey: "welcomed"); UserDefaults.standard.set("", forKey: "savedMark"); UserDefaults.standard.set("", forKey: "peerMark"); UserDefaults.standard.set(false, forKey: "backupFailed")
        store.demo(sample(day), now: now)
        let phone = CGSize(width: 393, height: 852), pad = CGSize(width: 1194, height: 834)
        for t in Tab.allCases { let ui = UI(); ui.tab = t; await shot("\(out)/phone-\(t.rawValue).png", phone, RootView(ui: ui)) }
        await shot("\(out)/pad-quiet.png", pad, CompanionView().preferredColorScheme(.dark))
        for t in Tab.allCases { let ui = UI(); ui.tab = t; await shot("\(out)/pad-\(t.rawValue).png", pad, RootView(ui: ui)) }
        func sheet(_ n: String, _ s: Sheet, _ h: CGFloat = 1000) async {
            await shot("\(out)/sheet-\(n).png", CGSize(width: 393, height: h), SheetHost(sheet: s).environmentObject(UI()).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")).preferredColorScheme(.dark))
        }
        await sheet("edit", .lesson("a0"), 1100); await sheet("new", .new(day)); await sheet("repeat", .repeatLesson("a0"), 1100); await sheet("first", .lesson("n1")); await sheet("pay", .pay("p0")); await sheet("student", .student("s0"), 1150); await sheet("stats", .stats("s0")); await sheet("settings", .settings); await sheet("newstudent", .newStudent("גיל")); await sheet("settle", .settle("s4")); await sheet("payfix", .payment("q1")); await sheet("paynew", .newPaid); await sheet("wrap", .wrap("a2")); await sheet("part", .lesson("p1"), 1250)
        for p in SettingsView.Page.allCases { await shot("\(out)/set-\(p.icon).png", phone, SettingsView(p).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")).preferredColorScheme(.dark)) }
        await shot("\(out)/month.png", phone, ZStack { Ink.bg; CalendarView(wide: false, full: true).environmentObject({ let u = UI(); u.tab = .cal; return u }()) }.foregroundStyle(Ink.text).environment(\.layoutDirection, .rightToLeft).preferredColorScheme(.dark))
        await shot("\(out)/welcome.png", phone, Welcome {}.environment(\.layoutDirection, .rightToLeft).preferredColorScheme(.dark))
        for (h, n) in [(6.5, "morning"), (12, "day"), (17.5, "evening"), (17.0, "evening2"), (18.25, "evening3"), (19.5, "night2"), (7.9, "morning2"), (22, "night")] { store.demo(sample(day), now: Day.date(day, Day.clock(Int(h * 60)))); let ui = UI(); await shot("\(out)/sky-\(n).png", CGSize(width: 393, height: 520), RootView(ui: ui)) }
        UserDefaults.standard.set("0", forKey: "savedMark"); await shot("\(out)/set-backup-ok.png", phone, SettingsView().environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")).preferredColorScheme(.dark))
        for (j, n) in [(Store.Job.working, "working"), (.done, "done")] { store.demo(j); await shot("\(out)/gear-\(n).png", CGSize(width: 393, height: 200), RootView(ui: UI())) }; store.demo(.idle)
        store.demo(sample(day), now: Day.date(day, "16:23")); await shot("\(out)/ask.png", phone, RootView(ui: UI())); if let i = store.doc.lessons.firstIndex(where: { $0.id == "a0" }) { var d = store.doc; d.lessons[i].ts = "16:05"; store.demo(d, now: Day.date(day, "16:23")); await shot("\(out)/running.png", phone, RootView(ui: UI())); store.demo(d, now: Day.date(day, "17:19")); await shot("\(out)/overtime.png", phone, RootView(ui: UI())) }
        do { var d = sample(day); if let i = d.lessons.firstIndex(where: { $0.id == "a0" }) { d.lessons[i].cx = true }
            store.demo(d, now: Day.date(day, "17:10")); await shot("\(out)/online.png", CGSize(width: 393, height: 560), RootView(ui: UI()))
            if let i = d.lessons.firstIndex(where: { $0.id == "a1" }) { d.lessons[i].ml = "https://meet.google.com/abc-defg-hij" }
            store.demo(d, now: Day.date(day, "17:10")); await shot("\(out)/online-link.png", CGSize(width: 393, height: 560), RootView(ui: UI())); await sheet("online", .lesson("a1"), 1100) }
        for (t, n) in [("14:40", "ring80"), ("15:20", "ring40"), ("15:52", "ring8")] { store.demo(sample(day), now: Day.date(day, t)); await shot("\(out)/\(n).png", CGSize(width: 393, height: 420), RootView(ui: UI())) }
        do {
            UserDefaults.standard.set(Day.add(day, 1), forKey: "flowFrom")
            var d = sample(day); d.students[1].pph = "0500000001"; d.students[1].parent = "אמא"; d.students[0].name = "איתי כהן"; d.students[0].fam = "s1"; d.students[1].fam = "s1"; d.pays = []
            func put(_ id: String, _ sid: String, _ off: Int, _ h: String, _ n: Int, _ m: String, _ f: (inout Lesson) -> Void = { _ in }) { var l = Lesson(id: id, sid: sid, date: Day.add(day, off), time: h, end: Day.clock(Day.minutes(h) + n), mode: m); f(&l); d.lessons.append(l) }
            put("z1", "s1", -45, "17:00", 60, "home") { $0.fm = true }; put("z2", "s1", -16, "18:00", 90, "zoom"); put("z3", "s1", -12, "17:00", 90, "home"); put("z4", "s1", -2, "18:00", 60, "zoom")
            put("z5", "s0", -17, "16:00", 60, "home"); put("z6", "s0", -3, "16:00", 60, "home") { $0.dc = "20"; $0.dr = "הנחת אחים" }
            func face(_ n: String, _ ids: [String]) { let s = store.doc.slip(ids.compactMap { store.doc.lesson($0) }, now: store.now, store.book); try? SlipMaker.image(s)?.pngData()?.write(to: URL(fileURLWithPath: "\(out)/\(n).png")) }
            store.demo(d, now: Day.date(day, "21:00")); face("slip", ["z1", "z2", "z3", "z4"]); face("slip-family", ["z1", "z2", "z3", "z4", "z5", "z6"])
            await sheet("slip", .slip("s1"), 1250); await sheet("discount", .lesson("z6"), 1500); await shot("\(out)/pay-cards.png", phone, RootView(ui: { let u = UI(); u.tab = .pay; return u }()))
            await sheet("kin", .student("s1"), 1250)
            store.sent(store.doc.slip([store.doc.lesson("z2")!], now: store.now, store.book), "s1", .whatsapp, to: "אמא של נועה כהן"); await sheet("bills", .bills("s1"))
            var dear = d.students[1]; dear.ph = "150"
            await shot("\(out)/sheet-rate.png", phone, RateSheet(old: d.students[1], new: dear) { _ in }.preferredColorScheme(.dark))
            d.pays = [Pay(id: "zp", sid: "s1", date: Day.add(day, -1), amount: 200)]; store.demo(d, now: Day.date(day, "21:00")); face("slip-part", ["z1", "z2", "z3", "z4"])
            for i in 0..<14 { put("y\(i)", "s1", -50 - i, "17:00", 60, i % 2 == 0 ? "home" : "zoom") }
            store.demo(d, now: Day.date(day, "21:00"))
            let long = store.doc.slip(store.doc.billable("s1", now: store.now, from: Store.since, store.book), now: store.now, store.book), pages = SlipMaker.pages(long)
            for i in pages.indices { let r = ImageRenderer(content: SlipMaker.sheet(long, pages, i)); r.scale = 2; try? r.uiImage?.pngData()?.write(to: URL(fileURLWithPath: "\(out)/pdf-\(i).png")) }
            if let u = SlipMaker.pdf(long) { try? FileManager.default.copyItem(at: u, to: URL(fileURLWithPath: "\(out)/long.pdf")) }
        }
        UserDefaults.standard.set(day, forKey: "flowFrom"); store.demo(sample(day), now: Day.date(day, "17:40")); await shot("\(out)/pending.png", phone, RootView(ui: UI())); store.demo(sample(day), now: Day.date(day, "17:04")); await shot("\(out)/grace.png", phone, RootView(ui: UI()))
        do { var d = sample(day); if let i = d.lessons.firstIndex(where: { $0.id == "a0" }) { d.lessons[i].ln = ""; d.lessons[i].te = "17:20" }; store.demo(d, now: Day.date(day, "17:22")); await shot("\(out)/after.png", CGSize(width: 393, height: 1250), RootView(ui: UI())) }
        await shot("\(out)/week.png", CGSize(width: 393, height: 900), VStack { WeekCard(open: 0); WeekCard(open: 2, shown: true) }.environmentObject(UI()).padding(16).frame(maxHeight: .infinity, alignment: .top).background(Ink.bg).foregroundStyle(Ink.text).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")))
        do { var d = sample(day); d.exams.append(Exam(id: "x2", sid: "s1", date: day, time: "18:00", subject: "מתמטיקה")); d.exams.append(Exam(id: "x3", sid: "s0", date: Day.add(day, -1), subject: "פיזיקה")); store.demo(d, now: Day.date(day, "14:40")); await shot("\(out)/luck.png", CGSize(width: 393, height: 760), RootView(ui: UI())); await sheet("exam", .exam("s0")); store.say("נמחק", Store.Act(title: "ביטול") {}); await shot("\(out)/undo.png", CGSize(width: 393, height: 500), RootView(ui: UI())) }
        store.demo(Doc(), now: Day.date(day, "12:00")); for t in Tab.allCases { let ui = UI(); ui.tab = t; await shot("\(out)/empty-\(t.rawValue).png", phone, RootView(ui: ui)) }
        store.demo(sample(day), now: now)
        await shot("\(out)/paid.png", phone, Celebration(text: "שולם!", sub: "דניאל · ₪130").environment(\.layoutDirection, .rightToLeft).preferredColorScheme(.dark))
        let t0 = Date()
        let g = Glance(items: [.init(id: "1", name: "דניאל", start: t0.addingTimeInterval(1500), end: t0.addingTimeInterval(5100), zoom: false, color: 0x8E24AA), .init(id: "2", name: "נועה", start: t0.addingTimeInterval(6000), end: t0.addingTimeInterval(9600), zoom: true, color: 0x039BE5)], unpaid: 2)
        func card<B: View>(_ p: LivePhase, _ off: Double, _ zoom: Bool, @ViewBuilder _ b: () -> B) -> some View {
            LiveCard(name: "דניאל", start: t0.addingTimeInterval(off), end: t0.addingTimeInterval(off + 3600), zoom: zoom, phase: p, next: p == .running ? "מאיה ב־18:30" : nil, close: true, buttons: b)
                .frame(width: 361).clipShape(RoundedRectangle(cornerRadius: 24))
        }
        let faces = VStack(spacing: 16) {
            card(.soon, 1500, false) { EmptyView() }; card(.ask, -5, false) { He("התחל עכשיו · עוד לא · התחיל בזמן") }
            card(.running, -1300, true) { He("סיים שיעור") }; card(.grace, -3700, false) { He("סיים עכשיו · ממשיכים?") }; card(.overtime, -4200, true) { He("לשעה וחצי · לשעתיים · סיימנו בזמן") }
            HStack { ForEach([25.0, 27, 58], id: \.self) { LiveStopwatch(start: t0.addingTimeInterval(-1300), end: t0.addingTimeInterval(2300), phase: .running, size: $0, time: false) } }.padding(8).background(.black, in: Capsule())
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(rgb: 0x3A4A66)).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")).preferredColorScheme(.dark)
        func at(_ h: String) -> Date { Day.date(Day.today(), h) }
        func item(_ n: String, _ a: String, _ b: String, _ zoom: Bool) -> Glance.Item { .init(id: n, name: n, start: at(a), end: at(b), zoom: zoom, color: zoom ? 0x039BE5 : 0x8E24AA) }
        let w = Glance(items: [item("דניאל", "15:00", "16:00", false), item("יובל", "17:30", "18:30", true), item("מאיה", "18:45", "19:45", false), item("איתי", "20:00", "21:00", true)], unpaid: 2)
        func next(_ h: String, _ wide: Bool) -> some View {
            NextFace(g: w, now: at(h), wide: wide).padding(16).frame(width: wide ? 338 : 158, height: 158).environment(\.colorScheme, .dark).background(WidgetSky(now: at(h), wide: wide, clear: Moment(w, at(h)).isClear(at(h), wide))).clipShape(RoundedRectangle(cornerRadius: 24))
        }
        func plain<V: View>(_ v: V, _ h: CGFloat = 158) -> some View { v.padding(16).frame(width: 338, height: h).environment(\.colorScheme, .dark).background(WidgetNight()).clipShape(RoundedRectangle(cornerRadius: 24)) }
        let one = VStack(spacing: 14) { HStack(spacing: 14) { next("17:05", false); next("14:00", false) }; next("16:45", true); next("17:22", true); next("18:00", true); next("06:00", true) }
        let three = VStack(spacing: 14) { HStack(spacing: 14) { next("21:03", false); next("21:30", false) }; next("21:03", true); next("21:30", true); HStack(spacing: 14) { next("18:10", false); next("06:00", false) } }
        let two = VStack(spacing: 14) {
            plain(WeekFace(g: .sampleWeek, now: t0)); plain(DayFace(g: w, now: at("17:05"), big: false)); plain(DayFace(g: w, now: at("17:05"), big: true), 354)
        }
        await shot("\(out)/widgets-next.png", CGSize(width: 393, height: 900), one.environment(\.layoutDirection, .rightToLeft))
        await shot("\(out)/widgets-states.png", CGSize(width: 393, height: 760), three.environment(\.layoutDirection, .rightToLeft))
        await shot("\(out)/widgets-day.png", CGSize(width: 393, height: 900), two.environment(\.layoutDirection, .rightToLeft))
        await shot("\(out)/widgets.png", CGSize(width: phone.width, height: phone.height + 180), faces)
        UserDefaults.standard.set("light", forKey: "theme")
        for t in [Tab.home, .cal] { let ui = UI(); ui.tab = t; await shot("\(out)/light-\(t.rawValue).png", phone, RootView(ui: ui)) }
        UserDefaults.standard.set("dark", forKey: "theme")
        await shot("\(out)/home-long.png", CGSize(width: 393, height: 1250), RootView(ui: UI()))
        try? "done".write(toFile: "\(out)/done.txt", atomically: true, encoding: .utf8)
        exit(0)
    }

    private static func shot<V: View>(_ path: String, _ size: CGSize, _ v: V) async {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let host = UIHostingController(rootView: v.environmentObject(Store.shared).environmentObject(PeerSync.shared))
        let w = UIWindow(windowScene: scene)
        w.frame = CGRect(origin: .zero, size: size); w.rootViewController = host
        w.overrideUserInterfaceStyle = path.contains("light-") ? .light : .dark
        w.isHidden = false; host.view.frame = w.bounds; w.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: 900_000_000)
        let png = UIGraphicsImageRenderer(size: size).pngData { _ in host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true) }
        try? png.write(to: URL(fileURLWithPath: path))
        w.isHidden = true
    }

    private static func sample(_ day: String) -> Doc {
        var d = Doc()
        for (i, n) in ["דניאל לוי", "נועה כהן", "יובל מזרחי", "תמר ביטון", "אורי פרץ"].enumerated() {
            var s = Student(id: "s\(i)", name: n); s.grade = ["י״א, 5 יח״ל", "ט׳", "י״ב, 4 יח״ל", "", "י׳"][i]; s.ph = "130"; s.pz = "110"; s.phone = "0500000000"; s.dm = i % 2 == 0 ? "home" : "zoom"
            if i == 0 { s.parent = "אמא"; s.pph = "0500000001"; s.notes = "מתכונת בעוד חודש. לחזור על גדילה ודעיכה." }
            d.students.append(s)
        }
        func add(_ id: String, _ s: Int, _ off: Int, _ t: String, _ len: Int, paid: Bool = false) {
            var l = Lesson(id: id, sid: "s\(s)", date: Day.add(day, off), time: t, end: Day.clock(Day.minutes(t) + len), mode: s % 2 == 0 ? "home" : "zoom")
            if paid { l.paid = true; l.method = payMethods[abs(off) % 3]; l.amount = Money.plain(Double(len) / 60 * (s % 2 == 0 ? 130 : 110)) }
            d.lessons.append(l)
        }
        add("a0", 0, 0, "16:00", 60); add("a1", 1, 0, "17:30", 90); add("a2", 2, 0, "13:00", 60)
        add("b0", 3, 1, "16:00", 60); add("b1", 4, 3, "18:00", 120); add("b2", 0, 7, "16:00", 60); add("b3", 1, 9, "17:00", 60)
        add("p0", 3, -2, "16:00", 60); add("p1", 4, -4, "18:00", 120); add("p2", 4, -11, "18:00", 60)
        for i in 0..<34 { add("h\(i)", i % 5, -5 - i * 4, "\(15 + i % 4):00", i % 3 == 0 ? 120 : 60, paid: true) }
        d.pays = [Pay(id: "q1", sid: "s4", date: Day.add(day, -3), amount: 100, method: "ביט", ls: ["p1"]), Pay(id: "q2", sid: "s1", date: Day.add(day, -1), amount: 150, method: "מזומן")]
        if let i = d.lessons.firstIndex(where: { $0.id == "h0" }) { d.lessons[i].ln = "נגזרת של פונקציה מורכבת, שאלות 4 עד 9" }
        d.exams = [Exam(id: "x1", sid: "s0", date: Day.add(day, 5), time: "09:00", subject: "מתמטיקה")]
        do { var s = Student(id: "s8", name: "רון שסיים"); s.ar = true; d.students.append(s) }
        d.students.append(Student(id: "s9", name: "גיל חדש")); do { var l = Lesson(id: "n1", sid: "s9", date: Day.add(day, 1), time: "10:00", end: "11:00"); l.fm = true; d.lessons.append(l) }
        return d
    }
}
#endif
