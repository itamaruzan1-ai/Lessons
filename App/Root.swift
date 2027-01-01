import SwiftUI

enum Tab: Int, CaseIterable {
    case home, cal, pay, stu
    var title: String { ["בית", "לוח", "תשלומים", "תלמידים"][rawValue] }
    var icon: String { ["house.fill", "calendar", "shekelsign.circle.fill", "person.2.fill"][rawValue] }
}
enum Sheet: Identifiable, Hashable {
    case lesson(String), new(String), newPaid, repeatLesson(String), pay(String), settle(String), payment(String), fixPay(String), wrap(String), slip(String), bills(String), student(String), newStudent(String), stats(String), exam(String), editExam(String), settings, backup
    var id: Self { self }
}
@MainActor final class UI: ObservableObject {
    @Published var tab = Tab.home { willSet { forward = newValue.rawValue > tab.rawValue } }
    private(set) var forward = true
    func go(_ t: Tab) { withAnimation(.spring(duration: 0.38, bounce: 0.14)) { tab = t } }
    @Published var sheet: Sheet?
    /// The settings open straight at this page
    var page: SettingsView.Page?
    @Published var day = Day.today()
    @Published var month = Day.today()

    /// The one button that adds, according to the open screen
    func add(_ store: Store) {
        Buzz.shared.play(.placed)
        if tab == .stu || store.doc.students.isEmpty { sheet = .newStudent("") }
        else { sheet = tab == .pay ? .newPaid : .new(tab == .cal ? day : store.today) }
    }
    var addTitle: String { tab == .stu ? "תלמיד חדש" : tab == .pay ? "תשלום חדש" : "שיעור חדש" }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @StateObject var ui = UI()
    @AppStorage("theme") private var theme = "dark"
    @AppStorage("fs") private var fs = 1.0
    @AppStorage("welcomed") private var welcomed = false
    @State private var found: Doc?
    /// The pages that were already built
    @State private var made: Set<Tab> = []
    @State private var hourNow = Calendar.current.component(.hour, from: Date())
    private let beat = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    private var scheme: ColorScheme? {
        theme == "light" ? .light : theme == "auto" ? ((6..<18).contains(hourNow) ? .light : .dark) : .dark
    }
    init(ui: UI? = nil) { if let ui { _ui = StateObject(wrappedValue: ui) } }

