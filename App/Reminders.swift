import Foundation
import UserNotifications

/// All reminders are scheduled on the device, so they work with no network and with the app closed.
actor Reminders {
    static let shared = Reminders()
    private let center = UNUserNotificationCenter.current()
    private var turn = 0

    static let methods = ["pay.bit": "ביט", "pay.cash": "מזומן", "pay.box": "פייבוקס"]

    static func register() {
        func pay(_ id: String) -> UNNotificationAction { UNNotificationAction(identifier: id, title: "שולם ב" + methods[id]!) }
        let open = UNNotificationAction(identifier: "zoom", title: "פתח זום", options: [.foreground])
        let more = UNNotificationAction(identifier: "more", title: "ממשיך עוד 15 דק׳")
        let msg = UNNotificationAction(identifier: "whatsapp", title: "וואטסאפ לתלמיד", options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: "before", actions: [msg], intentIdentifiers: []),
            UNNotificationCategory(identifier: "beforeZoom", actions: [open, msg], intentIdentifiers: []),
            UNNotificationCategory(identifier: "exam", actions: [UNNotificationAction(identifier: "luck", title: "לאחל בהצלחה 🍀", options: [.foreground])], intentIdentifiers: []),
            UNNotificationCategory(identifier: "after", actions: [pay("pay.bit"), pay("pay.cash"), pay("pay.box"), more], intentIdentifiers: [])
        ])
    }
    func ask() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    private struct Plan { var id: String, at: Date, title: String, body: String, category = "", lesson = "", quiet = false }

    private func plans(_ doc: Doc, _ now: Date, askPaid: Bool) -> [Plan] {
        var out: [Plan] = []
        let book = doc.book(now)
        /// Money left over from before pays for the lesson by itself when it ends
        func missing(_ l: Lesson) -> Bool {
            if doc.covered(l, book) { return false }
            guard book.credit[l.sid] != nil else { return true }
            return !doc.covered(l, doc.book(l.finish))
        }
        let lessons = doc.lessons.filter { !$0.cx && $0.finish > now.addingTimeInterval(-3600) }
        for l in lessons {
            let s = doc.student(l.sid), name = s?.name ?? "תלמיד"
            if doc.before > 0 {
                out.append(Plan(id: "ls-b-" + l.id, at: l.start.addingTimeInterval(-Double(doc.before) * 60),
                                title: "⏰ \(name) בעוד \(Day.span(doc.before))", body: "\(Day.near(l.date, now: l.start.addingTimeInterval(-Double(doc.before) * 60))) \(l.hours) · \(l.place)",
                                category: l.isZoom && !(s?.zl ?? "").isEmpty ? "beforeZoom" : "before", lesson: l.id))
            }
            // Half an hour before: only a vibration. When this is also the time of the usual reminder, one is enough.
            if doc.before != 30 && UserDefaults.standard.object(forKey: "halfHour") as? Bool ?? true {
                out.append(Plan(id: "ls-h-" + l.id, at: l.start.addingTimeInterval(-1800), title: "\(name) בעוד חצי שעה", body: "\(l.hours) · \(l.place)",
                                category: l.isZoom && !(s?.zl ?? "").isEmpty ? "beforeZoom" : "before", lesson: l.id, quiet: true))
            }
            if askPaid && missing(l) {
                let c = doc.due(l, book), extra = l.taught - l.length
                out.append(Plan(id: "ls-a-" + l.id, at: l.finish, title: "השיעור עם \(name) הסתיים",
                                body: c > 0 ? "שולם? \(Money.shekel(c))\(l.ba && extra > 0 ? " כולל \(extra) דק׳ נוספות" : ""). לחיצה ארוכה לסימון מהיר" : "שולם? לחיצה ארוכה לסימון מהיר", category: "after", lesson: l.id))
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

    func update(_ doc: Doc) async {
        turn += 1
        let mine = turn
        let now = Date()
        let plan = plans(doc, now, askPaid: UserDefaults.standard.object(forKey: "askPaid") as? Bool ?? true)
        let ids = Set(plan.map(\.id))
        let waiting = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("ls-") && !ids.contains($0) }
        guard mine == turn else { return }
        center.removePendingNotificationRequests(withIdentifiers: waiting)
        let book = doc.book(now)
        let settled = doc.lessons.filter { $0.cx || doc.covered($0, book) }.map { "ls-a-" + $0.id } + doc.del.keys.map { "ls-a-" + $0 } + doc.exams.filter(\.wished).map { "ls-x-" + $0.id }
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
