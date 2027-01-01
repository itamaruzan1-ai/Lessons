import Foundation

// The document format is the same one the web site exported, so a backup file
// from the site opens here as is. Only Foundation is used, so the tests run on a Mac.

/// Reads a value that the site may have stored as text, number or null.
private struct Loose: Decodable {
    let text: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { text = "" }
        else if let s = try? c.decode(String.self) { text = s }
        else if let n = try? c.decode(Double.self) { text = Money.plain(n) }
        else { text = "" }
    }
}

private extension KeyedDecodingContainer {
    func loose(_ k: Key) -> String { ((try? decodeIfPresent(Loose.self, forKey: k)) ?? nil)?.text ?? "" }
    func flag(_ k: Key) -> Bool { ((try? decodeIfPresent(Bool.self, forKey: k)) ?? nil) ?? false }
    func stamp(_ k: Key) -> Int64 {
        guard let n = (try? decodeIfPresent(Double.self, forKey: k)) ?? nil, n > 0, n < 9_007_199_254_740_992 else { return 0 }
        return Int64(n)
    }
}

enum Money {
    static func value(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
        return v
    }
    /// 130 → "130", 82.5 → "82.5"
    static func plain(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        var s = String(format: "%.2f", v)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }
    static func shekel(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        return "₪" + (f.string(from: NSNumber(value: v)) ?? plain(v))
    }
}

struct Student: Codable, Equatable, Identifiable, Hashable {
    var id: String
    var u: Int64 = 0
    var name: String
    var grade = "", phone = "", parent = "", pph = ""
    var ph = "", pz = "", price = ""
    var dm = "home"
    var notes = ""
    /// The parent whose phone it is: "f" mother, "m" father, empty when not known
    var pg = ""
    /// Permanent Zoom link (new in the app)
    var zl = ""
    /// Personal colour, an index as text (new in the app)
    var tone = ""
    /// In the archive: out of the lists, history kept
    var ar = false
    /// The day from which the prices above hold, and the ones before it ("130|110")
    var rf = "", rp = ""
    /// Brothers and sisters, only when he said so himself: the same word for all the children of one parent
    var fam = ""

    init(id: String = UUID().uuidString.lowercased(), name: String) { self.id = id; self.name = name }

    enum CodingKeys: String, CodingKey { case id, u, name, grade, phone, parent, pph, ph, pz, price, dm, notes, zl, tone, ar, pg, rf, rp, fam }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        u = c.stamp(.u)
        grade = c.loose(.grade); phone = c.loose(.phone); parent = c.loose(.parent); pph = c.loose(.pph)
        ph = c.loose(.ph); pz = c.loose(.pz); price = c.loose(.price)
        dm = c.loose(.dm) == "zoom" ? "zoom" : "home"
        notes = c.loose(.notes); zl = c.loose(.zl); tone = c.loose(.tone); ar = c.flag(.ar)
        fam = c.loose(.fam)
        rf = c.loose(.rf); rp = c.loose(.rp); if !Day.isDay(rf) { rf = ""; rp = "" }
        pg = c.loose(.pg); if pg != "f" && pg != "m" { pg = "" }
    }

    func rate(_ mode: String) -> Double {
        let own = mode == "zoom" ? pz : ph
        return Money.value(own.isEmpty ? price : own) ?? 0
    }
    /// The price on that day, also when a new one was already set for later
    func rate(_ mode: String, on day: String) -> Double {
        guard !rf.isEmpty, day < rf else { return rate(mode) }
        let old = rp.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        return (old.count == 2 ? Money.value(old[mode == "zoom" ? 1 : 0]) : nil) ?? rate(mode)
    }
    /// Chosen, or written in the name itself (אמא של נועם)
    var parentIs: String {
        if !pg.isEmpty { return pg }
        let w = parent.split(separator: " ").first.map(String.init) ?? ""
        return ["אמא", "אימא"].contains(w) ? "f" : w == "אבא" ? "m" : ""
    }
    /// The name to greet by. "אמא של נועם" is not one.
    var parentName: String { ["אמא", "אימא", "אבא"].contains(parent.split(separator: " ").first.map(String.init) ?? "") ? "" : parent.trimmingCharacters(in: .whitespaces) }
    /// Only the parent's number is known
    var viaParent: Bool { phone.isEmpty && !pph.isEmpty }
    var anyPhone: String { phone.isEmpty ? pph : phone }
}

struct Lesson: Codable, Equatable, Identifiable, Hashable {
    var id: String
    var u: Int64 = 0
    var sid: String
    var date: String
    var time: String
    var end = ""
    var mode = "home"
    var cp = ""
    var cx = false
    var paid = false
    var amount = "", method = "", note = ""
    /// First meeting with this student, at the introductory price (new in the app)
    var fm = false
    /// What really happened: start and end, and whether to charge by them. Empty means as planned.
    var ts = "", te = ""
    var ba = false
    /// Goes on longer than planned: the new length in minutes. And the length that was approved for charging, empty until then.
    var ex = "", bm = ""
    /// The Google Meet link of this one lesson. "off" when he took it back: then an older copy on the other device cannot bring it back.
    var ml = ""
    /// The hour came, and he answered that they have not begun yet
    var wt = false
    /// What was learned, only if he feels like writing it
    var ln = ""
    /// The hourly prices of this lesson itself, kept since it was made: at home, online, and the first meeting of each.
    /// A new price for the student never reaches a lesson by itself.
    var rt = ""
    /// A discount on this lesson, and what the parent reads about it
    var dc = "", dr = ""

    init(id: String = UUID().uuidString.lowercased(), sid: String, date: String, time: String, end: String = "", mode: String = "home") {
        self.id = id; self.sid = sid; self.date = date; self.time = time; self.end = end; self.mode = mode
    }