    var body: some View {
        Face.scale = fs
        return GeometryReader { geo in
            let wide = geo.size.width >= 740
            ZStack(alignment: .bottom) {
                Ink.bg.ignoresSafeArea()
                RadialGradient(colors: [Color(rgb: 0x4A35FF).opacity(0.24), .clear], center: .topLeading, startRadius: 0, endRadius: 460).ignoresSafeArea()
                RadialGradient(colors: [Color(rgb: 0x12CDB6).opacity(0.1), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 420).ignoresSafeArea()
                if wide {
                    HStack(spacing: 0) { Rail(); page(true) }
                } else {
                    page(false)
                    TabBar()
                }
            }
            .overlay(alignment: .bottom) { ToastLine(bottom: wide ? 30 : 108) }
            .overlay { if let l = store.celebrate { Celebration(text: "שולם!", sub: l.name + (l.amount > 0 ? " · " + Money.shekel(l.amount) : "")).transition(.opacity).onTapGesture { withAnimation { store.celebrate = nil } } } }
        }
        .id(fs)
        .foregroundStyle(Ink.text).tint(Ink.accent)
        .environmentObject(ui)
        .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL"))
        .preferredColorScheme(scheme)
        .sheet(item: $ui.sheet) { s in
            SheetHost(sheet: s).environmentObject(ui).environmentObject(store).environmentObject(PeerSync.shared)
                .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")).preferredColorScheme(scheme)
        }
        .task(id: edge) { await wait(for: edge) }
        .onReceive(beat) { t in store.now = t; hourNow = Calendar.current.component(.hour, from: t) }
        .onChange(of: store.openLesson, initial: true) { _, id in
            guard let id else { return }
            store.openLesson = nil
            // One that has just ended opens at its summary
            if let l = store.doc.lesson(id) { ui.sheet = l.date == store.today && !l.te.isEmpty && l.bm.isEmpty ? .wrap(id) : .lesson(id) }
        }
        .restoreDialog($found) { d, replace in store.restore(d, replace) }
        .onOpenURL { u in
            // A backup file opened from Files or from a share menu
            if u.isFileURL {
                guard let d = try? Backup.read(u) else { store.fail("לא הצלחתי לקרוא את הקובץ"); return }
                ui.sheet = nil
                if store.doc.students.isEmpty && store.doc.lessons.isEmpty {
                    store.restore(d, false); welcomed = true
                    Task { _ = await Reminders.shared.ask(); await store.settle() }
                } else { found = d }
                return
            }
            guard u.scheme == "uzanlessons" else { return }
            if u.host == "lesson", store.doc.lesson(u.lastPathComponent) != nil { ui.sheet = .lesson(u.lastPathComponent) }
            // From the lock screen. The system lets a link there open only this app, and it goes on from here.
            else if u.host == "join", let x = store.doc.lesson(u.lastPathComponent), let to = URL(string: x.link), !x.link.isEmpty { UIApplication.shared.open(to) }
            else if u.host == "chat", let x = store.doc.lesson(u.lastPathComponent) {
                // Only a parent's number: the card at home says so before anything opens
                if let s = store.doc.student(x.sid), let to = Phone.whatsapp(s.phone) { UIApplication.shared.open(to) } else { ui.sheet = .lesson(x.id) }
            }
            else if u.host == "day", Day.isDay(u.lastPathComponent) { ui.sheet = nil; ui.day = u.lastPathComponent; ui.month = ui.day; ui.tab = .cal }
            else if u.host == "pay" { ui.tab = .pay } else { ui.tab = .home }
        }
        .alert("שים לב", isPresented: Binding(get: { store.loadProblem != nil }, set: { if !$0 { store.loadProblem = nil } })) { Button("הבנתי") {} } message: { He(store.loadProblem ?? "") }
        .fullScreenCover(isPresented: Binding(get: { !welcomed && !Store.demo }, set: { if !$0 { welcomed = true } })) {
            Welcome { welcomed = true }.environmentObject(store).environment(\.layoutDirection, .rightToLeft).preferredColorScheme(scheme)
        }
    }

    /// The next moment today in which a lesson begins or ends, or is ten minutes away
    private var edge: Date? {
        store.doc.lessons.filter { $0.date == store.today && !$0.cx }.flatMap { [$0.start.addingTimeInterval(-600), $0.start, $0.finish] }.filter { $0 > store.now }.min()
    }
    /// Turns the page over exactly on time
    private func wait(for e: Date?) async {
        guard let e, !Store.demo else { return }
        try? await Task.sleep(nanoseconds: UInt64(max(0, e.timeIntervalSinceNow) * 1_000_000_000))
        // After a sleep in the background it is no longer the moment
        guard !Task.isCancelled, abs(e.timeIntervalSinceNow) < 2 else { return }
        let soon = store.doc.lessons.contains { $0.date == store.today && !$0.cx && abs($0.start.timeIntervalSince(e) - 600) < 1 }
        withAnimation(.snappy) { store.now = max(Date(), e) }
        // Together with the ring that turns orange
        if soon { Buzz.shared.play(.soon) }
    }

    /// The pages stay alive once they were opened. A page that is taken away and built again leaves a few empty frames in between,
    /// and now one simply fades over the other, and is found again where it was scrolled to.
    private func page(_ wide: Bool) -> some View {
        ZStack {
            ForEach(Tab.allCases, id: \.self) { t in
                let on = t == ui.tab
                if on || made.contains(t) {
                    screen(t, wide).environment(\.asleep, !on)
                        .opacity(on ? 1 : 0).offset(x: on ? 0 : t.rawValue > ui.tab.rawValue ? -26 : 26)
                        .allowsHitTesting(on).accessibilityHidden(!on).zIndex(on ? 1 : 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: ui.tab, initial: true) { old, new in made.formUnion([old, new]) }
        .task {
            // The others are prepared quietly, one at a time, so that the first tap does not wait for them either
            guard !Store.demo else { return }
            for t in Tab.allCases where !made.contains(t) {
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard !Task.isCancelled else { return }
                made.insert(t)
            }
        }
    }
    @ViewBuilder private func screen(_ t: Tab, _ wide: Bool) -> some View {
        switch t {
        case .home: HomeView(wide: wide)
        case .cal: CalendarView(wide: wide)
        case .pay: PaymentsView(wide: wide)
        case .stu: StudentsView(wide: wide)
        }
    }
}

private struct Asleep: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// A page that is not on the screen now: nothing in it has to move
    var asleep: Bool { get { self[Asleep.self] } set { self[Asleep.self] = newValue } }
}

/// The picture of a tab jumps only when that tab is opened, and not when it is left
struct TabIcon: View {
    let t: Tab, size: CGFloat, on: Bool
    @State private var hops = 0
    var body: some View {
        Image(systemName: t.icon).font(.system(size: size, weight: .medium)).symbolEffect(.bounce, value: hops)
            .onChange(of: on) { _, now in if now { hops += 1 } }
    }
}

/// The floating bar from the site, including dragging between the tabs
struct TabBar: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @State private var drag: CGFloat?
    // Laid out left to right with the order reversed, so that touch positions are plain screen positions.
    // The middle place belongs to the plus.
    private let order: [Tab?] = [.stu, .pay, nil, .cal, .home]
    var body: some View {
        GeometryReader { g in
            let w = (g.size.width - 8) / 5
            let here = CGFloat(order.firstIndex(of: ui.tab) ?? 4)
            ZStack(alignment: .leading) {
                // A drop of glass around the open tab
                RoundedRectangle(cornerRadius: 23, style: .continuous).fill(LinearGradient(colors: [Ink.accent.opacity(0.42), Ink.accent.opacity(0.18)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.06), Ink.accent.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2))
                    .shadow(color: Ink.accent.opacity(0.35), radius: 8, y: 2)
                    .frame(width: w).offset(x: 4 + (drag ?? here) * w).padding(.vertical, 4)
                HStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { i in
                        if let t = order[i] {
                            VStack(spacing: 3) {
                                TabIcon(t: t, size: 20, on: ui.tab == t).frame(height: 24)
                                    .overlay(alignment: .topTrailing) { if t == .pay { Badge(n: store.unpaid.count).offset(x: 14, y: -6) } }
                                He(t.title).font(.he(12, ui.tab == t ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                            }.foregroundStyle(ui.tab == t ? Ink.accent : Ink.mute).frame(width: w, height: 62).contentShape(Rectangle())
                                .accessibilityElement(children: .combine).accessibilityAddTraits(ui.tab == t ? [.isButton, .isSelected] : .isButton)
                                .accessibilityAction { pick(t) }
                        } else { Color.clear.frame(width: w, height: 62) }
                    }
                }.padding(.horizontal, 4)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard drag != nil || abs(v.translation.width) > 8 else { return }
                let x = max(0, min(4, (v.location.x - 4) / w - 0.5))
                withAnimation(.interactiveSpring) { drag = x }
                if let t = order[Int(x.rounded())], t != ui.tab { Buzz.shared.play(.tick); withAnimation(.easeOut(duration: 0.16)) { ui.tab = t } }
            }.onEnded { v in
                if drag == nil, let t = order[max(0, min(4, Int((v.location.x - 4) / w)))] { pick(t) }
                withAnimation(.spring(duration: 0.3)) { drag = nil }
            })
            .overlay {
                Button { ui.add(store) } label: {
                    Image(systemName: "plus").font(.system(size: 23, weight: .bold)).foregroundStyle(.white).frame(width: 50, height: 50)
                        .background(Ink.plus, in: Circle()).overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))).shadow(color: Color(rgb: 0x1B7BE0).opacity(0.45), radius: 8, y: 3).frame(width: 60, height: 62).contentShape(Rectangle())
                }.buttonStyle(PressStyle(quiet: true)).accessibilityLabel(ui.addTitle)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: 62).frame(maxWidth: 520)
        .modifier(Glass(radius: 27))
        .padding(.horizontal, 14).padding(.bottom, 4)
    }
    private func pick(_ t: Tab) { Buzz.shared.play(.tick); ui.go(t) }
}

