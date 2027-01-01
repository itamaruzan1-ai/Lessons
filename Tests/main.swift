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
// Payments
func money(_ v: [Pay]) -> Doc {
    var x = Doc(); var s = Student(id: "p", name: "נועה"); s.ph = "100"; x.students = [s]
    x.lessons = (1...3).map { Lesson(id: "m\($0)", sid: "p", date: "2026-12-0\($0)", time: "16:00", end: "17:00") } + [Lesson(id: "m9", sid: "p", date: "2026-12-20", time: "16:00", end: "17:00")]
    x.pays = v; return x
}
let noon = Day.date("2026-12-10", "12:00")
func pay(_ id: String, _ a: Double, _ ls: [String] = []) -> Pay { Pay(id: id, sid: "p", date: "2026-12-05", amount: a, ls: ls) }
var w = money([pay("a", 40, ["m2"])]), bk = w.book(noon)
check(w.due(w.lesson("m2")!, bk) == 60 && w.status(w.lesson("m2")!, now: noon) == .unpaid, "a part payment leaves the rest")
check(w.due(w.lesson("m1")!, bk) == 100, "and goes to the lesson it was given for")
w = money([pay("a", 250, ["m1", "m2", "m3"])]); bk = w.book(noon)
check(w.covered(w.lesson("m2")!, bk) && w.due(w.lesson("m3")!, bk) == 50 && bk.parts["a"]!.count == 3, "one payment over several lessons")
w = money([pay("a", 360, ["m3"])]); bk = w.book(noon)
check(["m1", "m2", "m3"].allSatisfy { w.covered(w.lesson($0)!, bk) } && bk.credit["p"] == 60 && bk.got["m9"] == nil, "the surplus covers old debts, then waits")
bk = w.book(Day.date("2026-12-21", "12:00"))
check(w.due(w.lesson("m9")!, bk) == 40 && bk.credit["p"] == nil, "and is used by the next lesson once it was held")
w = money([pay("a", 100, ["m9"])]); bk = w.book(noon)
check(w.covered(w.lesson("m9")!, bk) && w.due(w.lesson("m1")!, bk) == 100, "a lesson can be paid ahead")
w.lessons[3].cx = true; bk = w.book(noon)
check(w.covered(w.lesson("m1")!, bk), "money of a canceled lesson moves to an open one")
w = money([pay("a", 100, ["m1"]), pay("b", 100, ["m2"])]); w.pays[0].date = "2026-12-09"; bk = w.book(noon)
check(w.due(w.lesson("m1")!, bk) == 0 && w.due(w.lesson("m2")!, bk) == 0 && w.due(w.lesson("m3")!, bk) == 100, "each payment stays with its lesson")
check(try Doc.read(w.json()) == w.sorted(), "payments are written and read")
var other = w; other.pays.removeAll { $0.id == "a" }; other.del["a"] = 5
check(Doc.merge(w, other) == Doc.merge(other, w) && Doc.merge(w, other).pays.count == 1, "a deleted payment stays deleted on both devices")
check(Doc.merge(Doc.restore(w, over: other, at: 9), other).pays.count == 2, "a restore brings payments back")

// What really happened
var real = Lesson(id: "r", sid: "p", date: "2026-12-08", time: "17:00", end: "18:00")
real.ts = "17:07"; check(real.finish == Day.date("2026-12-08", "18:07") && w.listPrice(real) == 100, "a late start moves the end, not the price")
real.ts = ""; real.te = "18:25"; check(real.taught == 85 && w.listPrice(real) == 100, "longer, charged as planned")
real.ba = true; check(w.listPrice(real) == 142, "longer, charged by the minute")
real.ts = "18:30"; check(real.finish > real.start, "an end before the start is ignored")

