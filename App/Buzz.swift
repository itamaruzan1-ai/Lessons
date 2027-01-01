import CoreHaptics
import SwiftUI
import UIKit

/// What the hand feels. Every meaning has one pattern of its own, and always the same one. What happens often is short and light,
/// and only a lesson that is near and money that came in get something richer. Always together with what is seen.
@MainActor
final class Buzz {
    static let shared = Buzz()

    enum Pattern: CaseIterable {
        case tick, placed, soon, notch, removed, paid, error

        var name: String {
            switch self {
            case .tick: "כפתור או בחירה"
            case .placed: "הוספה ושמירה"
            case .soon: "עשר דקות לפני שיעור"
            case .notch: "שינוי אורך"
            case .removed: "מחיקה וביטול"
            case .paid: "תשלום התקבל"
            case .error: "שגיאה"
            }
        }
        var group: Group {
            switch self {
            case .tick, .placed: .touch
            case .soon, .notch, .removed: .lessons
            case .paid: .money
            case .error: .trouble
            }
        }
        /// Until when a light tick is swallowed, so that two are never felt as one blur
        fileprivate var long: Double {
            switch self {
            case .tick, .notch: 0.04
            case .placed: 0.12
            case .soon: 1.05
            case .removed: 0.2
            case .paid: 0.25
            case .error: 0.28
            }
        }
    }

    enum Group: String, CaseIterable, Identifiable {
        case touch, lessons, money, trouble
        var id: String { rawValue }
        var key: String { "buzz." + rawValue }
        var name: String {
            switch self {
            case .touch: "לחיצות"
            case .lessons: "שיעורים"
            case .money: "תשלומים"
            case .trouble: "שגיאות"
            }
        }
        var about: String {
            switch self {
            case .touch: "כפתורים, בחירת תאריך ושעה, הוספה ושמירה"
            case .lessons: "עשר דקות לפני שיעור, שינוי אורך ומחיקה"
            case .money: "כשנרשם תשלום"
            case .trouble: "כשמשהו חסר או נכשל"
            }
        }
        var icon: String {
            switch self {
            case .touch: "hand.tap.fill"
            case .lessons: "book.fill"
            case .money: "shekelsign.circle.fill"
            case .trouble: "exclamationmark.triangle.fill"
            }
        }
        var patterns: [Pattern] { Pattern.allCases.filter { $0.group == self } }
    }

    /// iPads have no engine for it
    static let possible = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    static let strengths: [(Double, String)] = [(0.6, "עדין"), (1, "רגיל"), (1.6, "חזק")]

    private var engine: CHHapticEngine?
    private var busy = Date.distantPast

    private static func flag(_ k: String) -> Bool { UserDefaults.standard.object(forKey: k) as? Bool ?? true }
    private static var strength: Double { UserDefaults.standard.object(forKey: "buzz.strength") as? Double ?? 1 }

    /// Awake before the first one, so that it isn't late
    func warm() {
        guard Self.possible, Self.flag("buzz"), engine == nil, let e = try? CHHapticEngine() else { return }
        e.playsHapticsOnly = true           // music that is playing is not its business
        e.isAutoShutdownEnabled = true
        e.resetHandler = { [weak e] in try? e?.start() }
        try? e.start()
        engine = e
    }

    /// `sample` is a demonstration in the settings, and is felt even when its group is off
    func play(_ p: Pattern, sample: Bool = false) {
        guard Self.possible, sample || (Self.flag("buzz") && Self.flag(p.group.key)), UIApplication.shared.applicationState == .active else { return }
        let now = Date()
        if p == .tick || p == .notch { guard now >= busy else { return } }
        busy = now.addingTimeInterval(p.long)
        warm()
        guard let engine else { return }
        do {
            try engine.start()
            try engine.makePlayer(with: Self.pattern(p)).start(atTime: CHHapticTimeImmediate)
        } catch { self.engine = nil }       // a fresh one is made the next time
    }

    /// The length of a lesson has changed: one small pulse when a mark of five minutes was passed
    func length(_ old: Int, _ new: Int) { if old / 5 != new / 5 { play(.notch) } }

