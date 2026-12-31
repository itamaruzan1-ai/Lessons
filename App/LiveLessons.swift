import SwiftUI
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit

/// The countdown in the Dynamic Island and on the lock screen
@MainActor
enum LiveLessons {
    private static var busy = false
    private static var again: Doc?

    /// Minutes before a lesson, 0 when it is off. Two hours unless he chose otherwise.
    static var lead: Int {
        if Companion.on { return 0 }        // nothing counts on a screen that the student sees
        let d = UserDefaults.standard
        return d.object(forKey: "liveOn") as? Bool ?? true ? d.object(forKey: "liveLead") as? Int ?? 120 : 0
    }
    /// From iOS 26 it can be scheduled ahead, and comes up with the app closed
    static var alone: Bool { if #available(iOS 26.0, *) { return allowed && lead > 0 }; return false }

    static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func update(_ doc: Doc) async {
        if busy { again = doc; return }
        busy = true
        await run(doc)
        while let d = again { again = nil; await run(d) }
        busy = false
    }

    private static func attributes(_ l: Lesson, _ doc: Doc) -> LessonAttributes {
        let s = doc.student(l.sid)
        return LessonAttributes(lesson: l.id, name: s?.name ?? "תלמיד", place: l.isZoom ? "אונליין" : "בבית", online: l.isZoom, chat: Phone.whatsapp(s?.anyPhone ?? "") != nil, color: Store.shared.rgb(l))
    }
    private static func same(_ a: LessonAttributes, _ b: LessonAttributes) -> Bool {
        a.lesson == b.lesson && a.name == b.name && a.place == b.place && a.online == b.online && a.chat == b.chat && a.color == b.color
    }

    private static func run(_ doc: Doc) async {
        let now = Date(), lead = Double(Self.lead) * 60
        /// The whole truth about one lesson, as the island needs it
        func state(_ l: Lesson) -> LessonAttributes.ContentState {
            let p: LivePhase
            switch doc.stage(l, now) { case .before: p = .soon; case .ask: p = .ask; case .waiting: p = .waiting; case .running: p = .running; case .grace: p = Reminders.goes(l.id) ? .overtime : .grace; case .overtime: p = .overtime; case .ended: p = .over }
            func who(_ x: Lesson) -> String { "\(doc.student(x.sid)?.name ?? "תלמיד") ב־\(Day.time(x.start))" }
            let n = doc.after(l)
            var c = LessonAttributes.ContentState(stage: p.rawValue, start: l.start, end: l.finish, length: l.target)
            c.sky = UserDefaults.standard.string(forKey: "liveSky") ?? "time"
            c.meet = !l.link.isEmpty
            c.early = p == .soon && l.start.timeIntervalSince(now) <= 900
            guard let n else { return c }
            c.next = who(n)
            c.close = n.start.timeIntervalSince(l.finish) <= 900
            c.blocked = l.longer.filter { doc.blocks(l, $0) != nil }
            if !c.blocked.isEmpty { c.who = who(n) }
            if p == .overtime { c.sure = Reminders.pending(l.id) }
            return c
        }
        /// When the system itself moves to the next stage
        func stale(_ l: Lesson) -> Date? {
            switch doc.stage(l, now) { case .before: l.start; case .ask, .running: l.finish; default: nil }
        }
        // Gone as soon as the lesson ended, was canceled or moved away
        let wanted = lead > 0 ? doc.lessons.filter { !$0.cx && $0.finish.addingTimeInterval(3600) > now && doc.stage($0, now) != .ended && $0.start < now.addingTimeInterval(8 * 86400) }
            .sorted { $0.start < $1.start } : []
        /// Not while an earlier lesson still goes on
        func show(_ l: Lesson) -> Date {
            let from = l.start.addingTimeInterval(-lead)
            return wanted.filter { $0.id != l.id && $0.start < l.start && $0.finish > from }.map(\.finish).max().map { min($0, l.start) } ?? from
        }
        var live = Set<String>()
        for a in Activity<LessonAttributes>.activities {
            guard let l = wanted.first(where: { $0.id == a.attributes.lesson }), same(attributes(l, doc), a.attributes),
                  a.activityState != .dismissed, a.activityState != .ended, !live.contains(l.id) else {
                // One that the user swiped away stays away
                if a.activityState == .dismissed, wanted.contains(where: { $0.id == a.attributes.lesson }) { live.insert(a.attributes.lesson) }
                else { await a.end(nil, dismissalPolicy: .immediate) }
                continue
            }
            let old = a.content.state, new = state(l)
            if new.stage == LivePhase.soon.rawValue, old.start != new.start || old.end != new.end || old.sky != new.sky {
                await a.end(nil, dismissalPolicy: .immediate)      // moved before it began: scheduled again below
                continue
            }
            live.insert(l.id)
            if old != new { await a.update(ActivityContent(state: new, staleDate: stale(l), relevanceScore: 100)) }
        }
        guard allowed, UIApplication.shared.applicationState == .active else { return }
        for l in wanted.prefix(6) where !live.contains(l.id) {
            let at = show(l), content = ActivityContent(state: state(l), staleDate: stale(l), relevanceScore: 100)
            do {
                if at <= now {
                    _ = try Activity.request(attributes: attributes(l, doc), content: content, pushType: nil)
                } else if #available(iOS 26.0, *) {
                    let s = doc.student(l.sid)?.name ?? "שיעור"
                    // The system insists on an alert, so it is one without a sound
                    _ = try Activity.request(attributes: attributes(l, doc), content: content, pushType: nil, style: .standard,
                                             alertConfiguration: AlertConfiguration(title: "\(s) ב-\(l.time)", body: "\(l.place)", sound: .named("quiet.wav")), start: at)
                } else { break }
            } catch { break }      // the system's limit on activities was reached; the nearest ones are in
        }
    }

    /// Lead time changed: the waiting ones must be scheduled again
    static func restart(_ doc: Doc) async {
        for a in Activity<LessonAttributes>.activities where a.content.state.start > Date() { await a.end(nil, dismissalPolicy: .immediate) }
        await update(doc)
    }
}
#else
@MainActor enum LiveLessons {
    static var allowed: Bool { true }
    static var alone: Bool { true }
    static var lead: Int { 120 }
    static func update(_ doc: Doc) async {}
    static func restart(_ doc: Doc) async {}
}
#endif