// A lesson while it goes on
var live = Doc(); live.students = [Student(id: "p", name: "נועה")]
live.lessons = [Lesson(id: "l1", sid: "p", date: "2026-12-29", time: "17:00", end: "18:00"), Lesson(id: "l2", sid: "p", date: "2026-12-29", time: "18:30", end: "19:30")]
func on(_ h: String) -> Date { Day.date("2026-12-29", h) }
func stage(_ h: String) -> Stage { live.stage(live.lessons[0], on(h)) }
check(stage("16:59") == .before && stage("17:00") == .ask && stage("18:09") == .grace && stage("18:10") == .overtime && stage("18:30") == .ended, "asks at the hour, counts past the end, and gives way to the next one")
live.lessons[0].wt = true; check(stage("17:10") == .waiting && stage("18:05") == .ended, "not begun yet")
live.lessons[0].wt = false; live.lessons[0].ts = "16:50"
check(stage("16:55") == .running && live.lessons[0].finish == on("17:50"), "an early start is counted from the start itself")
check(live.focus(on("17:55"))!.id == "l1" && live.focus(on("18:40"))!.id == "l2" && live.after(live.lessons[0])!.id == "l2", "one lesson at a time")
check(live.lessons[0].longer == [90, 120], "an hour may become an hour and a half or two")
live.lessons[0].ts = "17:00"
check(live.blocks(live.lessons[0], 90) == nil && live.blocks(live.lessons[0], 120)?.id == "l2" && live.clashText(live.lessons[0], 90) == nil && live.clashText(live.lessons[0], 120) == "לשעתיים יחפוף לנועה ב־18:30", "says what a longer lesson would run into")
live.lessons[0].ts = "16:50"
live.lessons[0].ex = "90"; check(live.lessons[0].finish == on("18:20") && live.lessons[0].longer == [120] && live.lessons[0].billed == 60, "longer, and charged as planned until approved")
live.lessons[0].te = "18:12"; check(live.lessons[0].taught == 82 && live.lessons[0].proposed == 90, "82 minutes suggest an hour and a half")
live.lessons[0].bm = "90"; check(live.lessons[0].billed == 90 && stage("18:13") == .ended, "and that is final once approved")
check(try Doc.read(live.json()) == live.sorted(), "it is all written and read")
var three = live.lessons[0]; three.ex = ""; three.bm = ""; three.te = "18:05"; check(three.proposed == 60, "exactly between two, the plan wins")

var gone = Doc(); gone.students = live.students
gone.lessons = [Lesson(id: "g1", sid: "p", date: "2026-12-29", time: "17:00", end: "18:00"), Lesson(id: "g2", sid: "p", date: "2026-12-29", time: "18:00", end: "19:00")]
check(gone.pending(on("18:20"), from: "2026-12-29").map(\.id) == ["g1"] && gone.focus(on("18:20"))!.id == "g2", "the next one begins, and the one before waits for approval")
check(gone.pending(on("18:20"), from: "2026-12-30").isEmpty, "older lessons are left alone")
gone.lessons[0].paid = true; check(gone.pending(on("18:20"), from: "2026-12-29").map(\.id) == ["g1"], "paid ahead, and still its hours wait for approval"); gone.lessons[0].paid = false
gone.lessons.removeLast(); gone.lessons[0].ex = "90"
check(gone.lessons[0].finish.timeIntervalSince(on("18:12")) == 18 * 60, "an hour and a half, chosen after twelve minutes, leaves eighteen")
gone.lessons[0].bm = "60"; check(gone.pending(on("19:30"), from: "2026-12-29").isEmpty, "approved once, asked no more")

