import SwiftUI

/// What he can count on at this moment. Only a copy outside the app counts as a real backup.
enum BackupState: Equatable {
    case none, done(String), behind, inside, failed
    var color: Color { switch self { case .done: Ink.green; case .behind, .inside, .none: Ink.orange; case .failed: Ink.red } }
    var sign: String { switch self { case .done: "checkmark"; case .failed: "xmark"; default: "exclamationmark" } }
    var title: String {
        switch self {
        case .none: "עוד אין מה לגבות"
        case .done: "כל הנתונים מגובים"
        case .behind: "יש שינויים שעוד לא גובו"
        case .inside: "מגובה רק בתוך האפליקציה"
        case .failed: "הגיבוי האוטומטי נכשל"
        }
    }
}

/// Copies after every change: one file a day inside the app, and one in a folder that the user picked in Files.
enum Backup {
    /// `saved` and `peer` are the time stamp of the last change that reached the folder and the other device
    static func state(_ doc: Doc, saved: String, peer: String, failed: Bool) -> BackupState {
        if doc.students.isEmpty && doc.lessons.isEmpty { return .none }
        let last = String(doc.latest)
        if saved == last { return .done(UserDefaults.standard.string(forKey: "backupName").flatMap { hasFolder && !$0.isEmpty ? "תיקיית \($0)" : nil } ?? "קובץ ששמרת") }
        if peer == last { return .done("המכשיר השני") }
        if failed { return .failed }
        return saved.isEmpty && peer.isEmpty ? .inside : .behind
    }
    /// A copy with everything up to this change is safe outside the app
    static func mark(_ key: String, _ doc: Doc) {
        UserDefaults.standard.set(String(doc.latest), forKey: key)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "savedAt")
    }
    /// Is there anything new since the last automatic copy?
    static func needed(_ doc: Doc) -> Bool {
        let d = UserDefaults.standard
        // Otherwise it is written when he leaves the app
        guard d.object(forKey: "backupLive") as? Bool ?? true else { return false }
        return !(doc.students.isEmpty && doc.lessons.isEmpty) && (d.string(forKey: "autoMark") != stamp(doc) || d.bool(forKey: "backupFailed"))
    }
    static var hasFolder: Bool { UserDefaults.standard.data(forKey: key) != nil }
    private static func stamp(_ doc: Doc) -> String { "\(Day.today()) \(doc.latest)" }
    static func auto(_ doc: Doc) { daily(doc); UserDefaults.standard.set(stamp(doc), forKey: "autoMark") }

    private static let key = "backupFolder"
    private static var inside: URL {
        var u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("גיבויים", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }
    static func fileName(_ day: String) -> String { "lessons-\(day).json" }

    /// Writes today's copy to both places
    static func daily(_ doc: Doc) {
        guard !doc.students.isEmpty || !doc.lessons.isEmpty else { return }
        let data = doc.json(), name = fileName(Day.today())
        try? data.write(to: inside.appendingPathComponent(name), options: .atomic)
        prune(inside, keep: 30)
        guard let folder = folder() else { return }
        let open = folder.startAccessingSecurityScopedResource()
        defer { if open { folder.stopAccessingSecurityScopedResource() } }
        do {
            try data.write(to: folder.appendingPathComponent(name), options: .atomic)
            UserDefaults.standard.set(false, forKey: "backupFailed")
            mark("savedMark", doc)
            prune(folder, keep: 60)
        } catch { UserDefaults.standard.set(true, forKey: "backupFailed") }
    }

    /// The file exactly as the older version left it, kept for good and never cleaned. True only when the copy was read back and is the same.
    static func before(_ file: URL) -> Bool {
        let to = inside.appendingPathComponent("before-1.43.json")
        guard let data = try? Data(contentsOf: file) else { return false }
        if (try? Data(contentsOf: to)) == nil { try? data.write(to: to, options: .atomic) }
        guard let back = try? Data(contentsOf: to), (try? Doc.read(back)) != nil else { return false }
        if let f = folder() {
            let open = f.startAccessingSecurityScopedResource()
            defer { if open { f.stopAccessingSecurityScopedResource() } }
            try? back.write(to: f.appendingPathComponent("before-1.43.json"), options: .atomic)
        }
        return true
    }

    static func save(_ doc: Doc, name: String) {
        guard !doc.students.isEmpty || !doc.lessons.isEmpty else { return }
        try? doc.json().write(to: inside.appendingPathComponent("\(name)-\(Int(Date().timeIntervalSince1970)).json"), options: .atomic)
    }

    private static func days(_ dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).compactMap { n in
            guard n.hasPrefix("lessons-"), n.hasSuffix(".json") else { return nil }
            let d = String(n.dropFirst(8).dropLast(5))
            return Day.isDay(d) ? d : nil
        }.sorted()
    }
    /// Removes only this app's own dated files, oldest first
    private static func prune(_ dir: URL, keep: Int) {
        for d in days(dir).dropLast(keep) { try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName(d))) }
    }
    struct Copy: Identifiable, Hashable { var id: String { day }; var day: String, bytes: Int, outside: Bool }
    /// One copy a day, the newest first
    static func copies() -> [Copy] {
        func list(_ dir: URL, _ outside: Bool) -> [Copy] {
            days(dir).map { d in Copy(day: d, bytes: (try? dir.appendingPathComponent(fileName(d)).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0, outside: outside) }
        }
        var all = Dictionary(list(inside, false).map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        if let f = folder() {
            let open = f.startAccessingSecurityScopedResource()
            defer { if open { f.stopAccessingSecurityScopedResource() } }
            for c in list(f, true) { all[c.day] = c }
        }
        return all.values.sorted { $0.day > $1.day }
    }
    static func load(_ c: Copy) -> Doc? {
        guard let dir = c.outside ? folder() : inside else { return nil }
        let open = dir.startAccessingSecurityScopedResource()
        defer { if open { dir.stopAccessingSecurityScopedResource() } }
        return (try? Data(contentsOf: dir.appendingPathComponent(fileName(c.day)))).flatMap { try? Doc.read($0) }
    }
    static func size(_ bytes: Int) -> String {
        let t = bytes < 1024 * 1024 ? "\(max(1, bytes / 1024)) KB" : "\(Money.plain((Double(bytes) / 104857.6).rounded() / 10)) MB"
        return "\u{2066}\(t)\u{2069}"      // the number stays before the unit
    }

    static func newest() -> (Doc, String)? {
        for d in days(inside).reversed() {
            if let data = try? Data(contentsOf: inside.appendingPathComponent(fileName(d))), let doc = try? Doc.read(data) { return (doc, d) }
        }
        return nil
    }

    static func choose(_ url: URL) -> Bool {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let mark = try? url.bookmarkData() else { return false }
        UserDefaults.standard.set(mark, forKey: key)
        UserDefaults.standard.set(url.lastPathComponent, forKey: "backupName")
        return true
    }
    static func folder() -> URL? {
        guard let mark = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &stale) else {
            UserDefaults.standard.set(true, forKey: "backupFailed"); return nil
        }
        if stale { _ = choose(u) }
        return u
    }
    static func read(_ u: URL) throws -> Doc {
        let open = u.startAccessingSecurityScopedResource()
        defer { if open { u.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: u) else { throw BadFile(why: "אין גישה לקובץ. נסה להעתיק אותו לתיקייה ״שיעורים״ ב״קבצים״") }
        return try Doc.read(data)
    }
    /// The newest backup that he copied into the app's own folder in Files
    static func dropped() -> URL? {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let all = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func when(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        return all.filter { $0.pathExtension.lowercased() == "json" }.max { when($0) < when($1) }
    }
    static func export(_ doc: Doc) -> URL? {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(fileName(Day.today()))
        do { try doc.json(pretty: true).write(to: u, options: .atomic); return u } catch { return nil }
    }
}

/// The settings button carries the backup: a turning ring while it works, a tick for two seconds after it,
/// a small orange dot when something needs him, and nothing at all when everything is safe.
struct GearSign: View {
    @EnvironmentObject var store: Store
    @AppStorage("savedMark") private var saved = ""
    @AppStorage("peerMark") private var peer = ""
    @AppStorage("savedAt") private var savedAt = 0.0
    @AppStorage("backupFailed") private var failed = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var turn = false
    var size: CGFloat = 46

    /// A few unsaved changes are normal until the next copy. Three days are not.
    private var alert: Bool {
        switch Backup.state(store.doc, saved: saved, peer: peer, failed: failed) {
        case .none, .done: false
        case .failed, .inside: true
        case .behind: store.now.timeIntervalSince1970 - savedAt > 3 * 86400
        }
    }
    var body: some View {
        let job = store.backup
        ZStack {
            Image(systemName: "gearshape.fill").font(.system(size: size * 0.4)).foregroundStyle(Ink.mute).opacity(job == .done ? 0 : 1)
            if job == .done { Image(systemName: "checkmark").font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(Ink.green).transition(.scale(scale: 0.5).combined(with: .opacity)) }
            if job == .working {
                Circle().trim(from: 0, to: 0.7).stroke(Ink.green, style: StrokeStyle(lineWidth: 2, lineCap: .round)).padding(1)
                    .rotationEffect(.degrees(turn && !still ? 360 : 0)).transition(.opacity)
                    .onAppear { turn = false; withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { turn = true } }
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) { if job == .idle && alert { Circle().fill(Ink.orange).frame(width: 11, height: 11).overlay(Circle().strokeBorder(Ink.bg, lineWidth: 2)).offset(x: -3, y: 3) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(job == .idle && alert ? "הגדרות, צריך לבדוק את הגיבוי" : "הגדרות")
    }
}

/// The first thing in the settings
struct BackupCard: View {
    @EnvironmentObject var store: Store
    @AppStorage("savedMark") private var saved = ""
    @AppStorage("peerMark") private var peer = ""
    @AppStorage("savedAt") private var savedAt = 0.0
    @AppStorage("backupFailed") private var failed = false
    var body: some View {
        let st = Backup.state(store.doc, saved: saved, peer: peer, failed: failed)
        VStack(spacing: 14) {
            NavigationLink(value: SettingsView.Page.backup) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        He(st.title).font(.he(22, .black)).fixedSize(horizontal: false, vertical: true)
                        if savedAt > 0 { He(last).font(.he(15)).foregroundStyle(.white.opacity(0.9)) }
                        if case .done(let to) = st { He("יעד: \(to)").font(.he(14)).foregroundStyle(.white.opacity(0.8)).lineLimit(2) }
                        HStack(spacing: 4) { He("פירוט והיסטוריה"); Image(systemName: "chevron.forward").font(.system(size: 11, weight: .bold)) }.font(.he(14, .bold)).padding(.top, 4)
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    art(st)
                }.contentShape(Rectangle())
            }.buttonStyle(PressStyle())
            HStack(spacing: 9) {
                Button { store.backupNow() } label: { face("גיבוי עכשיו", "arrow.down.doc.fill") }.buttonStyle(PressStyle()).disabled(store.backup == .working)
                ImportButton { face("שחזור", "arrow.counterclockwise") }.buttonStyle(PressStyle())
            }
        }
        .foregroundStyle(.white).padding(16).background(Ink.night, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
    }
    /// The illustrator's cloud with a shield takes this place as soon as it is in the app
    @ViewBuilder private func art(_ st: BackupState) -> some View {
        if case .done = st, UIImage(named: "backup-shield") != nil {
            Image("backup-shield").resizable().scaledToFit().frame(width: 116, height: 104).shadow(color: .black.opacity(0.35), radius: 9, y: 6).accessibilityHidden(true)
        } else {
            Image("cloud-1").resizable().scaledToFit().frame(width: 116).shadow(color: .black.opacity(0.35), radius: 9, y: 6)
                .overlay(alignment: .bottomTrailing) { Image(systemName: st.sign).font(.system(size: 14, weight: .black)).foregroundStyle(Ink.onAccent).frame(width: 30, height: 30).background(st.color, in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 2)).offset(x: -8, y: -4) }.accessibilityHidden(true)
        }
    }
    private var last: String {
        let t = Date(timeIntervalSince1970: savedAt), d = Day.key(t)
        return "גיבוי אחרון \(Day.near(d, now: store.now)) \(abs(Day.gap(d, store.today)) < 2 ? "" : Day.short(d) + " ")ב-\(Day.time(t))"
    }
    private func face(_ t: String, _ icon: String) -> some View {
        HStack(spacing: 7) { Image(systemName: icon).font(.system(size: 14, weight: .bold)); He(t) }.font(.he(16, .bold)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 46).background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 15, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white.opacity(0.2)))
    }
}