/// A short message. Shown over the screen, or over the open sheet.
struct ToastLine: View {
    @EnvironmentObject var store: Store
    let bottom: CGFloat
    var body: some View {
        ZStack { if let t = store.toast {
            HStack(spacing: 14) {
                He(t).font(.he(16, .medium))
                if let a = store.toastAct {
                    Button { store.hush(); a.run() } label: { He(a.title).font(.he(16, .black)).foregroundStyle(Color(rgb: 0x5B3BE0)).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle())
                }
            }
            .padding(.horizontal, 20).padding(.vertical, store.toastAct == nil ? 12 : 2).background(Color(rgb: 0xF1F2FC), in: Capsule()).foregroundStyle(Color(rgb: 0x0B0D1C)).shadow(color: .black.opacity(0.35), radius: 12, y: 5)
            .padding(.bottom, bottom).padding(.horizontal, 20).transition(.move(edge: .bottom).combined(with: .opacity))
        } }.allowsHitTesting(store.toastAct != nil)
    }
}

/// Apple's own glass on iOS 26, and thin material before it
struct Glass: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(iOS 26.0, macCatalyst 26.0, *) {
            content.glassEffect(.regular.tint(Ink.bg.opacity(0.62)).interactive(), in: shape)
        } else {
            content.background(Ink.bg.opacity(0.62), in: shape).background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)))
                .shadow(color: .black.opacity(0.22), radius: 16, y: 6)
        }
    }
}