// Extending, one after another, all through the same answers that the buttons give
func answer(_ d: inout Doc, _ id: String, _ m: Doc.Move, _ h: String) { for l in d.moved(id, m, on(h)) { d.lessons[d.lessons.firstIndex { $0.id == l.id }!] = l } }
func day(_ hours: (String, String)...) -> Doc {
    var x = Doc(); var s = Student(id: "p", name: "נועה"); s.ph = "100"; x.students = [s]
    x.lessons = hours.enumerated().map { Lesson(id: "d\($0.offset + 1)", sid: "p", date: "2026-12-29", time: $0.element.0, end: $0.element.1) }
    return x
}
var e1 = day(("17:00", "18:00"))
answer(&e1, "d1", .extend(90), "18:12")
check(e1.lessons[0].finish == on("18:30") && e1.lessons[0].ts == "17:00" && e1.stage(e1.lessons[0], on("18:12")) == .running, "extending in the overtime goes back to running")
let once = e1; answer(&e1, "d1", .extend(90), "18:13"); check(e1 == once, "the same extension twice changes nothing")
answer(&e1, "d1", .extend(120), "18:35"); check(e1.lessons[0].finish == on("19:00"), "then to two hours, from the beginning and not on top")
answer(&e1, "d1", .extend(90), "18:40"); check(e1.lessons[0].finish == on("19:00"), "never back to a shorter one")
check(e1.cost(e1.lessons[0]) == 100, "the charge does not grow by itself")
answer(&e1, "d1", .ended, "18:47"); check(e1.lessons[0].taught == 107 && e1.lessons[0].proposed == 120, "ended now is the real end")
let shut = e1; answer(&e1, "d1", .extend(120), "18:48"); answer(&e1, "d1", .asPlanned, "19:10"); check(e1 == shut, "after the end no late tap changes it")
var e2 = day(("17:00", "18:00")); answer(&e2, "d1", .started, "17:10"); answer(&e2, "d1", .extend(90), "18:15")
check(e2.lessons[0].finish == on("18:40"), "a late start is counted in the longer one too")
var e3 = day(("17:00", "18:00")); answer(&e3, "d1", .asPlanned, "18:20"); check(e3.lessons[0].te == "18:00" && e3.lessons[0].taught == 60, "ended on time, answered late")
var e4 = day(("17:00", "18:00")); answer(&e4, "d1", .asPlanned, "17:30"); check(e4.lessons[0].te.isEmpty, "not on time before the time")
var e5 = day(("22:40", "23:40")); check(e5.lessons[0].longer.isEmpty, "never past midnight")

var r1 = day(("17:00", "18:00"), ("18:00", "19:00"), ("19:00", "20:00"))
answer(&r1, "d1", .started, "17:00"); answer(&r1, "d2", .started, "18:00"); answer(&r1, "d3", .started, "18:50")
check(r1.lessons.map(\.te) == ["", "18:50", ""] && r1.lessons[0].finish == on("18:00") && r1.lessons[2].start == on("18:50"), "three in a row: beginning one ends the one that still goes on")
check(r1.pending(on("19:00"), from: "2026-12-29").map(\.id) == ["d2", "d1"] && r1.focus(on("19:00"))!.id == "d3", "both earlier ones wait")
var r2 = day(("17:00", "18:00"), ("18:30", "19:30"))
answer(&r2, "d1", .started, "17:00"); answer(&r2, "d2", .started, "18:25")
check(r2.lessons[0].te.isEmpty && r2.lessons[0].proposed == 60, "a pause between two lessons is not charged as teaching")
var r3 = day(("17:00", "18:00"), ("18:30", "19:30"))
answer(&r3, "d1", .extend(120), "18:05"); answer(&r3, "d2", .onTime, "18:40")
check(r3.lessons[0].te == "18:30" && r3.lessons[0].taught == 90 && r3.lessons[1].start == on("18:30"), "the next began on time, so the longer one ended there")

