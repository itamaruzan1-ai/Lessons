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
    /// Permanent Zoom link (new in the app)
    var zl = ""
    /// Personal colour, an index as text (new in the app)
    var tone = ""

    init(id: String = UUID().uuidString.lowercased(), name: String) { self.id = id; self.name = name }

    enum CodingKeys: String, CodingKey { case id, u, name, grade, phone, parent, pph, ph, pz, price, dm, notes, zl, tone }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        u = c.stamp(.u)
        grade = c.loose(.grade); phone = c.loose(.phone); parent = c.loose(.parent); pph = c.loose(.pph)
        ph = c.loose(.ph); pz = c.loose(.pz); price = c.loose(.price)
        dm = c.loose(.dm) == "zoom" ? "zoom" : "home"
        notes = c.loose(.notes); zl = c.loose(.zl); tone = c.loose(.tone)
    }

    func rate(_ mode: String) -> Double {
        let own = mode == "zoom" ? pz : ph
        return Money.value(own.isEmpty ? price : own) ?? 0
    }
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

    init(id: String = UUID().uuidString.lowercased(), sid: String, date: String, time: String, end: String = "", mode: String = "home") {
        self.id = id; self.sid = sid; self.date = date; self.time = time; self.end = end; self.mode = mode
    }

    enum CodingKeys: String, CodingKey { case id, u, sid, date, time, end, mode, cp, cx, paid, amount, method, note, fm }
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
    }

    var isZoom: Bool { mode == "zoom" }
    var place: String { isZoom ? "זום" : "פרונטלי בבית" }
    var startKey: String { date + " " + time }
    var hours: String { Day.range(time, endTime) }
    var endTime: String { end.isEmpty ? Day.clock(Day.minutes(time) + 60) : end }
    /// Minutes. A missing or reversed end counts as one hour, as on the site.
    var length: Int { let d = Day.minutes(endTime) - Day.minutes(time); return d > 0 ? d : 60 }
    var hoursLong: Double { Double(length) / 60 }
    var start: Date { Day.date(date, time) }
    var finish: Date { start.addingTimeInterval(Double(length) * 60) }
}

enum LessonStatus { case paid, unpaid, soon, canceled }

struct BadFile: Error, Equatable { var why: String }

struct Doc: Codable, Equatable {
    var students: [Student] = []
    var lessons: [Lesson] = []
    /// id → time of deletion
    var del: [String: Int64] = [:]
    /// setting → time of change
    var cv: [String: Int64] = [:]
    var set: [String: String] = [:]

    static let defaults = ["rm": "08:00", "rb": "60", "ch": "3", "cz": "7", "cc": "8", "fh": "100", "fz": "90"]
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
    /// Only the first hour of a first meeting gets the introductory price
    func listPrice(_ l: Lesson) -> Double {
        let rate = student(l.sid)?.rate(l.mode) ?? 0, intro = firstPrice(l.mode)
        let sum = l.fm && intro > 0 ? intro + max(0, l.hoursLong - 1) * rate : l.hoursLong * rate
        return (sum * 100).rounded() / 100
    }
    /// The first quarter hour, from `time` on, in which the whole lesson fits between the others
    func freeTime(_ day: String, from time: Int, length: Int, except id: String = "") -> Int? {
        let busy = lessons.filter { $0.date == day && !$0.cx && $0.id != id }.map { l -> (Int, Int) in let a = Day.minutes(l.time); return (a, a + l.length) }
        var t = (time + 14) / 15 * 15
        while t + length <= 1439 {
            if !busy.contains(where: { $0.0 < t + length && $0.1 > t }) { return t }
            t += 15
        }
        return nil
    }
    func isFirst(_ l: Lesson) -> Bool { !l.sid.isEmpty && !lessons.contains { $0.id != l.id && $0.sid == l.sid && !$0.cx && $0.startKey < l.startKey } }
    func cost(_ l: Lesson) -> Double { l.cx ? 0 : Money.value(l.cp) ?? listPrice(l) }
    func status(_ l: Lesson, now: Date = Date()) -> LessonStatus {
        l.cx ? .canceled : l.paid ? .paid : l.finish <= now ? .unpaid : .soon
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
        try ids(students.map(\.id)); try ids(lessons.map(\.id))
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
        return d
    }

    var latest: Int64 {
        var m: Int64 = 0
        for s in students { m = max(m, s.u) }
        for l in lessons { m = max(m, l.u) }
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
        var students: [String: Student] = [:], lessons: [String: Lesson] = [:]
        for d in [one, two] {
            for s in d.students {
                if let old = students[s.id], !newer(s, s.u, than: old, old.u) { continue }
                students[s.id] = s
            }
            for l in d.lessons {
                if let old = lessons[l.id], !newer(l, l.u, than: old, old.u) { continue }
                lessons[l.id] = l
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
        return r.sorted()
    }

    /// Makes `file` the current state, and dates it so that it also wins on the other device.
    static func restore(_ file: Doc, over current: Doc, at t: Int64) -> Doc {
        var r = Doc()
        r.del = current.del
        r.set = current.set; r.cv = current.cv
        let keepS = Set(file.students.map(\.id)), keepL = Set(file.lessons.map(\.id))
        for s in current.students where !keepS.contains(s.id) { r.del[s.id] = t }
        for l in current.lessons where !keepL.contains(l.id) { r.del[l.id] = t }
        for (id, when) in file.del where !keepS.contains(id) && !keepL.contains(id) { r.del[id] = max(r.del[id] ?? 0, when) }
        r.students = file.students.map { var s = $0; s.u = t; return s }
        r.lessons = file.lessons.map { var l = $0; l.u = t; return l }
        // The restored rows are newer than any earlier deletion of them.
        for id in keepS.union(keepL) { r.del[id] = nil }
        for (k, v) in file.set { r.set[k] = v; r.cv[k] = t }
        return r.sorted()
    }
}
