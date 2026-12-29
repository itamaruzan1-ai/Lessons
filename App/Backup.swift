import Foundation

/// Dated copies: one a day inside the app, and one a day in a folder that the user picked in Files.
enum Backup {
    private static let key = "backupFolder"
    private static var inside: URL {
        var u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("גיבויים", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }
    static func fileName(_ day: String) -> String { "lessons-\(day).json" }

    /// Called when the app leaves the screen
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
    static func export(_ doc: Doc) -> URL? {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(fileName(Day.today()))
        do { try doc.json(pretty: true).write(to: u, options: .atomic); return u } catch { return nil }
    }
}