// Never twice
var c1 = day(("17:00", "18:00")); let late = on("21:00")
func approve(_ d: inout Doc, _ n: Int) { let (l, p) = d.approved(d.lessons[0], n)!; d.lessons[0] = l; d.pays += p }
approve(&c1, 90); let c2 = c1; approve(&c1, 90)
check(c1 == c2 && c1.cost(c1.lessons[0]) == 150 && c1.pays.isEmpty, "approving twice is one charge")
c1.pays = [Pay(id: c1.payID(c1.lessons[0]), sid: "p", date: "2026-12-29", amount: 150, ls: ["d1"])]
var c3 = c2; c3.pays = [Pay(id: c3.payID(c3.lessons[0]), sid: "p", date: "2026-12-29", amount: 150, method: "ביט", ls: ["d1"])]
let cm = Doc.merge(c1, c3)
check(cm.pays.count == 1 && cm.due(cm.lessons[0], cm.book(late)) == 0 && cm.book(late).credit.isEmpty, "the same payment marked on both devices is one")
var o1 = day(("17:00", "18:00")); o1.lessons[0].paid = true; o1.lessons[0].amount = "100"; let kept = o1
approve(&o1, 90)
check(o1.pays.map(\.amount) == [100] && o1.due(o1.lessons[0], o1.book(late)) == 50, "paid before, then longer: only the difference is left")
approve(&o1, 90); check(o1.pays.count == 1 && o1.due(o1.lessons[0], o1.book(late)) == 50, "and approving again adds nothing")
var o2 = kept; o2.lessons[0].note = "x"; o2.lessons[0].u = 50
let om = Doc.merge(o1, o2); check(om.lessons[0].paid && om.pays.count == 1 && om.book(late).credit.isEmpty, "an old mark and its payment are the same money")
var o3 = kept; approve(&o3, 60); check(o3.lessons[0].paid && o3.pays.isEmpty && o3.due(o3.lessons[0], o3.book(late)) == 0, "paid and as planned: nothing more to pay")
var st = kept; let sheet = { var l = st.lessons[0]; l.paid = false; l.amount = ""; l.ln = "נגזרות"; return l }()
let (fresh, _) = st.approved(sheet, 60)!; check(fresh.paid && fresh.ln == "נגזרות", "an open sheet does not undo a payment that came meanwhile")

// Many made-up books: every shekel goes to one place, and no lesson takes more than its price
struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
var dice = Dice(s: 7), wrong = 0
for _ in 0..<400 {
    var x = Doc(); x.students = ["p", "q"].map { var s = Student(id: $0, name: $0); s.ph = "\(Int.random(in: 80...150, using: &dice))"; return s }
    x.lessons = (0..<8).map { var l = Lesson(id: "n\($0)", sid: Bool.random(using: &dice) ? "p" : "q", date: Day.add("2026-12-20", Int.random(in: 0...12, using: &dice)), time: "16:00", end: "17:00")
        l.cx = Int.random(in: 0...6, using: &dice) == 0; l.bm = ["", "60", "90", "120"].randomElement(using: &dice)!; return l }
    x.pays = (0..<5).map { Pay(id: "y\($0)", sid: Bool.random(using: &dice) ? "p" : "q", date: "2026-12-2\($0)", amount: Double(Int.random(in: 1...400, using: &dice)), ls: Bool.random(using: &dice) ? ["n\(Int.random(in: 0...7, using: &dice))"] : []) }
    let b = x.book(late), into = x.pays.reduce(0) { $0 + $1.amount }, out = b.got.values.reduce(0, +) + b.credit.values.reduce(0, +)
    if abs(into - out) > 0.01 || x.lessons.contains(where: { (b.got[$0.id] ?? 0) > x.cost($0) + 0.005 }) || Doc.merge(x, x).book(late) != b { wrong += 1 }
}
check(wrong == 0, "four hundred random books add up")

