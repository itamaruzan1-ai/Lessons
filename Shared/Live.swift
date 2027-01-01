import SwiftUI
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
import AppIntents

struct LessonAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Where the lesson stands, as a LivePhase. The app can be asleep, so the system itself moves on once:
        /// from "soon" to the question at the beginning, and from a running lesson to the time beyond its end.
        var stage: String
        var start: Date, end: Date
        /// The length it is meant to have now, in minutes
        var length: Int
        /// "מאיה ב־18:30"
        var next: String?
        /// The next one begins right away
        var close = false
        /// The longer lengths that would run into the next lesson, and who that is
        var blocked: [Int] = []
        var who: String?
        /// He chose one of those, and is asked once more
        var sure: Int?
        /// The background, as chosen in the settings
        var sky = "time"
        /// A Google Meet link exists, so the button joins instead of opening a chat
        var meet = false
        /// Already in the last quarter of an hour, when it may begin early
        var early = false
    }
    var lesson: String
    var name: String
    var place: String
    var online: Bool
    /// There is someone to write to
    var chat: Bool
    var color: UInt32
}

extension LessonAttributes {
    func phase(_ s: ContentState, stale: Bool) -> LivePhase {
        let p = LivePhase(rawValue: s.stage) ?? .soon
        guard stale else { return p }
        return p == .soon ? .ask : p == .waiting ? .waiting : p == .overtime ? .overtime : .grace
    }
}

/// Everything that can be answered from the lock screen and the Dynamic Island. Runs in the app's own process.
struct LiveTimeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "עדכון זמן השיעור"
    static var isDiscoverable = false
    @Parameter(title: "שיעור") var lesson: String
    @Parameter(title: "פעולה") var act: String
    init() {}
    init(_ id: String, _ a: String) { lesson = id; act = a }
    static var run: ((String, String) async -> Void)?
    func perform() async throws -> some IntentResult {
        await LiveTimeIntent.run?(lesson, act)
        return .result()
    }
}
#endif

enum LivePhase: String { case soon, ask, waiting, running, grace, overtime, over }

