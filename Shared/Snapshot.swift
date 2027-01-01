import Foundation
import Darwin

/// Finds the App Group that this build was really signed with. Flare may rename it.
enum SharedBox {
    private static let fallback = "group.com.gabriel.lessons"

    static let group: String = {
        var all = fromSignature()
        if all.isEmpty { all = fromProfile() }
        all = all.filter { !$0.contains("*") }
        return all.first { $0.lowercased().contains("lessons") } ?? all.first ?? fallback
    }()

    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }
    // The group may be shared with his other apps, so the name is specific.
    static var file: URL? { folder?.appendingPathComponent("lessons-widget.json") }

    private typealias CreateFn = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias CopyFn = @convention(c) (AnyObject, CFString, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<AnyObject>?

    private static func fromSignature() -> [String] {
        guard let h = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
              let c = dlsym(h, "SecTaskCreateFromSelf"), let v = dlsym(h, "SecTaskCopyValueForEntitlement") else { return [] }
        let create = unsafeBitCast(c, to: CreateFn.self), copy = unsafeBitCast(v, to: CopyFn.self)
        guard let task = create(nil)?.takeRetainedValue(),
              let val = copy(task, "com.apple.security.application-groups" as CFString, nil)?.takeRetainedValue() else { return [] }
        return (val as? [String]) ?? []
    }

    private static func fromProfile() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .isoLatin1),
              let a = text.range(of: "<?xml"), let b = text.range(of: "</plist>"), a.lowerBound < b.upperBound,
              let part = String(text[a.lowerBound..<b.upperBound]).data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: part, options: [], format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any] else { return [] }
        return ent["com.apple.security.application-groups"] as? [String] ?? []
    }
}

/// What the widgets need, and nothing more (no phone numbers and no amounts).
struct Glance: Codable {
    struct Item: Codable, Identifiable, Hashable {
        var id: String, name: String, start: Date, end: Date, zoom: Bool, color: UInt32
        /// The student's own colour
        var tint: UInt32? = nil
        /// When it was meant to end
        var plan: Date? = nil
        /// He said that it ended, or has not said yet that it began
        var done: Bool? = nil, ask: Bool? = nil
        /// He made a Google Meet meeting for this one
        var meet: Bool? = nil
    }
    var items: [Item] = []
    var unpaid = 0

    static func load() -> Glance? {
        guard let u = SharedBox.file, let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(Glance.self, from: d)
    }
    func save() {
        guard let u = SharedBox.file, let d = try? JSONEncoder().encode(self) else { return }
        try? d.write(to: u, options: .atomic)
    }
    func current(_ now: Date) -> Item? { items.first { $0.start <= now && $0.end > now } }
    func next(_ now: Date) -> Item? { items.first { $0.start > now } }
    func day(_ now: Date) -> [Item] { items.filter { Day.key($0.start) == Day.key(now) } }

    /// From today, seven days
    func week(_ now: Date) -> [(day: String, items: [Item])] {
        let today = Day.key(now), by = Dictionary(grouping: items) { Day.key($0.start) }
        return (0..<7).map { let d = Day.add(today, $0); return (d, (by[d] ?? []).sorted { $0.start < $1.start }) }
    }

    static let sampleWeek: Glance = {
        let day = Calendar.current.startOfDay(for: Date()), names = ["דניאל", "נועה", "יובל", "מאיה", "איתי"], tints = Ink.tones
        let plan: [(Int, Double)] = [(0, 16), (0, 17.5), (1, 17), (3, 16), (3, 17), (3, 18.5), (4, 18), (6, 17)]
        return Glance(items: plan.enumerated().map { i, p in
            let at = Calendar.current.date(byAdding: .day, value: p.0, to: day)!.addingTimeInterval(p.1 * 3600), n = i * 2 % 5
            return Item(id: "w\(i)", name: names[n], start: at, end: at.addingTimeInterval(3600), zoom: false, color: 0x8E24AA, tint: tints[n])
        })
    }()

    static let sample: Glance = {
        let day = Calendar.current.startOfDay(for: Date())
        func item(_ n: String, _ h: Double, _ zoom: Bool) -> Item {
            Item(id: n, name: n, start: day.addingTimeInterval(h * 3600), end: day.addingTimeInterval((h + 1) * 3600), zoom: zoom, color: zoom ? 0x039BE5 : 0x8E24AA)
        }
        return Glance(items: [item("דניאל", 16, false), item("נועה", 17.5, true), item("יובל", 19, false)], unpaid: 2)
    }()
}