// Prices stay with the lesson
var pr = Doc(); var noa = Student(id: "p", name: "נועה כהן"); noa.ph = "130"; noa.pz = "110"; noa.pph = "050-0000001"
var iti = Student(id: "q", name: "איתי כהן"); iti.ph = "130"; iti.pph = "+972 50 0000001"; pr.students = [noa, iti]
pr.lessons = [Lesson(id: "k1", sid: "p", date: "2026-11-10", time: "17:00", end: "19:00"), Lesson(id: "k2", sid: "p", date: "2026-12-06", time: "17:00", end: "18:00"),
              Lesson(id: "k3", sid: "p", date: "2026-12-16", time: "18:00", end: "19:30", mode: "zoom"), Lesson(id: "k4", sid: "p", date: "2026-12-30", time: "17:00", end: "18:00"),
              Lesson(id: "k5", sid: "p", date: "2027-01-06", time: "17:00", end: "18:00"), Lesson(id: "k6", sid: "q", date: "2026-12-15", time: "16:00", end: "17:00")]
pr.lessons[1].fm = true
let before = pr.lessons.map(pr.cost); pr = pr.stamped()
check(pr.lessons.map(pr.cost) == before && pr.lessons[1].rt == "130|110|100|90", "writing the prices into the lessons changes no sum")
check(pr.stamped() == pr, "and it is done once")
let nine = on("21:00")
func apply(_ d: Doc, _ s: Student, _ from: String?) -> Doc {
    var d = d, s = s; let old = d.student(s.id)!
    s.rf = from ?? "2026-12-29"; s.rp = "\(Money.plain(old.rate("home")))|\(Money.plain(old.rate("zoom")))"
    let a = from.map { d.repriced(s, from: $0, now: nine) } ?? []
    d.students[d.students.firstIndex { $0.id == s.id }!] = s
    for l in a { d.lessons[d.lessons.firstIndex { $0.id == l.id }!] = l }
    return d.stamped()
}
var dear = noa; dear.ph = "150"; dear.pz = "120"
let n1 = apply(pr, dear, "2026-12-29"), n2 = apply(pr, dear, "2027-01-01"), n3 = apply(pr, dear, nil)
check(n1.lessons.map(n1.cost) == [260, 100, 165, 150, 150, 130], "from the next lesson: what was is the same, the rest is dearer")
check(n2.lessons.map(n2.cost) == [260, 100, 165, 130, 150, 130], "from a date: the one before it stays")
check(n3.lessons.map(n3.cost) == before, "only for new lessons: nothing that was set changes")
var n4 = n2; n4.lessons += [Lesson(id: "k7", sid: "p", date: "2026-12-31", time: "10:00", end: "11:00"), Lesson(id: "k8", sid: "p", date: "2027-01-02", time: "10:00", end: "11:00")]
n4 = n4.stamped(); check(n4.cost(n4.lesson("k7")!) == 130 && n4.cost(n4.lesson("k8")!) == 150, "a lesson added before the date gets the old price")
var later = n1; later.set["fh"] = "50"; check(later.stamped().cost(later.lesson("k2")!) == 100, "nor does a new introductory price reach back")
var paidAhead = pr; paidAhead.lessons[4].paid = true; paidAhead.lessons[4].amount = "130"
check(!paidAhead.repriced(dear, from: "2026-12-29", now: nine).contains { $0.id == "k5" }, "a lesson paid ahead stays as it was paid")
var free = pr; free.students[1].ph = ""; free.lessons[5].rt = ""; free = free.stamped(); check(free.lessons[5].rt.isEmpty && free.cost(free.lessons[5]) == 0, "no price yet is not zero for good")

