import SwiftUI
import UIKit

/// The picture for the parent. It has its own fixed colours and sizes, whatever is chosen in the settings.
struct SlipFace: View {
    let s: Slip
    /// On paper every page holds only some of the lessons
    var kids: [Slip.Kid]? = nil
    var first = true, last = true, page = "", width: CGFloat = 390
    private let dark = Color(rgb: 0x1B1D45), soft = Color(rgb: 0x3F4270), line = Color(rgb: 0xECEDF7)
    private func f(_ z: CGFloat, _ w: Font.Weight = .medium) -> Font { .he(z / Face.scale, w) }

    var body: some View {
        VStack(spacing: 10) {
            if first { top } else { Color.clear.frame(height: 6) }
            ForEach(kids ?? s.kids) { k in card(k) }
            if last { sum }
            if !page.isEmpty { He(page).font(f(13)).opacity(0.85).padding(.top, 2) }
        }
        .padding(.horizontal, 14).padding(.bottom, 16).frame(width: width).foregroundStyle(.white).clipped()
        .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")).environment(\.colorScheme, .light)
    }
    static let sky = LinearGradient(stops: [.init(color: Color(rgb: 0x1494FF), location: 0), .init(color: Color(rgb: 0x2B3FE0), location: 0.34), .init(color: Color(rgb: 0x3A1E9E), location: 1)], startPoint: .top, endPoint: .bottom)

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) { Image("Logo").resizable().scaledToFit().frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 9)); He("סיכום שיעורים").font(f(16, .bold)) }
            He(s.title).font(f(33, .black)).lineLimit(2).minimumScaleFactor(0.6).padding(.top, 8)
            HStack(spacing: 7) { He(count(s.rows.count)); Circle().frame(width: 4, height: 4).opacity(0.55); He(s.span) }.font(f(16)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.top, 22).padding(.bottom, 8)
        .background(alignment: .topTrailing) {
            // By padding and not by offset, so that the side is the same in every direction of writing
            ZStack(alignment: .topTrailing) {
                Image("cloud-1").resizable().scaledToFit().frame(width: 127).padding(.trailing, -46).padding(.top, -12)
                Image("sun").resizable().scaledToFit().frame(width: 56).padding(.trailing, 58).padding(.top, 12)
                Image("cloud-3").resizable().scaledToFit().frame(width: 59).padding(.trailing, 83).padding(.top, 41)
            }
        }
    }
    private func count(_ n: Int) -> String { n == 1 ? "שיעור אחד" : "\(n) שיעורים" }

    private func card(_ k: Slip.Kid) -> some View {
        VStack(spacing: 0) {
            if s.kids.count > 1 {
                let whole = s.kids.first { $0.id == k.id } ?? k
                HStack(spacing: 9) {
                    Clay(letter: String(k.name.prefix(1)), tone: Int(k.tone) ?? 0, size: 32)
                    He(k.name).font(f(19, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    He(count(whole.rows.count)).font(f(14)).foregroundStyle(soft).lineLimit(1)
                    Spacer(minLength: 4)
                    He(Money.shekel(whole.sum)).font(f(19, .black)).foregroundStyle(Color(rgb: 0x3A2BC4))
                }.padding(.vertical, 11)
                line.frame(height: 1.5)
            }
            ForEach(Array(k.rows.enumerated()), id: \.element.id) { i, r in
                if i > 0 { line.frame(height: 1.5) }
                row(r)
            }
        }.padding(.horizontal, 14).foregroundStyle(dark).background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    private func row(_ r: Slip.Row) -> some View {
        HStack(spacing: 12) {
            Image(r.zoom ? "ZoomS" : "HomeS").resizable().scaledToFit().frame(width: 36, height: 36).frame(width: 50, height: 50)
                .background(Color(rgb: r.zoom ? 0xE4E0FF : 0xFFE9D6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                He(Day.full(r.date)).font(f(17, .bold))
                HStack(spacing: 7) { He(Day.range(r.from, r.to)); Circle().frame(width: 4, height: 4).opacity(0.5); He(r.zoom ? "אונליין" : "בבית") }.font(f(15))
                He(r.fixed ? "\(Day.long(r.minutes)) · מחיר קבוע" : "\(Day.long(r.minutes)) × \(Money.shekel(r.rate)) לשעה").font(f(15.5)).foregroundStyle(soft)
                ForEach(Array(r.off.enumerated()), id: \.offset) { _, o in
                    HStack(spacing: 5) { Image("LessonDiscount").resizable().scaledToFit().frame(width: 22, height: 22); He("\(o.why) · \(Money.shekel(o.sum))").font(f(14, .bold)).lineLimit(2).fixedSize(horizontal: o.why.count < 22, vertical: true) }
                        .foregroundStyle(Color(rgb: 0x075E55)).padding(.leading, 9).padding(.trailing, 10).padding(.vertical, 2)
                        .background(Color(rgb: 0xD5F8F0), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).padding(.top, 3)
                }
            }.lineLimit(1).layoutPriority(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                if !r.off.isEmpty { He(Money.shekel(r.full)).font(f(15)).strikethrough().foregroundStyle(Color(rgb: 0x686B8E)) }
                He(Money.shekel(r.sum)).font(f(21, .black))
            }.fixedSize()
        }.padding(.vertical, width > 400 ? 8 : 12)
    }
    private var sum: some View {
        VStack(spacing: 10) {
            if s.paid > 0 {
                VStack(spacing: 0) {
                    HStack { He("סך עלות השיעורים").font(f(17)); Spacer(); He(Money.shekel(s.total)).font(f(19, .black)) }.padding(.vertical, 9)
                    line.frame(height: 1.5)
                    HStack { He("שולם עד כה").font(f(17)); Spacer(); He(Money.shekel(s.paid)).font(f(19, .black)).foregroundStyle(Color(rgb: 0x0B7F73)) }.padding(.vertical, 9)
                }.padding(.horizontal, 16).padding(.vertical, 3).foregroundStyle(dark).background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            HStack(spacing: 12) {
                Image("WalletS").resizable().scaledToFit().frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 1) {
                    He(s.paid > 0 ? "יתרה לתשלום" : "סה״כ לתשלום").font(f(17, .bold))
                    He(hours).font(f(14))
                }.lineLimit(1)
                Spacer(minLength: 4)
                He(Money.shekel(s.left)).font(f(s.left >= 10_000 ? 28 : 36, .black)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(Color(rgb: 0x0B2C45)).padding(.horizontal, 16).padding(.vertical, 12)
            .background(LinearGradient(colors: [Color(rgb: 0x8BF0DF), Color(rgb: 0x22DCC6)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            VStack(spacing: 0) { He("תודה רבה, איתמר").font(f(15)); He("נכון לתאריך \(Day.short(s.day)).\(String(s.day.prefix(4)))").font(f(14)).opacity(0.88) }.padding(.top, 3)
        }
    }
    private var hours: String {
        let m = s.minutes
        return m % 30 == 0 && m > 120 ? "\(Money.plain(Double(m) / 60)) שעות לימוד" : Day.span(m) + " של לימוד"
    }
}

@MainActor enum SlipMaker {
    static func image(_ s: Slip) -> UIImage? {
        let r = ImageRenderer(content: SlipFace(s: s).background(SlipFace.sky))
        r.scale = s.rows.count > 25 ? 2 : 3; r.isOpaque = true
        return r.uiImage
    }
    /// From here on a picture becomes hard to read on a phone
    static func long(_ s: Slip) -> Bool { s.rows.count > 8 }

    struct Page { var kids: [Slip.Kid] = [], last = false }
    /// Fills page after page by the height of what is on it, and keeps the total whole
    static func pages(_ s: Slip) -> [Page] {
        let room: CGFloat = 792 - 40, end: CGFloat = 165 + (s.paid > 0 ? 100 : 0)
        var out = [Page()], y: CGFloat = 152
        func turn() { out.append(Page()); y = 16 }
        for k in s.kids {
            var open = false
            for r in k.rows {
                let h = 90 + 29 * CGFloat(r.off.count), head: CGFloat = open ? 0 : s.kids.count > 1 ? 66 : 10
                if y + h + head > room { turn(); open = false }
                if !open { var e = k; e.rows = []; out[out.count - 1].kids.append(e); y += s.kids.count > 1 ? 66 : 10; open = true }
                let p = out.count - 1
                out[p].kids[out[p].kids.count - 1].rows.append(r); y += h
            }
        }
        if y + end > room { turn() }
        out[out.count - 1].last = true
        return out
    }
    static func sheet(_ s: Slip, _ p: [Page], _ i: Int) -> some View {
        SlipFace(s: s, kids: p[i].kids, first: i == 0, last: p[i].last, page: p.count > 1 ? "עמוד \(i + 1) מתוך \(p.count)" : "", width: 560)
            .frame(width: 560, height: 792, alignment: .top).background(SlipFace.sky)
    }
    static func pdf(_ s: Slip) -> URL? {
        let all = pages(s), box = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let name = "סיכום שיעורים \(s.title) \(s.day)".components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".pdf")
        let data = UIGraphicsPDFRenderer(bounds: box).pdfData { c in
            for i in all.indices {
                let r = ImageRenderer(content: sheet(s, all, i)); r.scale = 3; r.isOpaque = true
                c.beginPage(); r.uiImage?.draw(in: box)
            }
        }
        do { try data.write(to: u, options: .atomic); return u } catch { return nil }
    }
}

/// Who owes what, as one picture that is ready to be pasted in WhatsApp
struct SlipSheet: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @Environment(\.dismiss) private var dismiss
    let s: Student
    @State private var with: Set<String> = []
    @State private var month = ""
    @State private var out: Set<String> = []
    @State private var picking = false
    @State private var picture: UIImage?
    @State private var busy = false

    private func open(_ id: String) -> [Lesson] { store.doc.billable(id, now: store.now, from: Store.since, store.book) }
    private var all: [Lesson] { ([s.id] + store.doc.students.map(\.id).filter { with.contains($0) }).flatMap(open) }
    private var shown: [Lesson] { all.filter { month.isEmpty || $0.date.hasPrefix(month) } }
    private var chosen: [Lesson] { shown.filter { !out.contains($0.id) } }
    private var slip: Slip { store.doc.slip(chosen, now: store.now, store.book) }

    var body: some View {
        let x = slip, months = Array(Set(all.map { String($0.date.prefix(7)) })).sorted(by: >)
        ScrollView {
            VStack(spacing: 10) {
                if months.count > 1 {
                    ScrollView(.horizontal) { HStack(spacing: 7) {
                        Chip(text: "הכול", on: month.isEmpty) { pick("") }
                        ForEach(months, id: \.self) { m in Chip(text: name(m), on: month == m) { pick(m) } }
                    } }.scrollIndicators(.hidden)
                }
                choice(x)
                family
                waiting
                if SlipMaker.long(x) { advice(x) }
                preview(x)
            }.padding(.horizontal, 20).padding(.bottom, 16)
        }
        .modifier(Pinned(title: "סיכום להורה", sub: s.name, close: { dismiss() }) { buttons(x) })
        .onAppear { draw(x) }.onChange(of: x) { _, n in draw(n) }
        .sheet(isPresented: $picking) { picker.environmentObject(store) }
    }
    private func pick(_ m: String) { withAnimation(.snappy) { month = m } }
    private func name(_ m: String) -> String {
        let n = Day.months[(Int(m.suffix(2)) ?? 1) - 1]
        return Day.gap(m + "-01", store.today) < 330 ? n : n + " " + m.prefix(4)
    }
    private func draw(_ x: Slip) { picture = x.rows.isEmpty ? nil : SlipMaker.image(x) }

    private func choice(_ x: Slip) -> some View {
        let rest = Doc.cents(all.reduce(0) { $0 + store.due($1) } - x.left)
        return Button { picking = true } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    He(x.rows.count == 1 ? "שיעור אחד בסיכום" : "\(x.rows.count) שיעורים בסיכום").font(.he(16, .bold)).foregroundStyle(Ink.text)
                    if rest > 0.005 { He("נותרו \(Money.shekel(rest)) מחוץ לסיכום הנוכחי").font(.he(14, .medium)).foregroundStyle(Ink.orange) }
                }
                Spacer(); He("בחירה").font(.he(15, .bold)).foregroundStyle(Ink.accent)
            }.padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 48).panel(radius: 16).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
    /// Brothers and sisters are found by the parent's phone. Anyone else who owes can be added by hand.
    @ViewBuilder private var family: some View {
        let kin = store.doc.siblings(s), ids = Set(kin.map(\.id))
        ForEach(store.doc.students.filter { (ids.contains($0.id) || with.contains($0.id)) && !open($0.id).isEmpty }) { k in
            Toggle(isOn: Binding(get: { with.contains(k.id) }, set: { v in withAnimation(.snappy) { if v { with.insert(k.id) } else { with.remove(k.id) } } })) {
                He("גם \(k.name)" + (ids.contains(k.id) ? ", אותו הורה" : "")).font(.he(16, .bold))
            }.tint(Ink.green).padding(.horizontal, 14).frame(minHeight: 48).panel(radius: 16)
        }
    }
    @ViewBuilder private var waiting: some View {
        let ids = with.union([s.id]), a = store.pending.filter { ids.contains($0.sid) }
        if let l = a.first {
            Button { ui.sheet = .wrap(l.id) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        He(a.count == 1 ? "שיעור אחד ממתין לאישור ולא נכלל" : "\(a.count) שיעורים ממתינים לאישור ולא נכללים").font(.he(15, .bold)).foregroundStyle(Ink.text)
                        He(a.prefix(4).map { Day.short($0.date) }.joined(separator: ", ")).font(.he(14)).foregroundStyle(Ink.mute)
                    }
                    Spacer(); He("לאישור").font(.he(15, .bold)).foregroundStyle(Ink.orange)
                }.padding(.horizontal, 14).padding(.vertical, 8).panel(Ink.orange, radius: 16).contentShape(Rectangle())
            }.buttonStyle(PressStyle())
        }
    }
    private func advice(_ x: Slip) -> some View {
        HStack {
            He("יש כאן \(x.rows.count) שיעורים. ב־PDF יהיה קל יותר לקרוא").font(.he(15, .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button { pdf(x) } label: { He("שליחת PDF").font(.he(15, .bold)).padding(.horizontal, 13).frame(minHeight: 44).modifier(TealPill(radius: 14)) }.buttonStyle(PressStyle())
        }.padding(.horizontal, 14).padding(.vertical, 6).panel(Ink.green, radius: 16)
    }
    @ViewBuilder private func preview(_ x: Slip) -> some View {
        if x.rows.isEmpty { Empty(icon: "photo", title: "אין מה לסכם", text: all.isEmpty ? "אין שיעורים מאושרים שממתינים לתשלום" : "לא נבחר אף שיעור") }
        else if let picture {
            Image(uiImage: picture).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).frame(maxWidth: 390).padding(.top, 4)
                .accessibilityLabel("סיכום של \(x.title), \(Money.shekel(x.left))")
        }
    }

    // MARK: Sending

    /// The parent, and the student himself only when there is no other number
    private var target: (who: String, phone: String, url: URL)? {
        if let u = Phone.whatsapp(s.pph) { return ((s.parentName.isEmpty ? (s.parentIs == "f" ? "אמא" : s.parentIs == "m" ? "אבא" : "ההורה") : s.parentName) + " של " + s.name, s.pph, u) }
        if let u = Phone.whatsapp(s.phone) { return (s.name, s.phone, u) }
        return nil
    }
    private func buttons(_ x: Slip) -> some View {
        VStack(spacing: 8) {
            if let t = target {
                HStack(spacing: 4) { He("הצ׳אט שייפתח: \(t.who)").font(.he(15, .bold)); Text(verbatim: t.phone).font(.he(14)).environment(\.layoutDirection, .leftToRight) }.foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.7)
                if Phone.whatsapp(s.pph) == nil { He("לא שמור מספר של הורה, ולכן זה הצ׳אט של התלמיד").font(.he(14, .medium)).foregroundStyle(Ink.orange) }
                Button { copy(x, .whatsapp, t.who); UIApplication.shared.open(t.url) } label: { HStack(spacing: 9) { Glyph(name: "whatsapp", size: 19); He("העתק ופתח בוואטסאפ") }.font(.he(18, .black)).foregroundStyle(Color(rgb: 0x07353A)).frame(maxWidth: .infinity, minHeight: 54).background(LinearGradient(colors: [Color(rgb: 0x2BE3CE), Color(rgb: 0x12B8A6)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18, style: .continuous)) }.buttonStyle(PressStyle(quiet: true))
            } else { Button { ui.sheet = .student(s.id) } label: { He("אין מספר טלפון. הוספה").font(.he(15, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44) }.buttonStyle(PressStyle()) }
            HStack(spacing: 9) {
                Button { copy(x, .copied, ""); store.say("הועתק, אפשר להדביק") } label: { small("העתק בלבד", "doc.on.doc") }.buttonStyle(PressStyle(quiet: true))
                Menu { Button("שיתוף או שמירת התמונה") { share(x) }; Button("קובץ PDF") { pdf(x) }; if !store.bills(s.id).isEmpty { Button("סיכומים קודמים") { ui.sheet = .bills(s.id) } }; add } label: { small("שתף או PDF", "square.and.arrow.up") }
            }
        }.disabled(x.rows.isEmpty).opacity(x.rows.isEmpty ? 0.45 : 1)
    }
    @ViewBuilder private var add: some View {
        let kin = Set(store.doc.siblings(s).map(\.id)), a = store.doc.students.filter { $0.id != s.id && !kin.contains($0.id) && !with.contains($0.id) && !open($0.id).isEmpty }
        if !a.isEmpty { Menu("צירוף אח או אחות") { ForEach(a) { k in Button(k.name) { withAnimation(.snappy) { _ = with.insert(k.id) } } } } }
    }
    private func small(_ t: String, _ i: String) -> some View {
        HStack(spacing: 7) { Image(systemName: i).font(.system(size: 14, weight: .semibold)); He(t) }.font(.he(15, .bold)).foregroundStyle(Ink.text).frame(maxWidth: .infinity, minHeight: 46).background(Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
    private func copy(_ x: Slip, _ way: Bill.Way, _ to: String) {
        guard let p = SlipMaker.image(x) else { store.fail("התמונה לא נוצרה"); return }
        UIPasteboard.general.image = p
        Buzz.shared.play(.placed)
        store.sent(x, s.id, way, to: to)
    }
    private func share(_ x: Slip) { if let p = SlipMaker.image(x) { FilePicker.share([p]) { store.sent(x, s.id, .shared, to: "") } } }
    private func pdf(_ x: Slip) { if let u = SlipMaker.pdf(x) { FilePicker.share([u]) { store.sent(x, s.id, .pdf, to: "") } } else { store.fail("הקובץ לא נוצר") } }

    private var picker: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(shown) { l in
                    let on = !out.contains(l.id)
                    Button { Buzz.shared.play(.tick); if on { out.insert(l.id) } else { out.remove(l.id) } } label: {
                        HStack(spacing: 11) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 25)).foregroundStyle(on ? Ink.green : Ink.mute)
                            PlaceArt(zoom: l.isZoom, size: 32, meet: false)
                            VStack(alignment: .leading, spacing: 0) { He(Day.full(l.date)).font(.he(16, .bold)); He((with.isEmpty ? "" : store.name(l) + " · ") + Day.long(l.billed)).font(.he(14)).foregroundStyle(Ink.mute) }
                            Spacer(); He(Money.shekel(store.due(l))).font(.he(17, .bold))
                        }.foregroundStyle(Ink.text).padding(.vertical, 10).contentShape(Rectangle())
                    }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
                    Rectangle().fill(Ink.line).frame(height: 1)
                }
            }.padding(.horizontal, 20)
        }
        .modifier(Pinned(title: "אילו שיעורים?", sub: month.isEmpty ? "" : name(month), close: { picking = false }) {
            Big("סיום · \(Money.shekel(Doc.cents(chosen.reduce(0) { $0 + store.due($1) })))", quiet: true) { picking = false }
        }).background(Ink.bg).environment(\.layoutDirection, .rightToLeft)
    }
}