    enum CodingKeys: String, CodingKey { case id, u, sid, date, time, end, mode, cp, cx, paid, amount, method, note, fm, ts, te, ba, ln, ex, bm, wt, ml, rt, dc, dr }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sid = try c.decode(String.self, forKey: .sid)
        date = try c.decode(String.self, forKey: .date)
        time = try c.decode(String.self, forKey: .time)
        u = c.stamp(.u)
        end = c.loose(.end)
        mode = c.loose(.mode) == "zoom" ? "zoom" : "home"
        cp = c.loose(.cp); cx = c.flag(.cx); paid = c.flag(.paid)
        amount = c.loose(.amount); method = c.loose(.method); note = c.loose(.note); fm = c.flag(.fm)
        ts = c.loose(.ts); te = c.loose(.te); ba = c.flag(.ba); ln = c.loose(.ln)
        ex = c.loose(.ex); bm = c.loose(.bm); wt = c.flag(.wt); ml = c.loose(.ml)
        rt = c.loose(.rt); dc = c.loose(.dc); dr = c.loose(.dr)
        if Lesson.parts(rt) == nil { rt = "" }
        if (Money.value(dc) ?? 0) <= 0 { dc = "" }
        if !Lesson.isMeet(ml) && ml != "off" { ml = "" }
        if !Lesson.isLength(ex) { ex = "" }
        if !Lesson.isLength(bm) { bm = "" }
        if !Day.isTime(ts) { ts = "" }
        if !Day.isTime(te) { te = "" }
    }

    static func parts(_ s: String) -> [String]? {
        let a = s.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        return a.count == 4 && a.allSatisfy { $0.isEmpty || (Money.value($0) ?? -1) >= 0 } ? a : nil
    }
    private func kept(_ i: Int) -> Double? { Lesson.parts(rt).flatMap { Money.value($0[i + (isZoom ? 1 : 0)]) } }
    var ownRate: Double? { kept(0) }
    var ownIntro: Double? { kept(2) }
    var discount: Double { max(0, Money.value(dc) ?? 0) }

    /// Online. The word in the file stays as it was, so that every older lesson and backup still opens.
    var isZoom: Bool { mode == "zoom" }
    var place: String { isZoom ? "אונליין" : "פרונטלי בבית" }
    var startKey: String { date + " " + time }
    var hours: String { Day.range(Day.time(start), Day.time(finish)) }
    var endTime: String { end.isEmpty ? Day.clock(Day.minutes(time) + 60) : end }
    /// Planned minutes. A missing or reversed end counts as one hour, as on the site.
    var length: Int { let d = Day.minutes(endTime) - Day.minutes(time); return d > 0 ? d : 60 }
    var planStart: Date { Day.date(date, time) }
    var planEnd: Date { planStart.addingTimeInterval(Double(length) * 60) }
    /// The real times when they are known, and the plan otherwise
    var start: Date { ts.isEmpty ? planStart : Day.date(date, ts) }
    var finish: Date {
        let e = te.isEmpty ? .distantPast : Day.date(date, te)
        return e > start ? e : start.addingTimeInterval(Double(target) * 60)
    }
    /// Only when there is a meeting to join
    var link: String { isZoom && Lesson.isMeet(ml) ? ml : "" }
    static func isMeet(_ s: String) -> Bool {
        guard let u = URLComponents(string: s) else { return false }
        return u.scheme == "https" && u.host == "meet.google.com" && u.path.count > 3
    }
    /// By the minute there would be odd agorot
    static func round(_ v: Double, _ whole: Bool) -> Double { whole ? v.rounded() : (v * 100).rounded() / 100 }
    static func isLength(_ s: String) -> Bool { s.isEmpty || (Int(s).map { (1...1439).contains($0) } ?? false) }
    /// How long it is meant to be now, after what he chose during it
    var target: Int { Int(ex) ?? length }
    /// Forgets what happened, when the plan itself changes
    mutating func reset() { ts = ""; te = ""; ba = false; ex = ""; bm = ""; wt = false }

    /// An hour, an hour and a half or two. A plan of another length is offered as well.
    var charges: [Int] { ([60, 90, 120] + ([60, 90, 120].contains(length) ? [] : [length])).sorted() }
    /// The nearest to what really happened, and the plan when two are as near
    var proposed: Int { charges.min { a, b in let x = abs(a - taught), y = abs(b - taught); return x == y ? a == length : x < y } ?? length }
    /// To what it may go on
    var longer: [Int] { [90, 120].filter { $0 > target && Day.minutes(Day.time(start)) + $0 <= 1439 } }
    /// Minutes from the real start to the real end
    var taught: Int { max(1, Int((finish.timeIntervalSince(start) / 60).rounded())) }
    var billed: Int { Int(bm) ?? (ba ? taught : length) }
    var noted: Bool { !ln.isEmpty }
}

/// Where a lesson stands at one moment. If nothing is ever answered, it began and ended as planned.
enum Stage { case before, ask, waiting, running, grace, overtime, ended }

/// How one lesson came to its price
struct Price: Equatable {
    struct Off: Codable, Equatable { var why: String, sum: Double }
    /// By the hour, before any discount, what was taken off, and what is left to pay
    var rate: Double, full: Double, off: [Off], sum: Double
    /// Set by hand, so it is not the hours times the rate
    var fixed: Bool
}

/// The picture that a parent gets. Everything in it is written down here, so that it can be opened later exactly as it was sent.
struct Slip: Codable, Equatable {
    struct Row: Codable, Equatable, Identifiable {
        var id: String, date: String, from: String, to: String, zoom: Bool, minutes: Int
        var rate: Double, full: Double, off: [Price.Off], sum: Double, fixed: Bool
    }
    struct Kid: Codable, Equatable, Identifiable {
        var id: String, name: String, tone: String, rows: [Row]
        var sum: Double { Doc.cents(rows.reduce(0) { $0 + $1.sum }) }
    }
    var kids: [Kid], paid: Double, day: String
    var rows: [Row] { kids.flatMap(\.rows) }
    var total: Double { Doc.cents(kids.reduce(0) { $0 + $1.sum }) }
    var left: Double { Doc.cents(total - paid) }
    var minutes: Int { rows.reduce(0) { $0 + $1.minutes } }
    /// The same family name is said once: נועה ואיתי כהן
    var title: String {
        guard kids.count > 1 else { return kids.first?.name ?? "" }
        let n = kids.map { $0.name.split(separator: " ").map(String.init) }
        let last = n.allSatisfy { $0.count > 1 && $0.last == n[0].last } ? n[0].last! : ""
        let a = last.isEmpty ? kids.map(\.name) : n.map { $0.dropLast().joined(separator: " ") }
        return a.dropLast().joined(separator: ", ") + " ו" + a.last! + (last.isEmpty ? "" : " " + last)
    }
    /// The year is said once, or twice when it changes
    var span: String {
        let d = rows.map(\.date).sorted()
        guard let a = d.first, let b = d.last else { return "" }
        func y(_ s: String) -> String { Day.short(s) + "." + s.prefix(4) }
        return a == b ? y(a) : Day.range(a.prefix(4) == b.prefix(4) ? Day.short(a) : y(a), y(b))
    }
}