// Discounts
var ds = pr; ds.lessons[5].dc = "20"; ds.lessons[5].dr = "הנחת אחים"
let p1 = ds.price(ds.lessons[5]), p2 = ds.price(ds.lessons[1]), p3 = ds.price(ds.lessons[2])
check(p1.full == 130 && p1.sum == 110 && p1.off == [.init(why: "הנחת אחים", sum: 20)] && ds.cost(ds.lessons[5]) == 110, "a discount with its own reason")
check(p2.full == 130 && p2.sum == 100 && p2.off == [.init(why: "הנחת שיעור ראשון", sum: 30)], "the first lesson")
check(p3.off.isEmpty && p3.full == 165 && !p3.fixed, "none when none was given")
var pair = ds.lessons[1]; pair.dc = "15"; check(ds.price(pair).off.map(\.sum) == [30, 15] && ds.cost(pair) == 85, "two on one lesson")
var gift = ds; gift.lessons[5].dc = "130"; check(gift.status(gift.lessons[5], now: nine) == .paid, "given for free is not a debt")
var hand = ds.lessons[2]; hand.cp = "150"; check(ds.price(hand).fixed && ds.price(hand).sum == 150 && ds.price(hand).off.isEmpty, "a price set by hand is not called a discount")
var hour = ds; hour.lessons[2].bm = "120"; let hs = hour.slip([hour.lessons[2]], now: nine, hour.book(nine)).rows[0]
check(hs.minutes == 120 && hs.to == "20:00" && hs.sum == 220, "the summary follows the charge that was approved")

// The summary
ds.pays = [Pay(id: "w", sid: "p", date: "2026-12-20", amount: 300)]
let db = ds.book(nine), owes = ds.billable("p", now: nine, from: "2026-12-29", db)
check(owes.map(\.id) == ["k2", "k3"], "only what took place and is not covered")
let sl = ds.slip(owes + ds.billable("q", now: nine, from: "2026-12-29", db), now: nine, db)
check(sl.total == 375 && sl.paid == 40 && sl.left == 335, "total, paid and left")
check(sl.title == "נועה ואיתי כהן" && sl.kids.map(\.sum) == [265, 110], "two children in one")
check(Doc.cents(sl.left) == Doc.cents(ds.lessons.reduce(0) { $0 + (ds.status($1, now: nine, db) == .unpaid ? ds.due($1, db) : 0) }), "the same as the debt in the app")
check(ds.siblings(ds.students[0]).isEmpty, "the same phone alone does not make them brothers")
var fa = ds; for x in fa.family(fa.students[1], with: "p") { fa.students[fa.students.firstIndex { $0.id == x.id }!] = x }
check(fa.siblings(fa.students[0]).map(\.id) == ["q"] && fa.siblings(fa.students[1]).map(\.id) == ["p"], "joined once, known from both sides")
var mom = fa.student("q")!; mom.pph = "0521111111"; check(fa.family(mom, with: "p").map(\.pph) == ["0521111111", "0521111111"], "a new phone of the parent reaches both")
for x in fa.family(fa.students[1], with: "") { fa.students[1] = x }; check(fa.siblings(fa.students[0]).isEmpty, "and it can be taken back")
var wt = ds; wt.pays = []; wt.lessons.append(Lesson(id: "k9", sid: "p", date: "2026-12-29", time: "10:00", end: "11:00"))
check(!wt.billable("p", now: nine, from: "2026-12-29", wt.book(nine)).contains { $0.id == "k9" }, "one that waits for approval is not asked for")
wt.lessons[6].bm = "60"; check(wt.billable("p", now: nine, from: "2026-12-29", wt.book(nine)).contains { $0.id == "k9" }, "and once approved it is")
var two = sl; two.kids[0].rows[0].date = "2025-12-30"; check(two.span.contains("30.12.2025") && sl.span.contains("6.12–16.12.2026"), "the year")

// Saved, restored and merged with all of it
ds.bills = [Bill(id: "b1", u: 5, sid: "p", day: "2026-12-29", time: "21:00", way: .whatsapp, to: "אמא", slip: sl)]
let again = try Doc.read(ds.json()); check(again == ds.sorted(), "a backup holds prices, discounts and summaries")
let back2 = Doc.restore(again, over: Doc(), at: 9); check(back2.lessons.map(\.rt) == ds.sorted().lessons.map(\.rt) && back2.bills.first?.slip == sl && back2.lesson("k6")!.dc == "20", "and they return from it")
var bare = ds; for i in bare.lessons.indices { bare.lessons[i].rt = ""; bare.lessons[i].u = 50 }; bare.bills = []
check(Doc.merge(ds, bare).lessons.map(\.rt) == ds.sorted().lessons.map(\.rt) && Doc.merge(bare, ds).bills.count == 1, "the other device does not lose them")
var gone2 = ds; gone2.bills = []; gone2.del["b1"] = 6; check(Doc.merge(ds, gone2).bills.isEmpty, "a summary that was deleted stays deleted")

