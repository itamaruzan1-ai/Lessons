import SwiftUI
import WidgetKit

/// Everything lives in one file inside the app. Nothing is sent to a server.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var doc = Doc()
    @Published var now = Date()
    @Published var toast: String?
    /// Lesson to open after a tap on a notification or a widget
    @Published var openLesson: String?
    struct Cheer: Equatable { var id = UUID(); var name: String, amount: Double }
    @Published var celebrate: Cheer?
    @Published var loadProblem: String?

    private var clock: Int64 = 0
    private var after: Task<Void, Never>?
    private let file: URL
    static let demo = ProcessInfo.processInfo.environment["LESSONS_SHOTS"] != nil

    private init() {
        var dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Lessons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? dir.setResourceValues(v)      // stays on the device, not in the iCloud backup either
        file = dir.appendingPathComponent("state.json")
        if !Store.demo { load() }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { doc = try Doc.read(Data(contentsOf: file)) }
        catch {
            // Keep the damaged file aside. Never write over it.
            let aside = file.deletingLastPathComponent().appendingPathComponent("damaged-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: aside)
            if let (d, day) = Backup.newest() {
                doc = d
                loadProblem = "קובץ הנתונים נפגם. שוחזר הגיבוי מ-\(Day.short(day)). שינויים מאוחרים יותר אולי חסרים."
            } else {
                loadProblem = "קובץ הנתונים נפגם ולא נמצא גיבוי בתוך האפליקציה. אפשר לשחזר מקובץ בהגדרות."
            }
        }
        doc = doc.colored()
        clock = doc.latest
    }

    func tick() -> Int64 { clock = max(clock + 1, Int64(Date().timeIntervalSince1970 * 1000)); return clock }

    // MARK: Changes

    private func commit(_ d: Doc, share: Bool = true) {
        doc = d.colored()
        write()
        after?.cancel()
        after = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await self?.settle()
        }
        if share { PeerSync.shared.send() }
    }

    private func write() {
        guard !Store.demo else { return }
        do { try doc.json().write(to: file, options: .atomic) }
        catch { say("השמירה נכשלה. בדוק שיש מקום פנוי במכשיר") }
    }

    /// Updates all that follows from the data: widgets, reminders, live countdown
    func settle() async {
        guard !Store.demo else { return }
        glance().save()
        WidgetCenter.shared.reloadAllTimelines()
        await Reminders.shared.update(doc)
        await LiveLessons.update(doc)
    }

    func put(_ s: Student) {
        var d = doc, s = s
        s.u = tick()
        if let i = d.students.firstIndex(where: { $0.id == s.id }) { d.students[i] = s } else { d.students.append(s) }
        commit(d)
    }
    func put(_ lessons: [Lesson]) {
        var d = doc
        for var l in lessons {
            l.u = tick()
            if let i = d.lessons.firstIndex(where: { $0.id == l.id }) { d.lessons[i] = l } else { d.lessons.append(l) }
        }
        commit(d)
    }
    func removeLesson(_ id: String) {
        var d = doc
        d.lessons.removeAll { $0.id == id }; d.del[id] = tick()
        commit(d)
    }
    func removeStudent(_ id: String) {
        var d = doc
        let t = tick()
        for l in d.lessons where l.sid == id { d.del[l.id] = t }
        d.lessons.removeAll { $0.sid == id }
        d.students.removeAll { $0.id == id }; d.del[id] = t
        commit(d)
    }
    func set(_ k: String, _ v: String) {
        guard Doc.valid(k, v), doc.setting(k) != v else { return }
        var d = doc
        d.set[k] = v; d.cv[k] = tick()
        commit(d)
    }
    @discardableResult
    func pay(_ id: String, method: String = "") -> Lesson? {
        guard var l = doc.lesson(id), !l.cx, !l.paid else { return nil }
        l.paid = true
        if l.amount.isEmpty { let c = doc.cost(l); l.amount = c > 0 ? Money.plain(c) : "" }
        if !method.isEmpty { l.method = method }
        put([l])
        return l
    }

    /// Marks several lessons as paid, each with its own price
    func payAll(_ ids: [String], method: String) {
        var list = [Lesson]()
        for id in ids {
            guard var l = doc.lesson(id), !l.cx, !l.paid else { continue }
            let c = doc.cost(l)
            l.paid = true; l.method = method; l.amount = c > 0 ? Money.plain(c) : ""
            list.append(l)
        }
        put(list)
    }

    func importFile(_ d: Doc, replace: Bool) {
        clock = max(clock, d.latest, doc.latest)
        Backup.save(doc, name: "before-import")
        commit(replace ? Doc.restore(d, over: doc, at: tick()) : Doc.merge(doc, d))
    }

    /// Data from the other device. Returns true if ours has something that theirs lacks.
    func absorb(_ other: Doc) -> Bool {
        let merged = Doc.merge(doc, other)
        clock = max(clock, merged.latest)
        if merged != doc.sorted() { withAnimation(.snappy) { commit(merged, share: false) } }
        return merged != other.sorted()
    }

    func demo(_ d: Doc, now: Date) { doc = d.colored(); self.now = now }

    func say(_ t: String) {
        withAnimation(.spring(duration: 0.35)) { toast = t }
        Task {
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            if toast == t { withAnimation(.easeOut(duration: 0.25)) { toast = nil } }
        }
    }

    // MARK: Reading

    struct Week { var lessons = 0, hours = 0.0, paid = 0.0, waiting = 0.0, days = [Double](repeating: 0, count: 7) }
    /// Sunday to Saturday of the current week, lessons still ahead included
    var week: Week {
        let from = Day.sunday(of: today), to = Day.add(from, 6)
        var w = Week()
        for l in doc.lessons where !l.cx && l.date >= from && l.date <= to {
            let h = Double(l.length) / 60
            w.lessons += 1; w.hours += h; w.days[Day.weekday(l.date)] += h
            if l.paid { w.paid += Money.value(l.amount) ?? 0 } else { w.waiting += doc.cost(l) }
        }
        return w
    }

    var today: String { Day.key(now) }
    func status(_ l: Lesson) -> LessonStatus { doc.status(l, now: now) }
    func name(_ l: Lesson) -> String { doc.student(l.sid)?.name ?? "תלמיד נמחק" }
    var ordered: [Lesson] { doc.lessons.sorted { ($0.date, $0.time) < ($1.date, $1.time) } }
    var unpaid: [Lesson] { ordered.filter { status($0) == .unpaid } }
    func tint(_ l: Lesson) -> Color { Ink.palette(doc.setting(l.cx ? "cc" : l.isZoom ? "cz" : "ch")) }

    /// Another lesson at the same time
    func clash(_ l: Lesson) -> Lesson? {
        doc.lessons.first { $0.id != l.id && !$0.cx && $0.date == l.date && $0.start < l.finish && $0.finish > l.start }
    }

    func rgb(_ l: Lesson) -> UInt32 {
        let id = doc.setting(l.isZoom ? "cz" : "ch")
        return Ink.palette.first { $0.id == id }?.rgb ?? 0x8E24AA
    }
    private func glance() -> Glance {
        let t = Date(), from = Day.today(t), to = Day.add(from, 21)
        let a = ordered.filter { !$0.cx && $0.date >= from && $0.date <= to }.prefix(60)
        return Glance(items: a.map { .init(id: $0.id, name: name($0), start: $0.start, end: $0.finish, zoom: $0.isZoom, color: rgb($0)) },
                      unpaid: doc.lessons.filter { doc.status($0, now: t) == .unpaid }.count)
    }
}
