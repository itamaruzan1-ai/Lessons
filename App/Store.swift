import SwiftUI
import WidgetKit

/// Everything lives in one file inside the app. Nothing is sent to a server.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var doc = Doc() { didSet { book = doc.book(now) } }
    @Published var now = Date() { didSet { book = doc.book(now) } }
    /// How the payments are divided right now
    private(set) var book = Book()
    @Published var toast: String?
    /// One thing that can be done from the message
    struct Act { var title: String, run: () -> Void }
    @Published var toastAct: Act?
    private var said = 0
    /// Lesson to open after a tap on a notification or a widget
    @Published var openLesson: String?
    struct Cheer: Equatable { var id = UUID(); var name: String, amount: Double }
    @Published var celebrate: Cheer?
    @Published var loadProblem: String?

    private var clock: Int64 = 0
    /// False only when there was no room for a copy before the change of the data
    private var ready = true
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
        guard FileManager.default.fileExists(atPath: file.path) else { UserDefaults.standard.set(2, forKey: "shape"); return }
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
        // Before the new kind of data is written for the first time, the file itself is put aside as it is
        if UserDefaults.standard.integer(forKey: "shape") < 2 {
            if Backup.before(file) { UserDefaults.standard.set(2, forKey: "shape") }
            else { ready = false; loadProblem = "לא הצלחתי לשמור עותק של הנתונים לפני העדכון. פנה מקום במכשיר ופתח שוב את האפליקציה." }
        }
        doc = ready ? doc.colored().stamped() : doc.colored()
        clock = doc.latest
    }

    func tick() -> Int64 { clock = max(clock + 1, Int64(Date().timeIntervalSince1970 * 1000)); return clock }

    // MARK: Changes

    private func commit(_ d: Doc, share: Bool = true) {
        doc = ready ? d.colored().stamped() : d.colored()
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
        catch { fail("השמירה נכשלה. בדוק שיש מקום פנוי במכשיר") }
    }

    /// Updates all that follows from the data: widgets, reminders, live countdown
    func settle() async {
        guard !Store.demo else { return }
        if Backup.needed(doc) { runBackup() }
        glance().save()
        WidgetCenter.shared.reloadAllTimelines()
        await CloudSync.write(doc)
        await Reminders.shared.update(doc)
        await LiveLessons.update(doc)
    }

    enum Job: Equatable { case idle, working, done }
    /// Shown on the settings button. Silent when there is no place outside the app to copy to.
    @Published private(set) var backup = Job.idle
    private var showing: Task<Void, Never>?
    private func runBackup() {
        guard Backup.hasFolder else { Backup.auto(doc); return }
        showing?.cancel()
        withAnimation(.snappy) { backup = .working }
        Backup.auto(doc)
        let ok = !UserDefaults.standard.bool(forKey: "backupFailed")
        showing = Task {
            // The writing itself takes a moment, too short to be seen
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            finishBackup(ok)
        }
    }
    private func finishBackup(_ ok: Bool) {
        withAnimation(.snappy) { backup = ok ? .done : .idle }
        guard ok else { return }
        showing = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { backup = .idle }
        }
    }
    /// By hand: into the chosen folder, or anywhere he picks when there is none
    func backupNow() {
        if Backup.hasFolder {
            runBackup()
            if UserDefaults.standard.bool(forKey: "backupFailed") { fail("הגיבוי נכשל. בחר תיקייה מחדש") } else { say("הגיבוי נשמר") }
            return
        }
        let d = doc
        guard let u = Backup.export(d) else { fail("יצירת הקובץ נכשלה"); return }
        FilePicker.save(u) { _ in Backup.mark("savedMark", d); self.say("הגיבוי נשמר"); self.finishBackup(true) }
    }
    func demo(_ j: Job) { backup = j }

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
        for p in d.pays where p.sid == id { d.del[p.id] = t }
        d.pays.removeAll { $0.sid == id }
        for e in d.exams where e.sid == id { d.del[e.id] = t }
        d.exams.removeAll { $0.sid == id }
        for b in d.bills where b.sid == id { d.del[b.id] = t }
        d.bills.removeAll { $0.sid == id }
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
    func put(_ e: Exam) {
        var d = doc, e = e
        e.u = tick()
        if let i = d.exams.firstIndex(where: { $0.id == e.id }) { d.exams[i] = e } else { d.exams.append(e) }
        commit(d)
    }
    func removeExam(_ id: String) {
        var d = doc
        d.exams.removeAll { $0.id == id }; d.del[id] = tick()
        commit(d)
    }
    /// Those to wish good luck now, the nearest first
    var luck: [Exam] { doc.exams.filter { $0.due(now) && doc.student($0.sid) != nil }.sorted { $0.closes < $1.closes } }

    /// Those that are over, to ask how it was
    var asks: [Exam] { doc.exams.filter { $0.over(now) && doc.student($0.sid) != nil }.sorted { $0.closes > $1.closes } }

    /// Everything as it was a moment ago
    func undo(_ old: Doc) {
        withAnimation(.snappy) { commit(Doc.restore(old, over: doc, at: tick())) }
        say("הוחזר")
    }

    // MARK: Payments

    func due(_ l: Lesson) -> Double { doc.due(l, book) }
    func covered(_ l: Lesson) -> Bool { doc.covered(l, book) }
    func received(_ l: Lesson) -> Double { doc.received(l, book) }
    func credit(_ sid: String) -> Double { book.credit[sid] ?? 0 }
    func owed(_ sid: String) -> Double { doc.lessons.filter { $0.sid == sid && status($0) == .unpaid }.reduce(0) { $0 + due($1) } }

    func payID(_ l: Lesson) -> String { doc.payID(l) }
    /// Payments and the lessons they changed, in one step
    func record(_ pays: [Pay], lessons: [Lesson] = []) {
        var d = doc
        for var l in lessons { l.u = tick(); if let i = d.lessons.firstIndex(where: { $0.id == l.id }) { d.lessons[i] = l } }
        for var p in pays { p.u = tick(); if let i = d.pays.firstIndex(where: { $0.id == p.id }) { d.pays[i] = p } else { d.pays.append(p) } }
        commit(d)
    }
    func removePay(_ id: String) {
        var d = doc
        d.pays.removeAll { $0.id == id }; d.del[id] = tick()
        commit(d)
    }
    func opened(_ l: Lesson) -> (Lesson, Pay?) { doc.opened(l) }
    /// From a notification or the lock screen: all that is still missing for this lesson
    func pay(_ id: String, method: String = "") {
        now = Date()
        guard var l = doc.lesson(id), !l.cx, !covered(l) else { return }
        let x = due(l)
        if x > 0 { record([Pay(id: payID(l), sid: l.sid, date: today, amount: x, method: method, ls: [l.id])]) }
        else { l.paid = true; l.method = method; put([l]) }      // no price was set
    }

    // MARK: Prices and summaries

    /// The student with the new prices, and in the same step the lessons that take them. What was already is never touched.
    func reprice(_ s: Student, from day: String?) {
        now = Date()
        var x = s
        if let old = doc.student(s.id) {
            x.rf = day ?? today
            x.rp = ["home", "zoom"].map { m in let r = old.rate(m, on: today); return r > 0 ? Money.plain(r) : "" }.joined(separator: "|")
        }
        let a = day.map { doc.repriced(x, from: $0, now: now) } ?? []
        var d = doc
        x.u = tick()
        if let i = d.students.firstIndex(where: { $0.id == x.id }) { d.students[i] = x }
        for var l in a { l.u = tick(); if let i = d.lessons.firstIndex(where: { $0.id == l.id }) { d.lessons[i] = l } }
        commit(d)
    }
    /// The same summary sent again in the same day is one line
    func sent(_ slip: Slip, _ sid: String, _ way: Bill.Way, to: String) {
        now = Date()
        var d = doc, b = Bill(sid: sid, day: today, time: Day.time(now), way: way, to: to, slip: slip)
        b.u = tick()
        if let i = d.bills.firstIndex(where: { $0.sid == sid && $0.slip == slip }) { b.id = d.bills[i].id; if way == .copied { b.way = d.bills[i].way; b.to = d.bills[i].to }; d.bills[i] = b } else { d.bills.append(b) }
        commit(d)
    }
    func removeBill(_ id: String) {
        var d = doc
        d.bills.removeAll { $0.id == id }; d.del[id] = tick()
        commit(d)
    }
    /// Newest first, also those that went out with a brother or a sister
    func bills(_ sid: String) -> [Bill] { doc.bills.filter { b in b.sid == sid || b.slip.kids.contains { $0.id == sid } }.sorted { ($0.day, $0.time, $0.u) > ($1.day, $1.time, $1.u) } }
    func settled(_ b: Bill) -> Bool { b.slip.rows.allSatisfy { r in doc.lesson(r.id).map { $0.cx || covered($0) } ?? true } }

    // MARK: Online

    /// "off" goes back to a plain lesson online
    func setLink(_ id: String, _ link: String) {
        guard var l = doc.lesson(id), Lesson.isMeet(link) || link == "off" else { return }
        l.ml = link
        put([l])
    }

    // MARK: The lesson itself

    typealias Move = Doc.Move
    func change(_ id: String, _ m: Move) {
        now = Date()
        let a = doc.moved(id, m, now)
        guard !a.isEmpty else { return }
        record([], lessons: a)
        if case .extend = m { Buzz.shared.play(.notch) }
    }
    /// The first day on which lessons wait for an approval
    static var since: String {
        let d = UserDefaults.standard
        if let s = d.string(forKey: "flowFrom") { return s }
        d.set(Day.today(), forKey: "flowFrom")
        return Day.today()
    }
    var pending: [Lesson] { doc.pending(now, from: Store.since) }

    /// The charge is final only from here. It is one of the few fixed lengths, and never by the minute.
    func approve(_ x: Lesson, _ minutes: Int) {
        guard let (l, pays) = doc.approved(x, minutes) else { return }
        record(pays, lessons: [l])
    }

    /// With `money` false the payments that were only for this lesson go too. Otherwise the money waits for the next lesson.
    func removeLesson(_ id: String, keepMoney: Bool) {
        guard let l = doc.lesson(id) else { return }
        let only = doc.pays.filter { p in let a = book.parts[p.id] ?? []; return !a.isEmpty && a.allSatisfy { $0.lesson == id } }
        if keepMoney, let p = opened(l).1 { record([p]) }
        removeLesson(id)
        if !keepMoney { for p in only { removePay(p.id) } }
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
        // A meeting that was just made on the other device: offered here too, on top of whatever is open
        let fresh = merged.lessons.filter { l in !l.link.isEmpty && l.date == today && !l.cx && doc.lesson(l.id)?.link != l.link }
        if merged != doc.sorted() { withAnimation(.snappy) { commit(merged, share: false) } }
        for l in fresh { let n = name(l); Task { await Reminders.shared.link(l, n) } }
        return merged != other.sorted()
    }

    func demo(_ d: Doc, now: Date) { doc = d.colored().stamped(); self.now = now }

    func say(_ t: String, _ act: Act? = nil) {
        said += 1
        let mine = said
        withAnimation(.spring(duration: 0.35)) { toast = t; toastAct = act }
        Task {
            try? await Task.sleep(nanoseconds: act == nil ? 2_300_000_000 : 6_000_000_000)
            if mine == said { hush() }
        }
    }
    func hush() { withAnimation(.easeOut(duration: 0.25)) { toast = nil; toastAct = nil } }

    // MARK: Reading

    struct Week { var from = "", lessons = 0, hours = 0.0, paid = 0.0, waiting = 0.0, days = [Double](repeating: 0, count: 7) }
    /// Sunday to Saturday, lessons still ahead included. 0 is the current week, -1 the one before.
    func week(_ n: Int) -> Week {
        let from = Day.add(Day.sunday(of: today), 7 * n), to = Day.add(from, 6)
        var w = Week(from: from)
        for l in doc.lessons where !l.cx && l.date >= from && l.date <= to {
            let h = Double(l.taught) / 60
            w.lessons += 1; w.hours += h; w.days[Day.weekday(l.date)] += h
            w.paid += received(l); w.waiting += due(l)
        }
        return w
    }

    var today: String { Day.key(now) }
    func status(_ l: Lesson) -> LessonStatus { doc.status(l, now: now, book) }
    func name(_ l: Lesson) -> String { doc.student(l.sid)?.name ?? "תלמיד נמחק" }
    var ordered: [Lesson] { doc.lessons.sorted { ($0.date, $0.time) < ($1.date, $1.time) } }
    /// Who is still learning, א to ת
    var active: [Student] { doc.students.filter { !$0.ar }.sorted { $0.name.localizedCompare($1.name) == .orderedAscending } }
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
        let t = Date(), b = doc.book(t), from = Day.today(t), to = Day.add(from, 21)
        let a = ordered.filter { !$0.cx && $0.date >= from && $0.date <= to }.prefix(60)
        return Glance(items: a.map { .init(id: $0.id, name: name($0), start: $0.start, end: $0.finish, zoom: $0.isZoom, color: rgb($0), tint: Ink.tones[abs(Int(doc.student($0.sid)?.tone ?? "") ?? 0) % Ink.tones.count], plan: $0.start.addingTimeInterval(Double($0.length) * 60), done: !$0.te.isEmpty || !$0.bm.isEmpty, ask: $0.ts.isEmpty && $0.te.isEmpty, meet: !$0.link.isEmpty) },
                      unpaid: UserDefaults.standard.bool(forKey: "walletOff") ? 0 : doc.lessons.filter { doc.status($0, now: t, b) == .unpaid }.count)
    }
}
