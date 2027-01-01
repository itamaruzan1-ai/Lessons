import Foundation
import UserNotifications

/// All reminders are scheduled on the device, so they work with no network and with the app closed.
actor Reminders {
    static let shared = Reminders()
    private let center = UNUserNotificationCenter.current()
    private var turn = 0

    static let moves: [String: Store.Move] = ["start": .started, "ontime": .onTime, "notyet": .notYet, "m90": .extend(90), "m120": .extend(120), "planned": .asPlanned, "end": .ended]

    /// A longer lesson that runs into the next one waits here for a second yes
    static func pending(_ id: String) -> Int? {
        let p = (UserDefaults.standard.string(forKey: "sure") ?? "").split(separator: "|").map(String.init)
        return p.count == 2 && p[0] == id ? Int(p[1]) : nil
    }
    /// He tapped "ממשיכים?" before the ten minutes passed, and wants to see the choices now
    static func goes(_ id: String) -> Bool { UserDefaults.standard.string(forKey: "goOn") == id }
    static func wait(_ id: String, _ n: Int?) { UserDefaults.standard.set(n.map { "\(id)|\($0)" } ?? "", forKey: "sure") }

    static func register() {
        let join = UNNotificationAction(identifier: "join", title: "הצטרף לשיעור", options: [.foreground])
        func act(_ id: String, _ t: String) -> UNNotificationAction { UNNotificationAction(identifier: id, title: t) }
        let done = act("planned", "סיימנו בזמן"), stop = act("end", "סיים עכשיו")
        let msg = UNNotificationAction(identifier: "whatsapp", title: "וואטסאפ לתלמיד", options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: "before", actions: [msg], intentIdentifiers: []),
            UNNotificationCategory(identifier: "beforeZoom", actions: [join, msg], intentIdentifiers: []),
            UNNotificationCategory(identifier: "exam", actions: [UNNotificationAction(identifier: "luck", title: "לאחל בהצלחה 🍀", options: [.foreground])], intentIdentifiers: []),
            UNNotificationCategory(identifier: "start", actions: [act("start", "התחל עכשיו"), act("ontime", "התחלנו בזמן"), act("notyet", "עוד לא")], intentIdentifiers: []),
            UNNotificationCategory(identifier: "go60", actions: [act("m90", "ממשיכים לשעה וחצי"), act("m120", "ממשיכים לשעתיים"), stop, done], intentIdentifiers: []),
            UNNotificationCategory(identifier: "go90", actions: [act("m120", "ממשיכים לשעתיים"), stop, done], intentIdentifiers: []),
            UNNotificationCategory(identifier: "go120", actions: [stop, done], intentIdentifiers: []),
            UNNotificationCategory(identifier: "sure", actions: [act("yes", "להאריך בכל זאת"), act("no", "חזרה")], intentIdentifiers: [])
        ])
    }
    func ask() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    private struct Plan { var id: String, at: Date, title: String, body: String, category = "", lesson = "", quiet = false }

    private func plans(_ doc: Doc, _ now: Date, askEnd: Bool, alone: Bool) -> [Plan] {
        var out: [Plan] = []
        let lessons = doc.lessons.filter { !$0.cx && $0.finish > now.addingTimeInterval(-3600) }
        for l in lessons {
            let s = doc.student(l.sid), name = s?.name ?? "תלמיד"
            if doc.before > 0 {
                out.append(Plan(id: "ls-b-" + l.id, at: l.start.addingTimeInterval(-Double(doc.before) * 60),
                                title: "⏰ \(name) בעוד \(Day.span(doc.before))", body: "\(Day.near(l.date, now: l.start.addingTimeInterval(-Double(doc.before) * 60))) \(l.hours) · \(l.place)",
                                category: !l.link.isEmpty ? "beforeZoom" : "before", lesson: l.id))
            }
            // Half an hour before: only a vibration. When this is also the time of the usual reminder, one is enough.
            if doc.before != 30 && UserDefaults.standard.object(forKey: "halfHour") as? Bool ?? true {
                out.append(Plan(id: "ls-h-" + l.id, at: l.start.addingTimeInterval(-1800), title: "\(name) בעוד חצי שעה", body: "\(l.hours) · \(l.place)",
                                category: !l.link.isEmpty ? "beforeZoom" : "before", lesson: l.id, quiet: true))
            }
            // Without the live activity the question at the beginning comes as a notification
            if !alone && l.ts.isEmpty && l.te.isEmpty && !l.wt {
                out.append(Plan(id: "ls-s-" + l.id, at: l.planStart, title: "התחלתם עם \(name)?", body: "בלי תשובה, השיעור נרשם לפי השעה שנקבעה", category: "start", lesson: l.id))
            }
            // Ten minutes past the time, unless the next one is already in
            let ask = l.finish.addingTimeInterval(600)
            if askEnd && l.te.isEmpty && l.bm.isEmpty && !(l.wt && l.ts.isEmpty) && !lessons.contains(where: { $0.id != l.id && $0.start > l.start && $0.start < ask }) {
                out.append(Plan(id: "ls-a-" + l.id, at: ask, title: "ממשיכים עם \(name)?", body: (l.longer.compactMap { doc.clashText(l, $0) }.first.map { $0 + ". " } ?? "עברו עשר דקות מהזמן המתוכנן. ") + "לחיצה ארוכה לבחירה",
                                category: l.longer.contains(90) ? "go60" : l.longer.contains(120) ? "go90" : "go120", lesson: l.id))
            }
        }
        for e in doc.exams where !e.wished && UserDefaults.standard.object(forKey: "askLuck") as? Bool ?? true {
            guard let s = doc.student(e.sid) else { continue }
            let at = min(Day.date(e.date, "07:30"), e.closes.addingTimeInterval(-2700))
            out.append(Plan(id: "ls-x-" + e.id, at: at, title: "🍀 ל\(s.name) יש היום \(e.title)", body: "לאחל בהצלחה?", category: "exam", lesson: e.id))
        }
        if !doc.morning.isEmpty {
            for (day, a) in Dictionary(grouping: lessons, by: \.date) {
                let list = a.sorted { $0.time < $1.time }
                let at = Day.date(day, doc.morning)
                // As on the site: only if at least five minutes remain
                guard let first = list.first(where: { $0.start.timeIntervalSince(at) >= 300 }) else { continue }
                let names = list.prefix(4).map { "\($0.time) \(doc.student($0.sid)?.name ?? "")" }.joined(separator: " · ")
                out.append(Plan(id: "ls-m-" + day, at: at, title: list.count == 1 ? "☀️ היום יש שיעור אחד" : "☀️ היום יש \(list.count) שיעורים",
                                body: names + (list.count > 4 ? " ועוד \(list.count - 4)" : ""), lesson: first.id))
            }
        }
        // iOS keeps at most 64 waiting notifications for an app
        return Array(out.filter { $0.at > now.addingTimeInterval(2) }.sorted { $0.at < $1.at }.prefix(60))
    }

    private func now(_ id: String, _ title: String, _ body: String, _ category: String, _ lesson: String) async {
        let c = UNMutableNotificationContent()
        c.title = "\u{200F}" + title; c.body = "\u{200F}" + body; c.sound = .default; c.categoryIdentifier = category; c.userInfo = ["lesson": lesson]
        try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }
    /// The lesson ended from the lock screen. A tap opens its summary, and there is not a word about money here.
    func ended(_ l: Lesson, _ doc: Doc) async {
        await now("ls-c-" + l.id, "השיעור עם \(doc.student(l.sid)?.name ?? "תלמיד") הסתיים", "נמשך \(Day.span(l.taught)). לחיצה פותחת את הסיכום", "", l.id)
    }

    /// Asks once more, when the first answer came from a notification
    func sure(_ l: Lesson, _ n: Int, _ doc: Doc) async {
        await now("ls-y-" + l.id, "להאריך בכל זאת?", (doc.clashText(l, n) ?? "") + ". לחיצה ארוכה לתשובה", "sure", l.id)
    }

    /// The link was made on the other device. One tap here opens the meeting.
    func link(_ l: Lesson, _ name: String) async {
        await now("ls-l-" + l.id, "הקישור לשיעור עם \(name) מוכן", "לחיצה מצטרפת לפגישה", "beforeZoom", l.id)
    }

    func update(_ doc: Doc) async {
        turn += 1
        let mine = turn
        let now = Date()
        let alone = await LiveLessons.alone, quiet = await MainActor.run { Companion.on }
        let plan = quiet ? [] : plans(doc, now, askEnd: UserDefaults.standard.object(forKey: "askPaid") as? Bool ?? true, alone: alone)
        let ids = Set(plan.map(\.id))
        let waiting = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("ls-") && !ids.contains($0) }
        guard mine == turn else { return }
        center.removePendingNotificationRequests(withIdentifiers: waiting)
        var settled = [String]()
        for l in doc.lessons {
            if l.cx || !l.te.isEmpty || !l.ex.isEmpty { settled += ["ls-a-" + l.id, "ls-y-" + l.id] }
            if l.cx || !l.ts.isEmpty || l.wt { settled.append("ls-s-" + l.id) }
            if l.cx || !l.bm.isEmpty { settled.append("ls-c-" + l.id) }
            if l.cx || l.link.isEmpty { settled.append("ls-l-" + l.id) }
        }
        for id in doc.del.keys { settled.append("ls-a-" + id) }
        for e in doc.exams where e.wished { settled.append("ls-x-" + e.id) }
        center.removeDeliveredNotifications(withIdentifiers: settled)
        for p in plan {
            guard mine == turn else { return }
            let c = UNMutableNotificationContent()
            c.title = "\u{200F}" + p.title; c.body = "\u{200F}" + p.body; c.sound = p.quiet ? UNNotificationSound(named: UNNotificationSoundName("quiet.wav")) : .default
            c.categoryIdentifier = p.category
            c.userInfo = ["lesson": p.lesson]
            let when = Day.cal.dateComponents([.year, .month, .day, .hour, .minute], from: p.at)
            try? await center.add(UNNotificationRequest(identifier: p.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
