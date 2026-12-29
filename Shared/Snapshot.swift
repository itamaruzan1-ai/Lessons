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

    static let sample: Glance = {
        let day = Calendar.current.startOfDay(for: Date())
        func item(_ n: String, _ h: Double, _ zoom: Bool) -> Item {
            Item(id: n, name: n, start: day.addingTimeInterval(h * 3600), end: day.addingTimeInterval((h + 1) * 3600), zoom: zoom, color: zoom ? 0x039BE5 : 0x8E24AA)
        }
        return Glance(items: [item("דניאל", 16, false), item("נועה", 17.5, true), item("יובל", 19, false)], unpaid: 2)
    }()
}