// A meeting link
check(Lesson.isMeet("https://meet.google.com/abc-defg-hij") && !Lesson.isMeet("https://meet.google.com.evil.io/abc-defg") && !Lesson.isMeet("http://meet.google.com/abc-defg-hij") && !Lesson.isMeet(""), "only a real Meet link")
var phoneDoc = Doc(); phoneDoc.students = [Student(id: "p", name: "נועה")]; phoneDoc.lessons = [Lesson(id: "o", sid: "p", date: "2026-12-29", time: "17:00", end: "18:00", mode: "zoom")]
var padDoc = phoneDoc
phoneDoc.lessons[0].ml = "https://meet.google.com/abc-defg-hij"; phoneDoc.lessons[0].u = 5; padDoc.lessons[0].ts = "17:02"; padDoc.lessons[0].u = 6
let both = Doc.merge(phoneDoc, padDoc)
check(both == Doc.merge(padDoc, phoneDoc) && both.lessons[0].ml == phoneDoc.lessons[0].ml && both.lessons[0].ts == "17:02", "a link and a change made together both stay")
check(try Doc.read(both.json()) == both.sorted() && both.lessons[0].isZoom, "and an online lesson keeps its old name in the file")

phoneDoc.lessons[0].ml = "off"; phoneDoc.lessons[0].u = 9
let taken = Doc.merge(phoneDoc, both)
let reread = try Doc.read(taken.json())
check(taken == Doc.merge(both, phoneDoc) && taken.lessons[0].link.isEmpty && reread.lessons[0].ml == "off", "a meeting that was taken back stays away")
var atHome = both.lessons[0]; atHome.mode = "home"; check(atHome.link.isEmpty, "no meeting for a lesson at home")