/// A summary that went out: when, how, and what was in it
struct Bill: Codable, Equatable, Identifiable {
    enum Way: String, Codable { case whatsapp, copied, shared, pdf }
    var id = UUID().uuidString.lowercased()
    var u: Int64 = 0
    var sid: String, day: String, time: String, way: Way, to: String, slip: Slip
}

/// Money that was received (new in the app). How it is divided between the lessons is computed, never stored,
/// so two devices always agree about it.
struct Pay: Codable, Equatable, Identifiable, Hashable {
    var id: String
    var u: Int64 = 0
    var sid: String
    var date: String
    var amount: Double
    var method = "", note = ""
    /// The lessons it was given for. They are covered first, the rest goes to the oldest open lessons.
    var ls: [String] = []

    init(id: String = UUID().uuidString.lowercased(), sid: String, date: String, amount: Double, method: String = "", note: String = "", ls: [String] = []) {
        self.id = id; self.sid = sid; self.date = date; self.amount = amount; self.method = method; self.note = note; self.ls = ls
    }
    enum CodingKeys: String, CodingKey { case id, u, sid, date, amount, method, note, ls }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sid = try c.decode(String.self, forKey: .sid)
        date = try c.decode(String.self, forKey: .date)
        amount = Money.value(c.loose(.amount)) ?? 0
        u = c.stamp(.u)
        method = c.loose(.method); note = c.loose(.note)
        ls = ((try? c.decodeIfPresent([String].self, forKey: .ls)) ?? nil) ?? []
    }
}

/// An exam that a student told about, to wish good luck in time
struct Exam: Codable, Equatable, Identifiable, Hashable {
    var id: String
    var u: Int64 = 0
    var sid: String
    var date: String
    /// Empty when the hour is not known
    var time = "", subject = ""
    var wished = false
    /// He asked how it was, or put the question aside
    var asked = false

    init(id: String = UUID().uuidString.lowercased(), sid: String, date: String, time: String = "", subject: String = "") {
        self.id = id; self.sid = sid; self.date = date; self.time = time; self.subject = subject
    }
    enum CodingKeys: String, CodingKey { case id, u, sid, date, time, subject, wished, asked }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sid = try c.decode(String.self, forKey: .sid)
        date = try c.decode(String.self, forKey: .date)
        u = c.stamp(.u)
        time = c.loose(.time); subject = c.loose(.subject); wished = c.flag(.wished); asked = c.flag(.asked)
        if !Day.isTime(time) { time = "" }
    }
    /// מבחן במתמטיקה
    var title: String { subject.isEmpty ? "מבחן" : "מבחן ב" + subject }
    /// When there is no longer a point in wishing: when it begins, or in the afternoon if the hour is not known
    var closes: Date { Day.date(date, time.isEmpty ? "16:00" : time) }
    /// The evening before, and the day itself until it begins
    func due(_ now: Date) -> Bool { !wished && now < closes && now >= Day.date(Day.add(date, -1), "17:00") }
    /// From three hours after it began, or 17:00 if the hour is not known, until the end of the third day after it
    func over(_ now: Date) -> Bool {
        let from = time.isEmpty ? Day.date(date, "17:00") : Day.date(date, time).addingTimeInterval(3 * 3600)
        return !asked && now >= from && now < Day.date(Day.add(date, 4), "00:00")
    }
    func howWasIt(_ s: Student) -> String {
        guard s.viaParent else { return "היי \(s.name), איך היה המבחן?" }
        return "היי\(s.parentName.isEmpty ? "" : " " + s.parentName), מה נשמע? איך היה ל\(s.name) המבחן?"
    }
    func wish(_ s: Student, now: Date) -> String {
        let when = Day.key(now) == date ? "היום" : "מחר"
        if s.viaParent {
            let hi = s.parentName.isEmpty ? "היי, מה נשמע?" : "היי \(s.parentName), מה נשמע?"
            let luck = "ל\(s.name) המון בהצלחה \(when) במבחן 🏆"
            switch s.parentIs {
            case "f": return "\(hi) תמסרי \(luck) ותעדכני אותי איך היה"
            case "m": return "\(hi) תמסור \(luck) ותעדכן אותי איך היה"
            default: return "\(hi) רציתי לאחל \(luck) אשמח לשמוע אחר כך איך היה"
            }
        }
        return "היי \(s.name), המון בהצלחה \(when) במבחן! 🏆"
    }
}

/// The division of all the payments between the lessons at one moment
struct Book: Equatable {
    struct Part: Equatable { var lesson: String, sum: Double }
    /// lesson → covered so far
    var got: [String: Double] = [:]
    /// student → money that has no lesson yet
    var credit: [String: Double] = [:]
    /// payment → where it went
    var parts: [String: [Part]] = [:]
}

enum LessonStatus { case paid, unpaid, soon, canceled }

struct BadFile: Error, Equatable { var why: String }

struct Doc: Codable, Equatable {
    var students: [Student] = []
    var lessons: [Lesson] = []
    var pays: [Pay] = []
    var exams: [Exam] = []
    var bills: [Bill] = []
    /// id → time of deletion
    var del: [String: Int64] = [:]
    /// setting → time of change
    var cv: [String: Int64] = [:]
    var set: [String: String] = [:]

    static let defaults = ["rm": "08:00", "rb": "60", "ch": "3", "cz": "7", "cc": "8", "fh": "100", "fz": "90",
                           "w0": "", "w1": "", "w2": "", "w3": "", "w4": "", "w5": "", "w6": ""]
    init() {}

