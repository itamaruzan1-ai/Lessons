import SwiftUI

/// What he can count on at this moment. Only a copy outside the app counts as a real backup.
enum BackupState: Equatable {
    case none, done(String), behind, inside, failed
    var color: Color { switch self { case .done: Ink.green; case .behind, .inside, .none: Ink.orange; case .failed: Ink.red } }
    var sign: String { switch self { case .done: "checkmark"; case .failed: "xmark"; default: "exclamationmark" } }
    var title: String {
        switch self {
        case .none: "עוד אין מה לגבות"
        case .done(let w): "הכל מגובה \(w)"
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
        if saved == last { return .done("מחוץ לאפליקציה") }
        if peer == last { return .done("במכשיר השני") }
        if failed { return .failed }
        return saved.isEmpty && peer.isEmpty ? .inside : .behind
    }
    /// A copy with everything up to this change is safe outside the app
    static func mark(_ key: String, _ doc: Doc) {
        UserDefaults.standard.set(String(doc.latest), forKey: key)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "savedAt")
    }
    /// After every change. Nothing is written when nothing changed today.
    static func auto(_ doc: Doc) {
        let d = UserDefaults.standard, now = "\(Day.today()) \(doc.latest)"
        guard d.string(forKey: "autoMark") != now || d.bool(forKey: "backupFailed") else { return }
        daily(doc)
        d.set(now, forKey: "autoMark")
    }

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

/// Beside the settings button: green tick when everything is safe outside the app
struct BackupSign: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @AppStorage("savedMark") private var saved = ""
    @AppStorage("peerMark") private var peer = ""
    @AppStorage("backupFailed") private var failed = false
    var wide = false
    var body: some View {
        let st = Backup.state(store.doc, saved: saved, peer: peer, failed: failed)
        if st != .none {
            Button { ui.sheet = .backup } label: {
                if wide { HStack(spacing: 12) { icon(st).frame(width: 28); He(st.title).font(.he(14)).multilineTextAlignment(.leading); Spacer(minLength: 0) }.padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle()) }
                else { icon(st).frame(width: 46, height: 46).panel(radius: 23) }
            }.buttonStyle(PressStyle()).foregroundStyle(Ink.mute).accessibilityLabel("גיבוי: \(st.title)")
        }
    }
    private func icon(_ st: BackupState) -> some View {
        Image(systemName: "externaldrive.fill").font(.system(size: 17)).overlay(alignment: .bottomTrailing) {
            Image(systemName: st.sign).font(.system(size: 8, weight: .black)).foregroundStyle(Ink.onAccent).frame(width: 15, height: 15).background(st.color, in: Circle()).overlay(Circle().strokeBorder(Ink.card, lineWidth: 1.5)).offset(x: 6, y: 5)
        }.contentTransition(.symbolEffect(.replace)).animation(.snappy, value: st)
    }
}
