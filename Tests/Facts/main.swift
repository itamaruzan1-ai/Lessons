import Foundation

// Compiled twice: with the model of version 1.42, and with the one of today (NOW)
let a = CommandLine.arguments
func load(_ p: String) throws -> Doc { try Doc.read(Data(contentsOf: URL(fileURLWithPath: p))) }
let d = try load(a[2])
switch a[1] {
case "copy": try d.json().write(to: URL(fileURLWithPath: a[3]))
case "facts", "stamped":
    #if NOW
    let d = a[1] == "stamped" ? d.stamped() : d
    #endif
    let now = Day.date("2026-12-31", "22:00"), b = d.book(now)
    for s in d.sorted().students { print(s.id, s.u, s.name, s.phone, s.parent, s.pph, s.ph, s.pz, s.price, s.dm, s.notes, s.tone, s.ar, b.credit[s.id] ?? 0, separator: "|") }
    for l in d.sorted().lessons {
        print(l.id, l.u, l.sid, l.date, l.time, l.end, l.mode, l.cp, l.cx, l.paid, l.amount, l.method, l.note, l.fm, l.ts, l.te, l.ba, l.ln, separator: "|")
        print("  ", Day.time(l.start), Day.time(l.finish), l.taught, d.cost(l), d.due(l, b), d.received(l, b), d.status(l, now: now, b), separator: "|")
    }
    for p in d.sorted().pays { print(p.id, p.u, p.sid, p.date, p.amount, p.method, p.note, p.ls.joined(separator: ","), (b.parts[p.id] ?? []).map { "\($0.lesson)=\($0.sum)" }.joined(separator: ","), separator: "|") }
    for k in Doc.defaults.keys.sorted() { print(k, d.setting(k), d.cv[k] ?? 0) }
    for k in d.del.keys.sorted() { print("del", k, d.del[k]!) }
#if NOW
case "fresh":
    var x = d
    for i in x.lessons.indices.prefix(12) { x.lessons[i].bm = "90"; x.lessons[i].ex = "90"; x.lessons[i].mode = "zoom"; x.lessons[i].ml = i % 2 == 0 ? "https://meet.google.com/abc-defg-hij" : "off"; x.lessons[i].u += 1 }
    x = x.stamped()
    for i in x.lessons.indices.prefix(6) { x.lessons[i].dc = "10"; x.lessons[i].dr = "הנחת אחים" }
    x.bills = [Bill(id: "bill", u: 7, sid: x.students[0].id, day: "2026-12-31", time: "20:00", way: .copied, to: "", slip: x.slip(Array(x.lessons.prefix(3)), now: Day.date("2026-12-31", "22:00"), x.book(Day.date("2026-12-31", "22:00"))))]
    x.students[0].pg = "f"; x.students[0].u += 1
    x.exams = [Exam(id: "ex", sid: x.students[0].id, date: "2027-01-05", time: "09:00")]
    try x.json().write(to: URL(fileURLWithPath: a[3]))
case "merged":
    let back = try load(a[3])
    guard back.exams.isEmpty, Doc.merge(d, back) == d.sorted(), Doc.merge(back, d) == d.sorted() else { print("FAIL an old device harms the new data"); exit(1) }
    print("ok   nothing new is lost on the way through a device with version 1.42")
#endif
default: exit(2)
}