    /// Softer is a plain scale. Stronger bends upwards, so that a rising row still rises and is not cut flat.
    private static func scaled(_ v: Double) -> Float {
        let s = strength
        return Float(s <= 1 ? v * s : 1 - pow(1 - v, s))
    }
    /// Sharp is hard and precise, dull is soft and round
    private static func tap(_ at: Double, _ strong: Double, _ sharp: Double) -> CHHapticEvent {
        let a = CHHapticEventParameter(parameterID: .hapticIntensity, value: scaled(strong))
        let b = CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharp))
        return CHHapticEvent(eventType: .hapticTransient, parameters: [a, b], relativeTime: at)
    }
    private static func hum(_ at: Double, _ long: Double, _ strong: Double, _ sharp: Double) -> CHHapticEvent {
        let a = CHHapticEventParameter(parameterID: .hapticIntensity, value: scaled(strong))
        let b = CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharp))
        return CHHapticEvent(eventType: .hapticContinuous, parameters: [a, b], relativeTime: at, duration: long)
    }
    private static func pattern(_ p: Pattern) throws -> CHHapticPattern {
        var curves = [CHHapticParameterCurve]()
        let events: [CHHapticEvent]
        switch p {
        case .tick: events = [tap(0, 0.4, 0.7)]
        case .placed: events = [tap(0, 0.4, 0.7), tap(0.07, 0.65, 0.3)]                 // put down, and it settles
        case .soon:                                                                     // two knocks on the door, and a swell
            events = [tap(0, 0.7, 0.3), tap(0.15, 0.7, 0.3), hum(0.5, 0.5, 0.6, 0.2)]
            let points = [CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 1), CHHapticParameterCurve.ControlPoint(relativeTime: 0.45, value: 1), CHHapticParameterCurve.ControlPoint(relativeTime: 0.5, value: 0.2), CHHapticParameterCurve.ControlPoint(relativeTime: 0.98, value: 1)]
            curves = [CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: points, relativeTime: 0)]
        case .notch: events = [tap(0, 0.3, 1)]
        case .removed: events = [tap(0, 0.6, 0.05), hum(0.01, 0.12, 0.35, 0.05)]
        case .paid: events = [tap(0, 0.5, 0.5), tap(0.12, 0.9, 0.65)]
        case .error: events = [tap(0, 0.7, 0.1), tap(0.16, 0.7, 0.1)]
        }
        return try CHHapticPattern(events: events, parameterCurves: curves)
    }
}

extension Binding where Value: Equatable {
    /// A light tick at the moment that another value is chosen
    @MainActor func ticking() -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { v in
            if v != wrappedValue { Task { @MainActor in Buzz.shared.play(.tick) } }
            wrappedValue = v
        })
    }
}

extension Store {
    /// Something is missing or did not work: said, and felt
    func fail(_ t: String) { say(t); Buzz.shared.play(.error) }
}

struct BuzzPage: View {
    @AppStorage("buzz") private var on = true
    @AppStorage("buzz.strength") private var strength = 1.0
    var body: some View {
        Toggle(isOn: $on) { He("רטט").font(.he(18, .bold)) }.tint(Ink.green)
            .onChange(of: on) { if on { Buzz.shared.play(.placed, sample: true) } }
            .onAppear { Buzz.shared.warm() }
        if on {
            VStack(spacing: 6) {
                Label2("עוצמה")
                Choice(value: $strength, options: Buzz.strengths, quiet: true).onChange(of: strength) { Buzz.shared.play(.paid, sample: true) }
            }
            ForEach(Buzz.Group.allCases) { BuzzRow(group: $0) }
            He("לחיצה על שורה מדגימה איך היא מרגישה. הרטט עובד רק כשהוא פעיל גם בהגדרות האייפון, תחת ״צלילים ורטט״.").font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct BuzzRow: View {
    let group: Buzz.Group
    @AppStorage private var on: Bool
    init(group: Buzz.Group) { self.group = group; _on = AppStorage(wrappedValue: true, group.key) }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(Ink.line).frame(height: 1).padding(.bottom, 4)
            Toggle(isOn: $on) {
                HStack(spacing: 11) {
                    Image(systemName: group.icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.accent).frame(width: 28)
                    VStack(alignment: .leading, spacing: 0) { He(group.name).font(.he(17, .bold)); He(group.about).font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true) }
                }
            }.tint(Ink.green)
            ForEach(group.patterns, id: \.self) { p in
                Button { Buzz.shared.play(p, sample: true) } label: {
                    HStack { He(p.name).font(.he(16)).foregroundStyle(Ink.text); Spacer(); Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 15)).foregroundStyle(Ink.accent) }
                        .padding(.leading, 39).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(PressStyle(quiet: true)).accessibilityHint("הדגמת הרטט")
            }
        }
    }
}