/// What already went out, to whom and how much
struct BillList: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let s: Student
    @State private var open: Bill?
    var body: some View {
        let a = store.bills(s.id)
        ScrollView {
            LazyVStack(spacing: 11) {
                if a.isEmpty { Empty(icon: "photo.stack", title: "עוד לא נשלחו סיכומים", text: "כל סיכום שתעתיק או תשתף יופיע כאן") }
                ForEach(a) { b in
                    Button { open = b } label: {
                        HStack(spacing: 12) {
                            Image("WalletS").resizable().scaledToFit().frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 1) {
                                He("\(Day.short(b.day)).\(String(b.day.prefix(4))), \(b.time)").font(.he(17, .bold))
                                He((b.slip.kids.count > 1 ? b.slip.title + " · " : "") + b.slip.span).font(.he(14)).foregroundStyle(Ink.mute).lineLimit(1)
                                He(store.settled(b) ? "מאז שולם" : how(b)).font(.he(14, .bold)).foregroundStyle(store.settled(b) ? Ink.green : Ink.accent)
                            }
                            Spacer(minLength: 4); He(Money.shekel(b.slip.left)).font(.he(21, .black))
                        }.foregroundStyle(Ink.text).padding(14).panel(radius: 20).contentShape(Rectangle())
                    }.buttonStyle(PressStyle())
                }
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }
        .modifier(Pinned(title: "סיכומים קודמים", sub: s.name, close: { dismiss() }) { EmptyView() })
        .sheet(item: $open) { b in Old(b: b).environmentObject(store) }
    }
    /// The app knows that the chat was opened, not that he pressed send there
    private func how(_ b: Bill) -> String {
        switch b.way { case .whatsapp: "הצ׳אט נפתח: \(b.to)"; case .copied: "הועתק"; case .shared: "שותף כתמונה"; case .pdf: "שותף כ־PDF" }
    }
    private struct Old: View {
        @EnvironmentObject var store: Store
        @Environment(\.dismiss) private var dismiss
        let b: Bill
        @State private var p: UIImage?
        var body: some View {
            ScrollView { if let p { Image(uiImage: p).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).frame(maxWidth: 390).padding(.horizontal, 20) }
                Button("מחיקה מההיסטוריה", role: .destructive) { dismiss(); withAnimation(.snappy) { store.removeBill(b.id) } }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 48)
            }
                .modifier(Pinned(title: "כפי שנשלח", sub: "\(Day.short(b.day)).\(String(b.day.prefix(4)))", close: { dismiss() }) { Big("שיתוף", icon: "square.and.arrow.up") { if let p { FilePicker.share([p]) {} } } })
                .background(Ink.bg).foregroundStyle(Ink.text).environment(\.layoutDirection, .rightToLeft).onAppear { p = SlipMaker.image(b.slip) }
        }
    }
}