/// Behind the countdown: the sky at the hour of the lesson, always dark, or by the kind of lesson. Dark enough for white words.
struct LiveSky: View {
    let at: Date, kind: String, color: UInt32
    var body: some View {
        if kind == "dark" { LinearGradient(colors: [Color(rgb: 0x15183A), Color(rgb: 0x070816)], startPoint: .topLeading, endPoint: .bottomTrailing) }
        else if kind == "kind" { Tint.deep(color).overlay(LinearGradient(colors: [.white.opacity(0.06), .black.opacity(0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)) }
        else {
            let h = Double(Day.minutes(Day.time(at))) / 60
            let c: [UInt32] = h < 5 || h >= 19.5 ? [0x1F1560, 0x08072C] : h < 8 ? [0x5A3569, 0x121F58] : h < 17 ? [0x0A467E, 0x0E175A] : [0x662152, 0x190D4E]
            LinearGradient(colors: c.map { Color(rgb: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

/// The countdown card, as shown on the lock screen
struct LiveCard<Buttons: View>: View {
    let name: String, start: Date, end: Date, zoom: Bool, phase: LivePhase
    var next: String?, close = false, sky = "time", color: UInt32 = 0x8E24AA
    /// "לשעתיים יחפוף למאיה ב־18:30. להאריך בכל זאת?"
    var sure: String?
    var meet = false
    @ViewBuilder var buttons: Buttons

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 11) {
                LiveMark(start: start, end: end, zoom: zoom, phase: phase, size: phase == .overtime ? 43 : 54, meet: meet)
                VStack(alignment: .leading, spacing: 1) {
                    He(name).font(.he(21, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    He(Day.range(start, end)).font(.he(19, .bold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                    if phase == .soon { He(zoom ? "אונליין" : "בבית").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.88)) }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: -2) {
                    if phase == .ask {
                        // A question, and no clock that already runs
                        He("התחלתם?").font(.he(23, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    } else if phase == .grace {
                        // Quiet: no number runs here, and nothing is late yet
                        He("הזמן המתוכנן\nהסתיים").font(.he(17, .bold)).multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.7)
                    } else {
                        He(LiveTimer.label(phase)).font(.he(phase == .overtime ? 12 : 13, .medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8)
                        LiveTimer(start: start, end: end, phase: phase).font(.he(phase == .running ? 36 : 29, .black)).foregroundStyle(LiveTimer.tone(phase))
                            .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.5)
                    }
                }.frame(maxWidth: 126, alignment: .trailing)
            }
            // The system gives the card 160 points at most, so it is one line here and never two
            if let sure { He(sure).font(.he(15, .bold)).foregroundStyle(Ink.gold).lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: .infinity, alignment: .leading) }
            else if let next, phase == .running { LiveNext(text: next, close: close) }
            buttons
        }
        .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, phase == .overtime ? 8 : 10).background { LiveSky(at: start, kind: sky, color: color) }
    }
}

/// Who comes after. When there is no break in between, it stands out a little.
struct LiveNext: View {
    let text: String, close: Bool
    var body: some View {
        He(close ? "מיד אחריו \(text)" : "אחריו \(text)").font(.he(close ? 15 : 14, close ? .black : .medium)).foregroundStyle(close ? Ink.teal : .white.opacity(0.9)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, close ? 11 : 0).padding(.vertical, close ? 4 : 0).background(Ink.teal.opacity(close ? 0.16 : 0), in: Capsule()).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Before a lesson: its place on a round badge. A ring fills around it through the last hour, and turns golden in the last ten minutes.
/// Both rings are moved by the system, each through its own stretch of time, so nothing has to wake up for it.
struct LiveMark: View {
    let start: Date, end: Date, zoom: Bool, phase: LivePhase, size: CGFloat
    var meet = false
    var body: some View {
        if phase == .soon {
            ZStack {
                LiveRing(from: start.addingTimeInterval(-3600), to: start, empty: LiveMark.badge, hidden: true)
                PlaceArt(zoom: zoom, size: size * 0.52, meet: meet)
            }.frame(width: size, height: size).background(LiveMark.badge, in: Circle()).environment(\.layoutDirection, .leftToRight)
        } else {
            LiveStopwatch(start: start, end: end, phase: phase, size: size * 1.12, time: false)
        }
    }
    /// One solid colour, because the ring empties by being covered with it
    static let badge = Color(rgb: 0x34376E)
}

/// A ring that empties like the one in the app, turns golden for its last ten minutes, and needs nobody to wake up for it.
/// The system can only fill a ring over a stretch of time, so: one that fills in a single second serves as a switch for each colour,
/// and a last one, mirrored and in the colour of what lies behind, covers them little by little.
struct LiveRing: View {
    let from: Date, to: Date, empty: Color
    /// Nothing at all before `from`
    var hidden = false
    var teal = Ink.teal, gold = Ink.gold
    var body: some View {
        let last = max(from, to.addingTimeInterval(-600))
        ZStack {
            if hidden { fill(from.addingTimeInterval(-1), from, teal) } else { ProgressView(value: 1).progressViewStyle(.circular).tint(teal) }
            fill(last.addingTimeInterval(-1), last, gold)
            fill(from, max(to, from.addingTimeInterval(1)), empty).scaleEffect(x: -1, y: 1)
        }.environment(\.layoutDirection, .leftToRight)
    }
    private func fill(_ a: Date, _ b: Date, _ c: Color) -> some View {
        ProgressView(timerInterval: a...b, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).progressViewStyle(.circular).tint(c)
    }
}

/// During a lesson. The system itself advances the ring and the digits, and turns the ring golden for the last ten minutes.
struct LiveStopwatch: View {
    let start: Date, end: Date, phase: LivePhase, size: CGFloat, time: Bool
    var digits: CGFloat = 0.165
    var body: some View {
        Stopwatch(size: size) {
            if phase == .running {
                LiveRing(from: start, to: max(end, start.addingTimeInterval(1)), empty: Color(rgb: 0xE9DCC9), teal: watchTeal, gold: watchGold)
            }
        } label: {
            Group {
                if phase == .ask { He("?").font(.he(size * (size < 40 ? 0.34 : 0.2), .black)) }
                else if time && phase == .overtime {
                    VStack(spacing: -3) { He("חריגה").font(.he(size * 0.085, .bold)); LiveTimer(start: start, end: end, phase: phase).multilineTextAlignment(.center).font(.he(size * digits, .black)).lineLimit(1).minimumScaleFactor(0.5) }
                }
                else if time && phase != .over && phase != .grace { LiveTimer(start: start, end: end, phase: phase).multilineTextAlignment(.center).font(.he(size * digits, .black)).lineLimit(1).minimumScaleFactor(0.5) }
                else if phase == .overtime { Image(systemName: "plus").font(.system(size: size * 0.2, weight: .black)) }
                else if phase == .waiting { Image(systemName: "hourglass").font(.system(size: size * 0.2, weight: .black)) }
                else if phase == .over || phase == .grace { Image(systemName: "checkmark").font(.system(size: size * 0.2, weight: .black)) }
            }.foregroundStyle(watchPurple)
        }
    }
}

struct LiveTimer: View {
    let start: Date, end: Date, phase: LivePhase
    /// Off in the smallest places: 77:30 is shorter than 1:17:30
    var hours = true
    var body: some View {
        switch phase {
        case .soon: Text(timerInterval: min(Date(), start)...start, countsDown: true, showsHours: hours).monospacedDigit()
        case .ask: He("התחלתם?")
        case .running: Text(timerInterval: start...max(end, start), countsDown: true, showsHours: hours).monospacedDigit()
        // Forward: how late it begins, or how long it goes on beyond its time
        case .waiting: Text(timerInterval: start...start.addingTimeInterval(4 * 3600), countsDown: false, showsHours: hours).monospacedDigit()
        case .overtime: Text(verbatim: "\u{200E}+") + Text(timerInterval: end...end.addingTimeInterval(4 * 3600), countsDown: false, showsHours: hours).monospacedDigit()
        case .grace: Image(systemName: "checkmark")
        case .over: He("הסתיים")
        }
    }
    static func label(_ p: LivePhase) -> String {
        switch p { case .soon: "מתחיל בעוד"; case .ask: "התחלתם?"; case .waiting: "ממתינים כבר"; case .running: "נותרו לסיום"; case .grace: "הזמן המתוכנן הסתיים"; case .overtime: "ממשיכים?"; case .over: "השיעור" }
    }
    static func tone(_ p: LivePhase) -> Color { p == .overtime || p == .waiting ? Ink.gold : p == .ask ? .white : Ink.teal }
}