    private struct Key: CodingKey {
        var stringValue: String; var intValue: Int? { nil }
        init(_ s: String) { stringValue = s }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: Key.self)
        students = try c.decode([Student].self, forKey: Key("students"))
        lessons = try c.decode([Lesson].self, forKey: Key("lessons"))
        pays = c.contains(Key("pays")) ? try c.decode([Pay].self, forKey: Key("pays")) : []
        exams = c.contains(Key("exams")) ? try c.decode([Exam].self, forKey: Key("exams")) : []
        bills = ((try? c.decodeIfPresent([Bill].self, forKey: Key("bills"))) ?? nil) ?? []
        func stamps(_ k: String) -> [String: Int64] {
            let raw = ((try? c.decodeIfPresent([String: Double].self, forKey: Key(k))) ?? nil) ?? [:]
            return raw.filter { $0.value > 0 && $0.value < 9_007_199_254_740_992 }.mapValues { Int64($0) }
        }
        del = stamps("del"); cv = stamps("cv")
        let all = c.stamp(Key("cu"))
        for k in Doc.defaults.keys where c.contains(Key(k)) {
            let v = c.loose(Key(k))
            guard Doc.valid(k, v) else { continue }
            set[k] = v
            if cv[k] == nil, all > 0 { cv[k] = all }
        }
        cv = cv.filter { Doc.defaults[$0.key] != nil }
    }

    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: Key.self)
        try c.encode(students, forKey: Key("students"))
        try c.encode(lessons, forKey: Key("lessons"))
        if !pays.isEmpty { try c.encode(pays, forKey: Key("pays")) }
        if !exams.isEmpty { try c.encode(exams, forKey: Key("exams")) }
        if !bills.isEmpty { try c.encode(bills, forKey: Key("bills")) }
        try c.encode(del, forKey: Key("del"))
        try c.encode(cv, forKey: Key("cv"))
        for (k, v) in set {
            if k == "rb" { try c.encode(Int(v) ?? 0, forKey: Key(k)) } else { try c.encode(v, forKey: Key(k)) }
        }
    }

    static func valid(_ k: String, _ v: String) -> Bool {
        switch k {
        case "rm": return v.isEmpty || Day.isTime(v)
        case "rb": guard let n = Int(v) else { return false }; return n == 0 || (5...40320).contains(n)
        case "w0", "w1", "w2", "w3", "w4", "w5", "w6": return v.isEmpty || v == "off" || Doc.span(v) != nil
        case "fh", "fz": return v.isEmpty || (Money.value(v).map { $0 >= 0 } ?? false)
        default: guard let n = Int(v) else { return false }; return (1...11).contains(n)
        }
    }

    func setting(_ k: String) -> String { set[k] ?? Doc.defaults[k] ?? "" }
    var morning: String { setting("rm") }
    var before: Int { Int(setting("rb")) ?? 0 }

    func student(_ id: String) -> Student? { students.first { $0.id == id } }
    func lesson(_ id: String) -> Lesson? { lessons.first { $0.id == id } }

    // MARK: Prices and status

    /// Zero when no introductory price is set
    func firstPrice(_ mode: String) -> Double { Money.value(setting(mode == "zoom" ? "fz" : "fh")) ?? 0 }
    /// What this lesson was made with. Only one that has nothing kept looks at the student.
    func rate(_ l: Lesson) -> Double { l.ownRate ?? student(l.sid)?.rate(l.mode, on: l.date) ?? 0 }
    func intro(_ l: Lesson) -> Double { l.ownIntro ?? firstPrice(l.mode) }
    /// Only the first hour of a first meeting gets the introductory price
    func listPrice(_ l: Lesson) -> Double {
        let rate = rate(l), intro = intro(l)
        let h = Double(l.billed) / 60
        let sum = l.fm && intro > 0 ? intro + max(0, h - 1) * rate : h * rate
        return Lesson.round(sum, l.ba)
    }
    /// The first quarter hour, from `time` on, in which the whole lesson fits between the others
    func freeTime(_ day: String, from time: Int, length: Int, except id: String = "") -> Int? {
        let busy = lessons.filter { $0.date == day && !$0.cx && $0.id != id }.map { l -> (Int, Int) in let a = Day.minutes(Day.time(l.start)); return (a, a + l.taught) }
        var t = (time + 14) / 15 * 15
        while t + length <= 1439 {
            if !busy.contains(where: { $0.0 < t + length && $0.1 > t }) { return t }
            t += 15
        }
        return nil
    }
    func isFree(_ day: String, _ at: Int, _ length: Int, except id: String = "") -> Bool {
        at + length <= 1439 && !lessons.contains { l in
            guard l.date == day, !l.cx, l.id != id else { return false }
            let a = Day.minutes(Day.time(l.start)); return a < at + length && a + l.taught > at
        }
    }
    func isFirst(_ l: Lesson) -> Bool { !l.sid.isEmpty && !lessons.contains { $0.id != l.id && $0.sid == l.sid && !$0.cx && $0.startKey < l.startKey } }
    func cost(_ l: Lesson) -> Double {
        if l.cx { return 0 }
        let p = Money.value(l.cp) ?? listPrice(l)
        return l.discount > 0 ? Doc.cents(max(0, p - l.discount)) : p
    }
    func price(_ l: Lesson) -> Price {
        let r = rate(l), plain = Lesson.round(Double(l.billed) / 60 * r, l.ba)
        var p = Price(rate: r, full: plain, off: [], sum: cost(l), fixed: false)
        if let own = Money.value(l.cp) { p.full = own; p.fixed = abs(own - plain) > 0.005 }
        else {
            let list = listPrice(l)
            if list < plain - 0.005 { p.off.append(.init(why: "הנחת שיעור ראשון", sum: Doc.cents(plain - list))) } else if list > plain + 0.005 { p.full = list; p.fixed = true }
        }
        let more = Doc.cents(p.full - p.off.reduce(0) { $0 + $1.sum } - p.sum)
        if more > 0.005 && !l.cx { p.off.append(.init(why: l.dr.isEmpty ? "הנחה" : l.dr, sum: more)) }
        return p
    }
    /// Writes into every lesson the prices it has now. Same data gives the same on both devices, and the edit time stays.
    func stamped() -> Doc {
        var d = self
        let who = Dictionary(students.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in lessons.indices {
            let l = lessons[i]
            guard let s = who[l.sid] else { continue }
            var a = Lesson.parts(l.rt) ?? ["", "", "", ""]
            for (k, m) in ["home", "zoom"].enumerated() {
                // No price yet is not a price of zero
                if a[k].isEmpty, s.rate(m, on: l.date) > 0 { a[k] = Money.plain(s.rate(m, on: l.date)) }
                if a[k + 2].isEmpty, l.fm { a[k + 2] = Money.plain(max(0, firstPrice(m))) }
            }
            let t = a.joined(separator: "|")
            if t != "|||" && t != l.rt { d.lessons[i].rt = t }
        }
        return d
    }
    /// The lessons that take the new prices of `s`: only those that have not begun, from that day on, and not yet paid.
    func repriced(_ s: Student, from day: String, now: Date) -> [Lesson] {
        let b = book(now)
        return lessons.filter { $0.sid == s.id && !$0.cx && $0.date >= day && $0.start > now && $0.ts.isEmpty && !covered($0, b) }.map { l in
            var x = l, a = Lesson.parts(l.rt) ?? ["", "", "", ""]
            a[0] = s.rate("home") > 0 ? Money.plain(s.rate("home")) : ""; a[1] = s.rate("zoom") > 0 ? Money.plain(s.rate("zoom")) : ""
            x.rt = a.joined(separator: "|")
            return x
        }
    }

    // MARK: A summary for the parent

    /// What can be asked for now: it took place, it has a price, something is missing, and its hours are not waiting for his approval
    func billable(_ sid: String, now: Date, from: String, _ b: Book) -> [Lesson] {
        let wait = Set(pending(now, from: from).map(\.id))
        return lessons.filter { $0.sid == sid && status($0, now: now, b) == .unpaid && due($0, b) > 0 && !wait.contains($0.id) && stage($0, now) == .ended }
            .sorted { ($0.startKey, $0.id) < ($1.startKey, $1.id) }
    }
    func slip(_ chosen: [Lesson], now: Date, _ b: Book) -> Slip {
        var order = [String]()
        for l in chosen where !order.contains(l.sid) { order.append(l.sid) }
        let kids = order.map { id -> Slip.Kid in
            let rows = chosen.filter { $0.sid == id }.map { l -> Slip.Row in
                let p = price(l)
                // The hours that are charged, so that they always agree with the sum
                return Slip.Row(id: l.id, date: l.date, from: l.time, to: Day.clock(min(1439, Day.minutes(l.time) + l.billed)), zoom: l.isZoom, minutes: l.billed,
                                rate: p.rate, full: p.full, off: p.off, sum: p.sum, fixed: p.fixed || p.rate == 0)
            }
            return Slip.Kid(id: id, name: student(id)?.name ?? "", tone: student(id)?.tone ?? "", rows: rows)
        }
        return Slip(kids: kids, paid: Doc.cents(chosen.reduce(0) { $0 + received($1, b) }), day: Day.key(now))
    }
    func siblings(_ s: Student) -> [Student] { s.fam.isEmpty ? [] : students.filter { $0.id != s.id && $0.fam == s.fam } }
    /// What has to be saved with `s`: the one it was joined to gets the same mark, and the parent's details stay the same for all of them
    func family(_ s: Student, with other: String) -> [Student] {
        var s = s
        guard let o = student(other), o.id != s.id else { s.fam = ""; return [s] }
        s.fam = o.fam.isEmpty ? o.id : o.fam
        var kin = siblings(s).filter { $0.id != o.id }; kin.append(o)
        return [s] + kin.map { k in
            var x = k; x.fam = s.fam; x.parent = s.parent; x.pph = s.pph; x.pg = s.pg
            return x
        }.filter { $0 != student($0.id) }
    }
    func status(_ l: Lesson, now: Date = Date(), _ b: Book? = nil) -> LessonStatus {
        l.cx ? .canceled : covered(l, b ?? book(now)) ? .paid : l.finish <= now ? .unpaid : .soon
    }

    // MARK: Payments

    /// Closed by its own mark (as on the site), or fully covered by payments
    func covered(_ l: Lesson, _ b: Book) -> Bool {
        if l.paid { return true }
        let c = cost(l)
        if c == 0 && l.discount > 0 && !l.cx { return true }      // given for free
        return c > 0 && (b.got[l.id] ?? 0) > c - 0.005
    }
    /// What is still missing for this lesson
    func due(_ l: Lesson, _ b: Book) -> Double {
        l.cx || l.paid ? 0 : Doc.cents(max(0, cost(l) - (b.got[l.id] ?? 0)))
    }
    func received(_ l: Lesson, _ b: Book) -> Double { l.cx ? 0 : l.paid ? Money.value(l.amount) ?? 0 : b.got[l.id] ?? 0 }
    static func cents(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    func book(_ now: Date) -> Book {
        var b = Book()
        guard !pays.isEmpty else { return b }
        let key = Day.key(now)
        let order = pays.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        let by = Dictionary(lessons.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let open = Dictionary(grouping: lessons.filter { !$0.cx && !$0.paid && ($0.date < key || $0.date == key && $0.finish <= now) }, by: \.sid)
            .mapValues { $0.sorted { ($0.startKey, $0.id) < ($1.startKey, $1.id) } }
        var left = [String: Double]()
        func give(_ p: Pay, _ l: Lesson) {
            let x = Doc.cents(min(left[p.id] ?? 0, due(l, b)))
            guard x > 0 else { return }
            left[p.id] = Doc.cents((left[p.id] ?? 0) - x)
            b.got[l.id] = Doc.cents((b.got[l.id] ?? 0) + x)
            b.parts[p.id, default: []].append(.init(lesson: l.id, sum: x))
        }
        // First every payment covers what it was given for, and only then the rest fills older holes
        for p in order {
            left[p.id] = max(0, p.amount)
            // One device wrote this sum as a payment while the other still kept the old mark on the lesson: it is the same money, once
            if p.id.hasPrefix("q-"), let l = by[String(p.id.dropFirst(2))], l.paid { left[p.id] = Doc.cents(max(0, p.amount - (Money.value(l.amount) ?? 0))) }
            for id in p.ls { if let l = by[id], l.sid == p.sid { give(p, l) } }
        }
        for p in order {
            for l in open[p.sid] ?? [] where (left[p.id] ?? 0) > 0 { give(p, l) }
            if let x = left[p.id], x > 0 { b.credit[p.sid] = Doc.cents((b.credit[p.sid] ?? 0) + x) }
        }
        return b
    }

    /// The first payment of a lesson has a fixed id, so marking it on both devices gives one payment and not two
    func payID(_ l: Lesson) -> String {
        let id = "q-" + l.id
        return Doc.isID(id) && !pays.contains { $0.id == id } ? id : UUID().uuidString.lowercased()
    }
    /// A lesson marked as paid the old way, as a payment that can be corrected
    func opened(_ l: Lesson) -> (Lesson, Pay?) {
        guard l.paid else { return (l, nil) }
        var x = l
        let sum = Money.value(l.amount) ?? 0
        x.paid = false; x.amount = ""; x.method = ""; x.note = ""
        guard sum > 0 else { return (x, nil) }
        return (x, Pay(id: payID(l), sid: l.sid, date: l.date, amount: sum, method: l.method, note: l.note, ls: [l.id]))
    }
    /// What an approval writes. Only the hours, the charge and what was learned are taken from the sheet,
    /// so a payment that came from the other device while it was open is not undone.
    func approved(_ x: Lesson, _ minutes: Int) -> (Lesson, [Pay])? {
        guard let old = lesson(x.id) else { return nil }
        var l = old, pays = [Pay]()
        l.ts = x.ts; l.te = x.te; l.ln = x.ln
        if l.te.isEmpty { l.te = Day.time(l.finish) }
        if l.ts.isEmpty { l.ts = l.time }
        l.bm = String(minutes); l.ba = false; l.wt = false
        // A lesson that got dearer after it was marked as paid
        if l.paid, cost(l) > cost(old) + 0.005 { let (y, p) = opened(l); if let p { l = y; pays = [p] } }
        return (l, pays)
    }

    // MARK: The lesson itself

    enum Move { case started, onTime, notYet, extend(Int), asPlanned, ended }
    /// The lessons that change when he answers. Nothing when the answer no longer fits. Only what happened changes, never the plan.
    func moved(_ id: String, _ m: Move, _ now: Date) -> [Lesson] {
        guard let old = lesson(id), !old.cx, old.date == Day.key(now) else { return [] }
        var l = old, others = [Lesson]()
        /// Whoever was still going on at that moment has finished then. One whose time had already passed keeps waiting for
        /// his own answer: a pause between two lessons is not teaching, and must not be offered as a longer charge.
        func close(_ at: Date) {
            others = lessons.filter { let g = stage($0, now); return $0.id != id && $0.date == l.date && (g == .running || g == .ask) && $0.start < at && $0.finish > at }
                .map { var x = $0; x.te = Day.time(max(at, x.start.addingTimeInterval(60))); return x }
        }
        switch m {
        case .started:
            // Early is fine too
            guard l.te.isEmpty, now < l.planEnd, now > l.planStart.addingTimeInterval(-4 * 3600) else { return [] }
            l.ts = Day.time(now); l.wt = false
            close(now)
        case .onTime:
            guard l.te.isEmpty, l.start <= now else { return [] }
            l.ts = l.time; l.wt = false
            close(l.planStart)
        case .notYet:
            guard l.ts.isEmpty, l.te.isEmpty else { return [] }
            l.wt = true
        case .extend(let n):
            guard l.te.isEmpty, l.start <= now, l.longer.contains(n) else { return [] }
            l.ex = String(n); l.wt = false
            if l.ts.isEmpty { l.ts = l.time }
        case .asPlanned:
            guard l.te.isEmpty, l.finish <= now else { return [] }
            l.te = Day.time(l.finish)
        case .ended:
            guard l.te.isEmpty, l.start < now else { return [] }
            l.te = Day.time(max(now, l.start.addingTimeInterval(60)))
        }
        return [l] + others
    }

    // MARK: Teaching hours

    /// "16:00-20:00" in minutes
    static func span(_ v: String) -> (Int, Int)? {
        let p = v.split(separator: "-").map(String.init)
        guard p.count == 2, Day.isTime(p[0]), Day.isTime(p[1]), Day.minutes(p[0]) < Day.minutes(p[1]) else { return nil }
        return (Day.minutes(p[0]), Day.minutes(p[1]))
    }
    /// The lessons of the last four months, for learning habits from
    private func recent(_ today: String) -> [Lesson] { let from = Day.add(today, -120); return lessons.filter { !$0.cx && $0.date >= from && $0.date <= Day.add(today, 7) } }
    /// Between which hours he usually teaches on this weekday. Nothing is guessed from fewer than three days.
    func learned(_ weekday: Int, today: String) -> (Int, Int)? {
        let a = recent(today).filter { Day.weekday($0.date) == weekday }
        guard Set(a.map(\.date)).count >= 3 else { return nil }
        var from = a.map { Day.minutes($0.time) }.sorted(), to = a.map { Day.minutes($0.time) + $0.length }.sorted()
        // One unusual lesson does not stretch the hours
        if a.count >= 8 { from.removeFirst(); to.removeLast() }
        return (from[0], min(1439, to[to.count - 1]))
    }
    enum Window: Equatable { case off, unknown, open(Int, Int) }
    func window(_ day: String, today: String) -> Window {
        let w = Day.weekday(day), v = setting("w\(w)")
        if v == "off" { return .off }
        if let s = Doc.span(v) { return .open(s.0, s.1) }
        return learned(w, today: today).map { .open($0.0, $0.1) } ?? .unknown
    }
    /// The student's own hour: the most common weekday and time, if it happened at least twice
    func habit(_ sid: String, today: String, weekday: Int? = nil) -> (weekday: Int, time: Int)? {
        let a = recent(today).filter { $0.sid == sid && (weekday == nil || Day.weekday($0.date) == weekday) }
        let g = Dictionary(grouping: a) { Day.weekday($0.date) * 1440 + Day.minutes($0.time) }
        guard let top = g.max(by: { ($0.value.count, $0.value.map(\.date).max() ?? "") < ($1.value.count, $1.value.map(\.date).max() ?? "") }), top.value.count >= 2 else { return nil }
        return (top.key / 1440, top.key % 1440)
    }
    /// Who he is most likely to book now: a lesson counts more the closer it is, so both steady and recent students rise
    func likely(today: String, max n: Int = 4) -> [String] {
        let from = Day.add(today, -60), here = Set(students.filter { !$0.ar }.map(\.id))
        var score = [String: Double]()
        for l in lessons where !l.cx && l.date >= from && l.date <= today && here.contains(l.sid) { score[l.sid, default: 0] += 1 / (1 + Double(Day.gap(l.date, today)) / 7) }
        return score.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(n).map(\.key)
    }
    static let grace: Double = 600
    func stage(_ l: Lesson, _ now: Date) -> Stage {
        if l.cx { return .ended }
        if now < l.start { return .before }
        if now < l.finish { return !l.ts.isEmpty || !l.te.isEmpty ? .running : l.wt ? .waiting : .ask }
        // For an hour after the time it may still be going on, unless he said otherwise or the next one has come
        guard l.te.isEmpty, !(l.wt && l.ts.isEmpty), l.bm.isEmpty, now < l.finish.addingTimeInterval(3600),
              !lessons.contains(where: { $0.id != l.id && !$0.cx && $0.date == l.date && $0.start > l.start && $0.start <= now }) else { return .ended }
        // Going over by a few minutes is ordinary. Nothing says so until ten have passed.
        return now < l.finish.addingTimeInterval(Doc.grace) ? .grace : .overtime
    }
    /// It is over, but what really happened was never approved. The next lesson does not wipe it away.
    /// Also one that was paid ahead: the money says nothing about the hours.
    /// `from` is the day this way of working began, so that older lessons are left alone.
    func pending(_ now: Date, from: String) -> [Lesson] {
        let since = max(from, Day.add(Day.key(now), -14))
        return lessons.filter { l in
            !l.cx && l.date >= since && l.bm.isEmpty && l.start <= now && stage(l, now) == .ended && student(l.sid) != nil
        }.sorted { ($0.start, $0.id) > ($1.start, $1.id) }
    }
    /// The one lesson that matters now: what is going on, and otherwise the nearest ahead
    func focus(_ now: Date) -> Lesson? {
        let a = lessons.filter { !$0.cx && $0.finish.addingTimeInterval(3600) > now }.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
        return a.last { let s = stage($0, now); return s != .before && s != .ended } ?? a.first { $0.start > now }
    }
    /// Who comes after it on the same day, within two hours of its end
    func after(_ l: Lesson) -> Lesson? {
        lessons.filter { $0.id != l.id && !$0.cx && $0.date == l.date && $0.start > l.start && $0.start < l.finish.addingTimeInterval(7200) }.min { ($0.start, $0.id) < ($1.start, $1.id) }
    }
    /// The lesson that would be in the way if this one went on to `minutes`
    func blocks(_ l: Lesson, _ minutes: Int) -> Lesson? {
        let to = l.start.addingTimeInterval(Double(minutes) * 60)
        return after(l).flatMap { $0.start < to ? $0 : nil }
    }
    /// "לשעתיים יחפוף למאיה ב־18:30", about that choice alone
    func clashText(_ l: Lesson, _ n: Int) -> String? {
        guard let x = blocks(l, n) else { return nil }
        return "\(n == 90 ? "לשעה וחצי" : "לשעתיים") יחפוף ל\(student(x.sid)?.name ?? "תלמיד") ב־\(Day.time(x.start))"
    }
    /// The later lessons of the same fixed hour: same student, weekday and times
    func followers(_ l: Lesson, now: Date) -> [Lesson] {
        let w = Day.weekday(l.date)
        return lessons.filter { $0.sid == l.sid && $0.id != l.id && !$0.cx && $0.time == l.time && $0.endTime == l.endTime && $0.startKey > l.startKey && Day.weekday($0.date) == w && $0.start > now }
            .sorted { $0.startKey < $1.startKey }
    }
    enum Why: Equatable { case habit, free }
    /// A time worth offering, or nil when there is no honest answer
    func suggest(_ day: String, sid: String, length: Int, now: Date, except id: String = "") -> (time: Int, why: Why)? {
        let today = Day.key(now), from = day == today ? Day.minutes(Day.time(now)) : day < today ? 1440 : 0
        if !sid.isEmpty, let h = habit(sid, today: today, weekday: Day.weekday(day)), h.time >= from, isFree(day, h.time, length, except: id) { return (h.time, .habit) }
        guard case .open(let a, let b) = window(day, today: today), let t = freeTime(day, from: max(a, from), length: length, except: id), t + length <= b else { return nil }
        return (t, .free)
    }
    /// The last thing written about this student before a given lesson
    func lastNote(_ sid: String, before key: String) -> Lesson? {
        lessons.filter { $0.sid == sid && !$0.cx && $0.noted && $0.startKey < key }.max { $0.startKey < $1.startKey }
    }

    // MARK: Files

    static func read(_ data: Data) throws -> Doc {
        let d: Doc
        do { d = try JSONDecoder().decode(Doc.self, from: data) }
        catch { throw BadFile(why: "זה לא קובץ גיבוי של השיעורים") }
        try d.check()
        return d
    }

    func check() throws {
        func ids(_ a: [String]) throws {
            guard Set(a).count == a.count, a.allSatisfy(Doc.isID) else { throw BadFile(why: "יש בקובץ רשומות כפולות או פגומות") }
        }
        try ids(students.map(\.id)); try ids(lessons.map(\.id)); try ids(pays.map(\.id)); try ids(exams.map(\.id)); try ids(bills.map(\.id))
        guard exams.allSatisfy({ Doc.isID($0.sid) && Day.isDay($0.date) }) else { throw BadFile(why: "יש בקובץ מבחן לא תקין") }
        guard pays.allSatisfy({ Doc.isID($0.sid) && Day.isDay($0.date) && $0.amount.isFinite }) else { throw BadFile(why: "יש בקובץ תשלום לא תקין") }
        for l in lessons {
            guard Doc.isID(l.sid), Day.isDay(l.date), Day.isTime(l.time), l.end.isEmpty || Day.isTime(l.end) else {
                throw BadFile(why: "יש בקובץ שיעור עם תאריך או שעה לא תקינים (\(l.date) \(l.time))")
            }
        }
    }

    static func isID(_ s: String) -> Bool {
        (1...160).contains(s.utf8.count) && s.utf8.allSatisfy { b in
            (48...57).contains(b) || (65...90).contains(b) || (97...122).contains(b) || b == 95 || b == 45
        }
    }

    func json(pretty: Bool = false) -> Data {
        let e = JSONEncoder()
        e.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted] : [.sortedKeys]
        return (try? e.encode(sorted())) ?? Data()
    }

    /// Same content always gives the same order, so two devices can compare.
    func sorted() -> Doc {
        var d = self
        d.students.sort { $0.id < $1.id }
        d.lessons.sort { ($0.date, $0.time, $0.id) < ($1.date, $1.time, $1.id) }
        d.pays.sort { ($0.date, $0.id) < ($1.date, $1.id) }
        d.exams.sort { ($0.date, $0.id) < ($1.date, $1.id) }
        d.bills.sort { ($0.day, $0.time, $0.id) < ($1.day, $1.time, $1.id) }
        return d
    }

    var latest: Int64 {
        var m: Int64 = 0
        for s in students { m = max(m, s.u) }
        for l in lessons { m = max(m, l.u) }
        for p in pays { m = max(m, p.u) }
        for e in exams { m = max(m, e.u) }
        for b in bills { m = max(m, b.u) }
        for t in del.values { m = max(m, t) }
        for t in cv.values { m = max(m, t) }
        return m
    }

    static let tones = 14
    /// Gives a colour to whoever has none: the least used one. Same data gives the same colours on both devices,
    /// and the edit time stays as it was, so this never beats a real edit.
    func colored() -> Doc {
        guard students.contains(where: { $0.tone.isEmpty }) else { return self }
        var used = [Int](repeating: 0, count: Doc.tones), d = self
        for s in students { if let n = Int(s.tone), used.indices.contains(n) { used[n] += 1 } }
        for i in d.students.indices.sorted(by: { d.students[$0].id < d.students[$1].id }) where d.students[i].tone.isEmpty {
            let n = used.indices.min { (used[$0], $0) < (used[$1], $1) }!
            d.students[i].tone = "\(n)"; used[n] += 1
        }
        return d
    }

    // MARK: Merge (same rules as the site: the newer edit wins, a deletion wins a tie)

    private static func stable<T: Encodable>(_ v: T) -> String {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        return String(data: (try? e.encode(v)) ?? Data(), encoding: .utf8) ?? ""
    }

    private static func newer<T: Encodable>(_ a: T, _ ta: Int64, than b: T, _ tb: Int64) -> Bool {
        ta == tb ? stable(a) > stable(b) : ta > tb
    }

    static func merge(_ one: Doc, _ two: Doc) -> Doc {
        var r = Doc()
        for d in [one, two] {
            for (id, t) in d.del { r.del[id] = max(r.del[id] ?? 0, t) }
            for (k, v) in d.set {
                let t = d.cv[k] ?? 0
                if let old = r.set[k], !newer([v], t, than: [old], r.cv[k] ?? 0) { continue }
                r.set[k] = v
                r.cv[k] = t > 0 ? t : nil
            }
        }
        var students: [String: Student] = [:], lessons: [String: Lesson] = [:], pays: [String: Pay] = [:], exams: [String: Exam] = [:], bills: [String: Bill] = [:]
        for d in [one, two] {
            for s in d.students {
                if let old = students[s.id], !newer(s, s.u, than: old, old.u) { continue }
                students[s.id] = s
            }
            for l in d.lessons {
                guard let old = lessons[l.id] else { lessons[l.id] = l; continue }
                var win = newer(l, l.u, than: old, old.u) ? l : old
                // A link made on one device is not lost to a change made at the same time on the other
                if win.ml.isEmpty { win.ml = l.ml.isEmpty ? old.ml : l.ml }
                // Neither are the prices it was made with, when it passed through an older version
                if win.rt.isEmpty { win.rt = l.rt.isEmpty ? old.rt : l.rt }
                lessons[l.id] = win
            }
            for p in d.pays {
                if let old = pays[p.id], !newer(p, p.u, than: old, old.u) { continue }
                pays[p.id] = p
            }
            for e in d.exams {
                if let old = exams[e.id], !newer(e, e.u, than: old, old.u) { continue }
                exams[e.id] = e
            }
            for b in d.bills {
                if let old = bills[b.id], !newer(b, b.u, than: old, old.u) { continue }
                bills[b.id] = b
            }
        }
        r.students = students.values.filter { s in r.del[s.id].map { $0 < s.u } ?? true }
        let active = Set(r.students.map(\.id))
        for l in lessons.values {
            // A lesson made on an offline device cannot bring back a deleted student.
            if !active.contains(l.sid), let gone = r.del[l.sid] { r.del[l.id] = max(r.del[l.id] ?? 0, gone, l.u) }
            if let t = r.del[l.id], t >= l.u { continue }
            r.lessons.append(l)
        }
        for p in pays.values {
            if !active.contains(p.sid), let gone = r.del[p.sid] { r.del[p.id] = max(r.del[p.id] ?? 0, gone, p.u) }
            if let t = r.del[p.id], t >= p.u { continue }
            r.pays.append(p)
        }
        for e in exams.values {
            if !active.contains(e.sid), let gone = r.del[e.sid] { r.del[e.id] = max(r.del[e.id] ?? 0, gone, e.u) }
            if let t = r.del[e.id], t >= e.u { continue }
            r.exams.append(e)
        }
        for b in bills.values {
            if !active.contains(b.sid), let gone = r.del[b.sid] { r.del[b.id] = max(r.del[b.id] ?? 0, gone, b.u) }
            if let t = r.del[b.id], t >= b.u { continue }
            r.bills.append(b)
        }
        return r.sorted()
    }

    /// Makes `file` the current state, and dates it so that it also wins on the other device.
    static func restore(_ file: Doc, over current: Doc, at t: Int64) -> Doc {
        var r = Doc()
        r.del = current.del
        r.set = current.set; r.cv = current.cv
        let keepS = Set(file.students.map(\.id)), keepL = Set(file.lessons.map(\.id)), keepP = Set(file.pays.map(\.id)).union(file.exams.map(\.id)).union(file.bills.map(\.id))
        for s in current.students where !keepS.contains(s.id) { r.del[s.id] = t }
        for l in current.lessons where !keepL.contains(l.id) { r.del[l.id] = t }
        for p in current.pays where !keepP.contains(p.id) { r.del[p.id] = t }
        for e in current.exams where !keepP.contains(e.id) { r.del[e.id] = t }
        for b in current.bills where !keepP.contains(b.id) { r.del[b.id] = t }
        for (id, when) in file.del where !keepS.contains(id) && !keepL.contains(id) && !keepP.contains(id) { r.del[id] = max(r.del[id] ?? 0, when) }
        r.students = file.students.map { var s = $0; s.u = t; return s }
        r.lessons = file.lessons.map { var l = $0; l.u = t; return l }
        r.pays = file.pays.map { var p = $0; p.u = t; return p }
        r.exams = file.exams.map { var e = $0; e.u = t; return e }
        r.bills = file.bills.map { var b = $0; b.u = t; return b }
        // The restored rows are newer than any earlier deletion of them.
        for id in keepS.union(keepL).union(keepP) { r.del[id] = nil }
        for (k, v) in file.set { r.set[k] = v; r.cv[k] = t }
        return r.sorted()
    }
}