struct Badge: View {
    let n: Int
    var body: some View {
        if n > 0 { He("\(n)").font(.he(11 / Face.scale, .bold)).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Color(rgb: 0xC9431A), in: Capsule()).contentTransition(.numericText()) }
    }
}

struct Rail: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @EnvironmentObject var peer: PeerSync
    @Namespace private var space
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image("Logo").resizable().frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                He("שיעורים").font(.he(24, .black))
            }.padding(.horizontal, 14).padding(.top, 22).padding(.bottom, 18)
            ForEach(Tab.allCases, id: \.self) { t in
                Button { withAnimation(.spring(duration: 0.34, bounce: 0.18)) { ui.tab = t } } label: {
                    HStack(spacing: 12) {
                        TabIcon(t: t, size: 19, on: ui.tab == t).frame(width: 28)
                        He(t.title).font(.he(18, ui.tab == t ? .bold : .medium))
                        Spacer(); if t == .pay { Badge(n: store.unpaid.count) }
                    }.foregroundStyle(ui.tab == t ? Ink.accent : Ink.text).padding(.horizontal, 14).frame(height: 52).contentShape(Rectangle())
                        .background { if ui.tab == t { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Ink.accent.opacity(0.19)).matchedGeometryEffect(id: "rail", in: space) } }
                }.buttonStyle(PressStyle()).accessibilityAddTraits(ui.tab == t ? .isSelected : [])
            }
            Spacer()
            Big(ui.addTitle, icon: "plus", quiet: true) { ui.add(store) }.padding(.horizontal, 4).padding(.bottom, 8)
            if peer.state != .off { PeerLine().padding(.horizontal, 14) }
            Button { ui.sheet = .settings } label: {
                HStack(spacing: 12) { GearSign(size: 32); He("הגדרות"); Spacer() }.font(.he(17, .medium)).foregroundStyle(Ink.mute).padding(.horizontal, 14).frame(height: 50).contentShape(Rectangle())
            }.buttonStyle(PressStyle()).padding(.bottom, 12)
        }
        .padding(.horizontal, 10).frame(width: 214 * max(1, Face.scale * 0.95))
        .background(Ink.card.opacity(0.7).ignoresSafeArea())
    }
}

struct PeerLine: View {
    @EnvironmentObject var peer: PeerSync
    var body: some View {
        HStack(spacing: 6) {
            switch peer.state {
            case .connected(let n): Image(systemName: "link").foregroundStyle(Ink.green); He("מחובר ל\(n)")
            case .searching: Image(systemName: "antenna.radiowaves.left.and.right").symbolEffect(.variableColor.iterative).foregroundStyle(Ink.mute); He("מחפש מכשיר")
            case .off: EmptyView()
            }
        }.font(.he(14)).foregroundStyle(Ink.mute).lineLimit(1)
    }
}

