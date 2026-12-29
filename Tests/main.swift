import Foundation

var failed = 0
func check(_ ok: Bool, _ name: String) { print((ok ? "ok   " : "FAIL ") + name); if !ok { failed += 1 } }

// Same shape as the file the site exports, with its loose types
let site = """
{"students":[{"id":"s1","u":1790000000000,"name":"דני","price":"","ph":130,"pz":"110","dm":"zoom","phone":"050-1234567"},
{"id":"s2","name":"נועה","price":"120","ph":null}],
"lessons":[{"id":"l1","sid":"s1","date":"2026-09-21","time":"16:00","end":"17:30","mode":"zoom","cp":"","cx":false,"paid":true,"amount":220,"method":"ביט","note":"","u":1790100000000},
{"id":"l2","sid":"s2","date":"2026-09-22","time":"10:00","mode":"home","paid":false}],
"theme":"dark","fs":1,"haptics":true,"syncVersion":2,"del":{"old":1780000000000},"cv":{"rb":1790000000000},
"cal":false,"rm":"08:00","rb":30,"nm":"cal","snap":"daily","ch":"3","cz":"7","cc":"8"}
""".data(using: .utf8)!
let d = try Doc.read(site)
check(d.students.count == 2 && d.lessons.count == 2, "reads a site backup")
check(d.before == 30 && d.setting("ch") == "3", "reads settings")
check(d.students[0].rate("home") == 130 && d.students[0].rate("zoom") == 110, "own prices")
check(d.students[1].rate("home") == 120, "falls back to the general price")
check(d.listPrice(d.lesson("l1")!) == 165, "90 minutes cost one and a half hours")
check(d.lesson("l1")!.amount == "220", "numeric amount")
check(d.lesson("l2")!.endTime == "11:00", "missing end is one hour")
check(d.status(d.lesson("l2")!, now: Day.date("2026-09-22", "10:59")) == .soon, "still running")
check(d.status(d.lesson("l2")!, now: Day.date("2026-09-22", "11:00")) == .unpaid, "ended, unpaid")
check(try Doc.read(d.json()) == d.sorted(), "write and read again")

func throwsBad(_ s: String) -> Bool { (try? Doc.read(s.data(using: .utf8)!)) == nil }
check(throwsBad("{}"), "rejects an unrelated file")
check(throwsBad(#"{"students":[],"lessons":[{"id":"a","sid":"b","date":"2026-02-30","time":"10:00"}]}"#), "rejects an impossible date")
check(throwsBad(#"{"students":[{"id":"a","name":"x"},{"id":"a","name":"y"}],"lessons":[]}"#), "rejects duplicates")

// Two devices
var phone = d, pad = d
phone.lessons[0].paid = false; phone.lessons[0].u = 1790200000000
pad.lessons[0].note = "ישן"; pad.lessons[0].u = 1790150000000
pad.students.append({ var s = Student(id: "s3", name: "גיל"); s.u = 1790150000000; return s }())
let a = Doc.merge(phone, pad), b = Doc.merge(pad, phone)
check(a == b, "both devices reach the same result")
check(a.lesson("l1")!.paid == false && a.student("s3") != nil, "newer edit wins, additions kept")
check(Doc.merge(a, a) == a, "merging again changes nothing")

var removed = a
removed.students.removeAll { $0.id == "s1" }; removed.del["s1"] = 1790300000000
removed.lessons.removeAll { $0.sid == "s1" }; removed.del["l1"] = 1790300000000
var offline = a
offline.lessons.append({ var l = Lesson(id: "l9", sid: "s1", date: "2026-10-01", time: "12:00"); l.u = 1790400000000; return l }())
let m = Doc.merge(removed, offline)
check(m == Doc.merge(offline, removed), "deletion merge is symmetric")
check(m.student("s1") == nil && m.lesson("l1") == nil && m.lesson("l9") == nil, "a deleted student stays deleted")
check(m.lesson("l2") != nil, "other lessons stay")

let back = Doc.restore(a, over: m, at: 1790500000000)
check(back.student("s1") != nil && back.lessons.count == a.lessons.count, "restore brings everything back")
check(Doc.merge(back, m).student("s1") != nil, "a restore also wins on the other device")

var many = Doc(); many.students = (0..<14).map { Student(id: "k\($0)", name: "x") }
let tinted = many.colored()
check(Set(tinted.students.map(\.tone)).count == 14, "fourteen students get fourteen colours")
check(tinted.colored() == tinted && many.colored() == tinted, "colours stay the same")
check(Doc.merge(tinted, many).students.allSatisfy { !$0.tone.isEmpty }, "a merge keeps the colours")
var intro = Lesson(id: "f1", sid: "s1", date: "2026-08-01", time: "10:00", end: "11:00", mode: "home"); intro.fm = true
check(d.listPrice(intro) == 100 && d.isFirst(intro), "first meeting has its own price")
intro.end = "12:00"; check(d.listPrice(intro) == 230, "only the first hour is reduced")
intro.mode = "zoom"; check(d.listPrice(intro) == 200, "zoom has its own first price")
check(!d.isFirst(Lesson(id: "f2", sid: "s1", date: "2026-12-01", time: "10:00")), "a later lesson is not a first meeting")
check(Doc.valid("fh", "") && Doc.valid("fh", "95.5") && !Doc.valid("fh", "x"), "first price can be empty or a number")
var busy = Doc(); busy.lessons = [Lesson(id: "b1", sid: "s", date: "2026-12-29", time: "17:00", end: "18:00"), Lesson(id: "b2", sid: "s", date: "2026-12-29", time: "18:30", end: "19:30")]
check(busy.freeTime("2026-12-29", from: 16 * 60 + 40, length: 60) == 19 * 60 + 30, "the whole lesson must fit")
check(busy.freeTime("2026-12-29", from: 15 * 60 + 40, length: 60) == 15 * 60 + 45, "next quarter hour when it is free")
check(busy.freeTime("2026-12-29", from: 23 * 60, length: 60) == nil, "nothing after the end of the day")
check(Day.gap("2026-03-26", "2026-03-28") == 2 && Day.add("2026-12-31", 1) == "2027-01-01", "days across clock change and year")
check(Day.sunday(of: "2026-12-29") == "2026-12-27", "week starts on Sunday")
check(Day.range("16:00", "17:00").contains("16:00–17:00"), "time range")
check(Phone.whatsapp("050-1234567")?.absoluteString == "https://wa.me/972501234567", "whatsapp number")
check(Money.shekel(1234.5) == "₪1,234.5" && Money.plain(82.5) == "82.5" && Money.value("82,5") == 82.5, "money")

print(failed == 0 ? "all passed" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
