import SwiftUI

/// The second road between the two devices, for when they are not open side by side: one small file for each device
/// in the folder that he picked, usually in iCloud Drive. Apple carries the files, and each device merges the other's when it opens.
@MainActor
enum CloudSync {
    private static let mine: String = {
        let d = UserDefaults.standard
        if let n = d.string(forKey: "syncName") { return n }
        let n = "sync-\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")-\(UUID().uuidString.prefix(6).lowercased()).json"
        d.set(n, forKey: "syncName")
        return n
    }()
    private static var wrote = Data()
    /// When each file was last merged, so that one that did not change is not read again
    private static var seen: [String: Date] = [:]
    private static var loop: Task<Void, Never>?
    static var on: Bool { Backup.hasFolder }

    /// After every change, and at once when a link was made
    static func write(_ doc: Doc) async {
        guard on, !Store.demo, !(doc.students.isEmpty && doc.lessons.isEmpty) else { return }
        let data = doc.json(), name = mine
        guard data != wrote else { return }
        if await Task.detached(priority: .userInitiated, operation: { CloudFiles.write(data, name) }).value { wrote = data }
    }
    static func read() async {
        guard on, !Store.demo else { return }
        let name = mine, before = seen
        let found = await Task.detached(priority: .utility) { CloudFiles.others(name, before) }.value
        for (file, when, data) in found {
            seen[file] = when
            guard let doc = try? Doc.read(data) else { continue }
            LinkTrail.shared.arrived(doc)
            _ = Store.shared.absorb(doc)
        }
        await write(Store.shared.doc)
    }
    static func start() {
        loop?.cancel()
        loop = Task {
            while !Task.isCancelled {
                await read()
                try? await Task.sleep(nanoseconds: 8_000_000_000)
            }
        }
    }
    static func stop() { loop?.cancel(); loop = nil }
}

/// The files themselves, away from the main thread. A file that is still in the cloud is asked for, and read the next time.
private enum CloudFiles {
    private static func inside<T>(_ no: T, _ work: (URL) -> T) -> T {
        guard let f = Backup.folder() else { return no }
        let open = f.startAccessingSecurityScopedResource()
        defer { if open { f.stopAccessingSecurityScopedResource() } }
        return work(f)
    }
    static func write(_ data: Data, _ name: String) -> Bool {
        inside(false) { f in
            var ok = false, problem: NSError?
            NSFileCoordinator().coordinate(writingItemAt: f.appendingPathComponent(name), options: .forReplacing, error: &problem) { u in ok = (try? data.write(to: u, options: .atomic)) != nil }
            return ok
        }
    }
    static func others(_ mine: String, _ seen: [String: Date]) -> [(String, Date, Data)] {
        inside([]) { f in
            var out: [(String, Date, Data)] = []
            for raw in (try? FileManager.default.contentsOfDirectory(atPath: f.path)) ?? [] {
                // Not here yet: ".sync-ipad-abc123.json.icloud"
                let away = raw.hasPrefix(".") && raw.hasSuffix(".icloud")
                let name = away ? String(raw.dropFirst().dropLast(7)) : raw
                guard name.hasPrefix("sync-"), name.hasSuffix(".json"), name != mine else { continue }
                var u = f.appendingPathComponent(name)
                u.removeAllCachedResourceValues()
                let v = try? u.resourceValues(forKeys: [.contentModificationDateKey, .ubiquitousItemDownloadingStatusKey])
                if away || (v?.ubiquitousItemDownloadingStatus).map({ $0 != .current }) ?? false { try? FileManager.default.startDownloadingUbiquitousItem(at: u) }
                if away { continue }
                let when = v?.contentModificationDate ?? .distantPast
                if seen[name] == when { continue }
                if let d = try? Data(contentsOf: u) { out.append((name, when, d)) }
            }
            return out
        }
    }
}

/// Whether a link that was made here has really reached the other device. Said only after that device answered that it has it.
@MainActor
final class LinkTrail: ObservableObject {
    static let shared = LinkTrail()
    private static func load(_ k: String) -> [String] { UserDefaults.standard.stringArray(forKey: k) ?? [] }
    @Published private(set) var made = LinkTrail.load("linkMade")
    @Published private(set) var there = LinkTrail.load("linkThere")

    func make(_ link: String) { made = Array((made + [link]).suffix(40)); UserDefaults.standard.set(made, forKey: "linkMade") }
    /// `doc` is what the other device holds
    func arrived(_ doc: Doc) {
        let has = Set(doc.lessons.map(\.ml))
        let new = made.filter { has.contains($0) && !there.contains($0) }
        guard !new.isEmpty else { return }
        withAnimation(.snappy) { there = Array((there + new).suffix(40)) }
        UserDefaults.standard.set(there, forKey: "linkThere")
    }
}
struct LinkLine: View {
    @EnvironmentObject var peer: PeerSync
    @ObservedObject private var trail = LinkTrail.shared
    let link: String
    var sky = true
    var body: some View {
        let other = UIDevice.current.userInterfaceIdiom == .pad ? "אייפון" : "אייפד"
        if trail.made.contains(link) {
            if trail.there.contains(link) { line("checkmark.circle.fill", "הקישור הועבר ל\(other)", Ink.teal) }
            else if !peer.code.isEmpty || CloudSync.on { line("arrow.triangle.2.circlepath", "ממתין לסנכרון עם ה\(other)", Ink.gold) }
            // The app is only on this device, and that is fine: the link itself goes over
            else if let u = URL(string: link) { ShareLink(item: u) { line("square.and.arrow.up", "לשלוח ל\(other) ב־AirDrop", sky ? .white : Ink.accent) }.buttonStyle(PressStyle()) }
        }
    }
    private func line(_ icon: String, _ t: String, _ c: Color) -> some View {
        HStack(spacing: 6) { Image(systemName: icon).font(.system(size: 13, weight: .bold)); He(t).font(.he(14, .medium)) }.foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle()).transition(.opacity)
    }
}