// Teaching hours
var hab = Doc(); hab.students = [Student(id: "p", name: "נועה")]
check(hab.suggest("2026-12-29", sid: "", length: 60, now: Day.date("2026-12-27", "10:00")) == nil, "nothing is guessed without history")
hab.lessons = (1...4).flatMap { w -> [Lesson] in let d = Day.add("2026-12-29", -7 * w); return [Lesson(id: "x\(w)", sid: "p", date: d, time: "17:00", end: "18:00"), Lesson(id: "y\(w)", sid: "q", date: d, time: "15:00", end: "16:00")] }
let sun = Day.date("2026-12-27", "10:00")
check(hab.suggest("2026-12-29", sid: "p", length: 60, now: sun)! == (17 * 60, .habit), "the student's usual hour comes first")
check(hab.suggest("2026-12-29", sid: "", length: 60, now: sun)! == (15 * 60, .free), "a free hour inside the usual hours")
check(hab.suggest("2026-12-29", sid: "", length: 60, now: Day.date("2026-12-29", "19:00")) == nil, "nothing late at night")
check(hab.suggest("2026-12-30", sid: "", length: 60, now: sun) == nil, "every weekday is learned by itself")
hab.set["w2"] = "off"; check(hab.window("2026-12-29", today: "2026-12-27") == .off, "a day off wins over what was learned")
hab.set["w2"] = "09:00-12:00"; check(hab.suggest("2026-12-29", sid: "", length: 60, now: sun)!.time == 540, "fixed hours win too")
check(Doc.valid("w1", "16:00-20:00") && !Doc.valid("w1", "20:00-16:00") && Doc.valid("w1", ""), "hours are checked")
var top = Doc(); top.students = ["a", "b", "c", "d"].map { Student(id: $0, name: $0) }; top.students[3].ar = true
func held(_ s: String, _ ago: Int) -> Lesson { Lesson(id: "\(s)\(ago)", sid: s, date: Day.add("2026-12-29", -ago), time: "16:00", end: "17:00") }
top.lessons = [held("a", 40), held("b", 7), held("b", 14), held("b", 21), held("c", 1), held("d", 1), held("d", 2)]
check(top.likely(today: "2026-12-29") == ["b", "c", "a"], "steady first, then recent, and no archive")
// Exams, and a fixed hour that moves
var ex = Exam(id: "e", sid: "p", date: "2026-12-29", time: "09:00", subject: "מתמטיקה")
check(ex.due(Day.date("2026-12-28", "18:00")) && ex.due(Day.date("2026-12-29", "08:00")) && !ex.due(Day.date("2026-12-28", "12:00")) && !ex.due(Day.date("2026-12-29", "09:30")), "good luck from the evening before until it begins")
var kid = Student(id: "p", name: "נועם"); kid.pph = "0500000001"; kid.parent = "רונית"; kid.pg = "f"
let eve = Day.date("2026-12-29", "08:00")
check(ex.wish(kid, now: eve) == "היי רונית, מה נשמע? תמסרי לנועם המון בהצלחה היום במבחן 🏆 ותעדכני אותי איך היה", "through the mother")
kid.pg = ""; kid.parent = "אבא של נועם"
check(ex.wish(kid, now: eve).hasPrefix("היי, מה נשמע? תמסור לנועם"), "through the father, known by the name")
kid.phone = "0500000002"; check(ex.wish(kid, now: eve).hasPrefix("היי נועם, המון בהצלחה היום"), "the student's own phone comes first")
check(ex.howWasIt(kid) == "היי נועם, איך היה המבחן?", "asking how it was")
check(!ex.over(Day.date("2026-12-29", "11:00")) && ex.over(Day.date("2026-12-29", "12:30")) && ex.over(Day.date("2027-01-01", "20:00")) && !ex.over(Day.date("2027-01-02", "08:00")), "asks after the exam, for a few days")
ex.wished = true; check(!ex.due(Day.date("2026-12-29", "08:00")), "and only once")
var xd = Doc(); xd.students = [Student(id: "p", name: "נועה")]; xd.exams = [ex]
check(try Doc.read(xd.json()) == xd.sorted(), "exams are written and read")
var xe = xd; xe.exams = []; xe.del["e"] = 9
check(Doc.merge(xd, xe).exams.isEmpty && Doc.restore(xd, over: xe, at: 20).exams.count == 1, "exams follow deletions, and an undo brings them back")
xd.lessons = (0...3).map { Lesson(id: "f\($0)", sid: "p", date: Day.add("2026-12-29", 7 * $0), time: "17:00", end: "18:00") } + [Lesson(id: "z", sid: "p", date: "2026-12-31", time: "17:00", end: "18:00")]
check(xd.followers(xd.lesson("f1")!, now: Day.date("2026-12-28", "10:00")).map(\.id) == ["f2", "f3"], "only the later ones of the same hour")
check(Day.gap("2026-03-26", "2026-03-28") == 2 && Day.add("2026-12-31", 1) == "2027-01-01", "days across clock change and year")
check(Day.sunday(of: "2026-12-29") == "2026-12-27", "week starts on Sunday")
check(Day.range("16:00", "17:00").contains("16:00–17:00"), "time range")
check(Phone.whatsapp("050-1234567")?.absoluteString == "https://wa.me/972501234567", "whatsapp number")
check(Money.shekel(1234.5) == "₪1,234.5" && Money.plain(82.5) == "82.5" && Money.value("82,5") == 82.5, "money")

print(failed == 0 ? "all passed" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