/// Title line on top of every screen, with the buttons that are always in the same place
struct Head: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let title: String, wide: Bool
    var hour: Double? = nil
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            He(title).font(.he(wide ? 29 : 25, .bold)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            if let hour { HourSign(hour: hour) }
            Spacer(minLength: 0)
            if !wide {
                Button { ui.sheet = .settings } label: { GearSign().panel(radius: 23) }.buttonStyle(PressStyle())
            }
        }.padding(.top, 16).overlay(alignment: .topLeading) { He("בס״ד").font(.he(12)).foregroundStyle(Ink.mute) }
    }
}

struct SheetHost: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let sheet: Sheet
    var body: some View {
        ZStack {
            Ink.bg.ignoresSafeArea()
            switch sheet {
            case .lesson(let id): if let l = store.doc.lesson(id) { LessonEditor(l, isNew: false) } else { Gone() }
            case .new(let day): LessonEditor(store.fresh(day), isNew: true, auto: true)
            case .newPaid: PaymentSheet()
            case .repeatLesson(let id): if let l = store.doc.lesson(id) { LessonEditor(store.similar(l), isNew: true) } else { Gone() }
            case .pay(let id): if let l = store.doc.lesson(id) { PaymentSheet(sid: l.sid, picked: [l.id]) } else { Gone() }
            case .payment(let id): if let p = store.doc.pays.first(where: { $0.id == id }) { PaymentSheet(edit: p) } else { Gone() }
            case .fixPay(let id): if let l = store.doc.lesson(id) { PaymentSheet(old: l, pay: store.opened(l).1) } else { Gone() }
            case .wrap(let id): if let l = store.doc.lesson(id) { WrapSheet(l) } else { Gone() }
            case .slip(let id): if let s = store.doc.student(id) { SlipSheet(s: s) } else { Gone() }
            case .bills(let id): if let s = store.doc.student(id) { BillList(s: s) } else { Gone() }
            case .settle(let id): if let s = store.doc.student(id) { PaymentSheet(sid: s.id, picked: Set(store.unpaid.filter { $0.sid == s.id }.map(\.id))) } else { Gone() }
            case .student(let id): if let s = store.doc.student(id) { StudentEditor(s) } else { Gone() }
            case .newStudent(let n): StudentEditor(Student(name: n), isNew: true)
            case .stats(let id): if let s = store.doc.student(id) { StudentPage(s: s) } else { Gone() }
            case .exam(let id): if let s = store.doc.student(id) { ExamSheet(Exam(sid: s.id, date: Day.add(store.today, 1), subject: store.doc.exams.max { $0.u < $1.u }?.subject ?? ""), isNew: true) } else { Gone() }
            case .editExam(let id): if let e = store.doc.exams.first(where: { $0.id == id }) { ExamSheet(e, isNew: false) } else { Gone() }
            case .settings: SettingsView(ui.page).onDisappear { ui.page = nil }
            case .backup: SettingsView()
            }
        }.foregroundStyle(Ink.text).tint(Ink.accent).overlay(alignment: .bottom) { ToastLine(bottom: 26) }
    }
    struct Gone: View { var body: some View { Empty(icon: "trash", title: "הרשומה נמחקה", text: "היא נמחקה, כנראה במכשיר השני.") } }
}

extension Store {
    /// An hour inside his teaching hours when they are known. Otherwise the next quarter hour, or 16:00 on another day.
    func fresh(_ day: String) -> Lesson {
        let from = day == today ? Day.minutes(Day.time(now)) : 16 * 60
        let t = doc.suggest(day, sid: "", length: 60, now: now)?.time ?? doc.freeTime(day, from: from, length: 60) ?? min(from, 1379)
        return Lesson(sid: "", date: day, time: Day.clock(t), end: Day.clock(t + 60))
    }
    /// Same student, hour and place, a week later
    func similar(_ l: Lesson) -> Lesson {
        var n = Lesson(sid: l.sid, date: Day.add(l.date, 7), time: l.time, end: l.endTime, mode: l.mode)
        while n.date < today { n.date = Day.add(n.date, 7) }
        n.cp = l.cp
        return n
    }
    func cheer(_ name: String, _ amount: Double) {
        let c = Cheer(name: name, amount: amount)
        withAnimation(.easeOut(duration: 0.2)) { celebrate = c }
        Task { try? await Task.sleep(nanoseconds: 1_700_000_000); if celebrate == c { withAnimation { celebrate = nil } } }
    }
}
