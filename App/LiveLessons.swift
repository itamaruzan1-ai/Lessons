import SwiftUI
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit

/// The countdown in the Dynamic Island and on the lock screen
@MainActor
enum LiveLessons {
    private static var busy = false
    private static var again: Doc?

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
        return LessonAttributes(lesson: l.id, name: s?.name ?? "תלמיד", place: l.isZoom ? "זום" : "בבית", zoom: l.isZoom ? (s?.zl ?? "") : "",
                                start: l.start, end: l.finish, color: Store.shared.rgb(l))
    }
    private static func same(_ a: LessonAttributes, _ b: LessonAttributes) -> Bool {
        a.lesson == b.lesson && a.name == b.name && a.place == b.place && a.zoom == b.zoom && a.start == b.start && a.end == b.end && a.color == b.color
    }

    private static func run(_ doc: Doc) async {
        let d = UserDefaults.standard, now = Date()
        let on = d.object(forKey: "liveOn") as? Bool ?? true
        let lead = Double(d.object(forKey: "liveLead") as? Int ?? 30) * 60
        // After the end it stays for ten minutes, for marking the payment
        let wanted = on ? doc.lessons.filter { !$0.cx && !($0.paid && $0.start <= now) && $0.finish.addingTimeInterval(600) > now && $0.start < now.addingTimeInterval(8 * 86400) }
            .sorted { $0.start < $1.start } : []
        var live = Set<String>()
        for a in Activity<LessonAttributes>.activities {
            guard let l = wanted.first(where: { $0.id == a.attributes.lesson }), same(attributes(l, doc), a.attributes),
                  a.activityState != .dismissed, a.activityState != .ended, !live.contains(l.id) else {
                // One that the user swiped away stays away
                if a.activityState == .dismissed, wanted.contains(where: { $0.id == a.attributes.lesson }) { live.insert(a.attributes.lesson) }
                else { await a.end(nil, dismissalPolicy: .immediate) }
                continue
            }
            live.insert(l.id)
            if l.start <= now, !a.content.state.began {
                await a.update(ActivityContent(state: .init(began: true), staleDate: l.finish))
            }
        }
        guard allowed, UIApplication.shared.applicationState == .active else { return }
        for l in wanted.prefix(6) where !live.contains(l.id) && l.finish > now {
            let show = l.start.addingTimeInterval(-lead), began = l.start <= now
            let content = ActivityContent(state: LessonAttributes.ContentState(began: began), staleDate: began ? l.finish : l.start, relevanceScore: 100)
            do {
                if show <= now {
                    _ = try Activity.request(attributes: attributes(l, doc), content: content, pushType: nil)
                } else if #available(iOS 26.0, *) {
                    let s = doc.student(l.sid)?.name ?? "שיעור"
                    _ = try Activity.request(attributes: attributes(l, doc), content: content, pushType: nil, style: .standard,
                                             alertConfiguration: AlertConfiguration(title: "\(s) ב-\(l.time)", body: "\(l.place)", sound: .default), start: show)
                } else { break }
            } catch { break }      // the system's limit on activities was reached; the nearest ones are in
        }
    }

    /// Lead time changed: the waiting ones must be scheduled again
    static func restart(_ doc: Doc) async {
        for a in Activity<LessonAttributes>.activities where a.attributes.start > Date() { await a.end(nil, dismissalPolicy: .immediate) }
        await update(doc)
    }
}
#else
@MainActor enum LiveLessons {
    static var allowed: Bool { true }
    static func update(_ doc: Doc) async {}
    static func restart(_ doc: Doc) async {}
}
#endif
