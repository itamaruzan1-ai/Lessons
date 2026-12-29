import Foundation

/// Dates are kept as "2026-12-29" and times as "16:00", local time, as on the site.
enum Day {
    static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.firstWeekday = 1
        return c
    }
    static let names = ["ראשון", "שני", "שלישי", "רביעי", "חמישי", "שישי", "שבת"]
    static let letters = ["א׳", "ב׳", "ג׳", "ד׳", "ה׳", "ו׳", "ש׳"]
    static let months = ["ינואר", "פברואר", "מרץ", "אפריל", "מאי", "יוני", "יולי", "אוגוסט", "ספטמבר", "אוקטובר", "נובמבר", "דצמבר"]

    static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    static func key(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(pad(c.month!))-\(pad(c.day!))"
    }
    static func time(_ d: Date) -> String {
        let c = cal.dateComponents([.hour, .minute], from: d)
        return pad(c.hour!) + ":" + pad(c.minute!)
    }
    static func today(_ now: Date = Date()) -> String { key(now) }

    private static func ints(_ s: String, _ sep: Character) -> [Int] { s.split(separator: sep).compactMap { Int($0) } }

    static func date(_ day: String, _ time: String = "00:00") -> Date {
        let d = ints(day, "-"), t = ints(time, ":")
        guard d.count == 3, t.count == 2 else { return .distantPast }
        return cal.date(from: DateComponents(year: d[0], month: d[1], day: d[2], hour: t[0], minute: t[1])) ?? .distantPast
    }
    static func minutes(_ t: String) -> Int { let p = ints(t, ":"); return p.count == 2 ? p[0] * 60 + p[1] : 0 }
    static func clock(_ m: Int) -> String { pad((m / 60) % 24) + ":" + pad(m % 60) }
    static func add(_ day: String, _ n: Int) -> String {
        key(cal.date(byAdding: .day, value: n, to: date(day, "12:00")) ?? .distantPast)
    }
    /// Whole days from a to b
    static func gap(_ a: String, _ b: String) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: date(a, "12:00")), to: cal.startOfDay(for: date(b, "12:00"))).day ?? 0
    }
    static func weekday(_ day: String) -> Int { cal.component(.weekday, from: date(day, "12:00")) - 1 }
    static func sunday(of day: String) -> String { add(day, -weekday(day)) }

    static func isTime(_ s: String) -> Bool {
        let u = Array(s.utf8)
        guard u.count == 5, u[2] == 58, [0, 1, 3, 4].allSatisfy({ (48...57).contains(u[$0]) }) else { return false }
        let p = ints(s, ":"); return p[0] < 24 && p[1] < 60
    }
    static func isDay(_ s: String) -> Bool {
        let u = Array(s.utf8)
        guard u.count == 10, u[4] == 45, u[7] == 45 else { return false }
        return key(date(s, "12:00")) == s
    }

    /// 29.12
    static func short(_ day: String) -> String { let p = ints(day, "-"); return p.count == 3 ? "\(p[2]).\(p[1])" : day }
    static func full(_ day: String) -> String { "יום \(names[weekday(day)]), \(short(day))" }
    /// היום / מחר / יום שלישי
    static func near(_ day: String, now: Date = Date()) -> String {
        switch gap(today(now), day) {
        case 0: return "היום"
        case 1: return "מחר"
        case -1: return "אתמול"
        default: return "יום " + names[weekday(day)]
        }
    }
    /// Always reads 16:00–17:00, start on the left, also inside Hebrew text
    static func range(_ a: String, _ b: String) -> String { "\u{2066}\(a)–\(b)\u{2069}" }
    static func range(_ a: Date, _ b: Date) -> String { range(time(a), time(b)) }
    /// שעה, שעה וחצי, שעתיים, 75 דק׳
    static func long(_ m: Int) -> String {
        switch m { case 60: return "שעה"; case 90: return "שעה וחצי"; case 120: return "שעתיים"; case 180: return "3 שעות"; default: return m % 60 == 0 ? "\(m / 60) שעות" : "\(m) דק׳" }
    }
    static func span(_ minutes: Int) -> String {
        switch minutes {
        case ..<1: return "עכשיו"
        case 1: return "דקה"
        case 2..<60: return "\(minutes) דקות"
        case 60: return "שעה"
        case 61..<120: return "שעה ו-\(minutes - 60) דק׳"
        case 120: return "שעתיים"
        case 1440: return "יום"
        default:
            let h = minutes / 60, m = minutes % 60
            return m == 0 ? "\(h) שעות" : "\(h) שעות ו-\(m) דק׳"
        }
    }
}

enum Phone {
    static func international(_ p: String) -> String {
        var n = p.filter { $0.isASCII && $0.isNumber }
        if n.isEmpty { return "" }
        if n.hasPrefix("00") { n.removeFirst(2) } else if n.hasPrefix("0") { n = "972" + n.dropFirst() }
        return n
    }
    static func whatsapp(_ p: String, text: String = "") -> URL? {
        let n = international(p)
        guard !n.isEmpty else { return nil }
        var c = URLComponents(string: "https://wa.me/" + n)!
        if !text.isEmpty { c.queryItems = [URLQueryItem(name: "text", value: text)] }
        return c.url
    }
    static func call(_ p: String) -> URL? {
        let n = p.filter { ($0.isASCII && $0.isNumber) || $0 == "+" }
        return n.isEmpty ? nil : URL(string: "tel:" + n)
    }
}