/// A new price never changes what already was. From when does it count for what is still ahead?
struct RateSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let old: Student, new: Student, done: (String?) -> Void
    @State private var way = 0
    @State private var day = Date()
    var body: some View {
        let next = store.ordered.first { $0.sid == old.id && !$0.cx && $0.start > store.now }, owed = store.owed(old.id)
        ScrollView {
            VStack(spacing: 10) {
                Card { VStack(spacing: 10) { change("home", "בבית", "HomeS"); change("zoom", "אונליין", "ZoomS") } }
                option(0, "מהשיעור הבא", next.map { "\(Day.full($0.date)), וכל מה שאחריו" } ?? "אין כרגע שיעור שנקבע")
                option(1, "מתאריך מסוים", "השיעורים שלפניו נשארים במחיר הקודם")
                if way == 1 { HStack { He("מתאריך").font(.he(16, .bold)); Spacer(); DatePicker("מתאריך", selection: $day, in: store.now..., displayedComponents: .date).labelsHidden() }.padding(.horizontal, 14).frame(minHeight: 52).panel(radius: 16) }
                option(2, "רק לשיעורים חדשים", "גם מה שכבר נקבע נשאר במחיר הקודם")
                He(owed > 0 ? "החוב הקיים, \(Money.shekel(owed)), לא משתנה." : "שיעורים שכבר היו לא משתנים.").font(.he(15, .medium)).frame(maxWidth: .infinity, alignment: .leading).padding(14).panel(Ink.green, radius: 16).padding(.top, 6)
            }.padding(.horizontal, 20).padding(.bottom, 16)
        }
        .modifier(Pinned(title: "ממתי המחיר החדש?", sub: new.name, close: { dismiss() }) { Big("עדכון המחיר", icon: "checkmark", quiet: true) { done(way == 0 ? store.today : way == 1 ? Day.key(day) : nil) } })
        .background(Ink.bg).foregroundStyle(Ink.text).tint(Ink.accent).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL"))
    }
    @ViewBuilder private func change(_ m: String, _ t: String, _ art: String) -> some View {
        let a = old.rate(m), b = new.rate(m)
        if a != b { HStack(spacing: 10) { Image(art).resizable().scaledToFit().frame(width: 36, height: 36); He(t).font(.he(17, .bold)); Spacer(); He(Money.shekel(a)).font(.he(18)).foregroundStyle(Ink.mute); Image(systemName: "arrow.forward").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.mute); He(Money.shekel(b)).font(.he(24, .black)) } }
    }
    private func option(_ n: Int, _ t: String, _ u: String) -> some View {
        let on = way == n
        return Button { Buzz.shared.play(.tick); withAnimation(.snappy) { way = n } } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 24)).foregroundStyle(on ? Ink.green : Ink.mute)
                VStack(alignment: .leading, spacing: 1) { He(t).font(.he(17, .bold)); He(u).font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 0)
            }.padding(14).panel(on ? Ink.accent : nil, radius: 18).contentShape(Rectangle())
        }.buttonStyle(PressStyle(quiet: true)).accessibilityAddTraits(on ? .isSelected : [])
    }
}
