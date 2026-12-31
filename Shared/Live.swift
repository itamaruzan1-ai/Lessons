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
        /// What a longer lesson would run into
        var warn: String?
        /// Already in the last quarter of an hour, when it may begin early
        var early = false
    }
    var lesson: String
    var name: String
    var place: String
    var zoom: String
    /// A chat with the student, for a lesson at home
    var chat: String
    var color: UInt32
}

extension LessonAttributes {
    func phase(_ s: ContentState, stale: Bool) -> LivePhase {
        let p = LivePhase(rawValue: s.stage) ?? .soon
        guard stale else { return p }
        return p == .soon ? .ask : p == .waiting ? .waiting : .overtime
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

enum LivePhase: String { case soon, ask, waiting, running, overtime, over }

/// The colours of the sky at the hour of the lesson, deep enough for white words
struct LiveSky: View {
    let at: Date
    var body: some View {
        let h = Double(Day.minutes(Day.time(at))) / 60
        let c: [UInt32] = h < 5 || h >= 19.5 ? [0x2A1C7A, 0x0C0A3C] : h < 8 ? [0x7A4A8C, 0x1A2C78] : h < 17 ? [0x0E5FA8, 0x14207A] : [0x8A2F6E, 0x24146A]
        LinearGradient(colors: c.map { Color(rgb: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The countdown card, as shown on the lock screen
struct LiveCard<Buttons: View>: View {
    let name: String, start: Date, end: Date, zoom: Bool, phase: LivePhase
    var next: String?, close = false, warn: String?
    @ViewBuilder var buttons: Buttons

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 11) {
                LiveMark(start: start, end: end, zoom: zoom, phase: phase, size: 62)
                VStack(alignment: .leading, spacing: 1) {
                    He(name).font(.he(21, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    He(Day.range(start, end)).font(.he(19, .bold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                    if phase == .soon { He(zoom ? "זום" : "בבית").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.88)) }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: -2) {
                    if phase == .ask {
                        // A question, and no clock that already runs
                        He("התחלתם?").font(.he(23, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        He(LiveTimer.label(phase)).font(.he(phase == .overtime ? 12 : 13, .medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8)
                        LiveTimer(start: start, end: end, phase: phase).font(.he(phase == .running ? 36 : 29, .black)).foregroundStyle(LiveTimer.tone(phase))
                            .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.5)
                    }
                }.frame(maxWidth: 126, alignment: .trailing)
            }
            if let next, phase != .soon { LiveNext(text: next, close: close) }
            if phase == .overtime, let warn { He("⚠️ " + warn).font(.he(14, .medium)).foregroundStyle(Ink.gold).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading) }
            buttons
        }
        .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 12).background { LiveSky(at: start) }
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
    var body: some View {
        if phase == .soon {
            ZStack {
                ring(3600, Ink.teal); ring(600, Ink.gold)
                PlaceArt(zoom: zoom, size: size * 0.52)
            }.frame(width: size, height: size).background(.white.opacity(0.13), in: Circle()).environment(\.layoutDirection, .leftToRight)
        } else {
            LiveStopwatch(start: start, end: end, phase: phase, size: size * 1.12, time: false)
        }
    }
    private func ring(_ last: Double, _ tone: Color) -> some View {
        ProgressView(timerInterval: start.addingTimeInterval(-last)...start, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).progressViewStyle(.circular).tint(tone)
    }
}

/// During a lesson. The system itself advances the ring and the digits, and turns the ring golden for the last ten minutes.
struct LiveStopwatch: View {
    let start: Date, end: Date, phase: LivePhase, size: CGFloat, time: Bool
    var digits: CGFloat = 0.165
    var body: some View {
        Stopwatch(size: size) {
            if phase == .running {
                ProgressView(timerInterval: start...max(end, start), countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() }).progressViewStyle(.circular).tint(watchTeal)
                ProgressView(timerInterval: end.addingTimeInterval(-600)...end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).progressViewStyle(.circular).tint(watchGold)
            }
        } label: {
            Group {
                if phase == .ask { He("?").font(.he(size * 0.27, .black)) }
                else if time && phase != .over { LiveTimer(start: start, end: end, phase: phase).multilineTextAlignment(.center).font(.he(size * digits, .black)).lineLimit(1).minimumScaleFactor(0.5) }
                else if phase == .overtime { Image(systemName: "plus").font(.system(size: size * 0.2, weight: .black)) }
                else if phase == .waiting { Image(systemName: "hourglass").font(.system(size: size * 0.2, weight: .black)) }
                else if phase == .over { Image(systemName: "checkmark").font(.system(size: size * 0.2, weight: .black)) }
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
        case .over: He("הסתיים")
        }
    }
    static func label(_ p: LivePhase) -> String {
        switch p { case .soon: "מתחיל בעוד"; case .ask: "התחלתם?"; case .waiting: "באיחור של"; case .running: "נותרו לסיום"; case .overtime: "עברו מסיום השיעור"; case .over: "השיעור" }
    }
    static func tone(_ p: LivePhase) -> Color { p == .overtime || p == .waiting ? Ink.gold : p == .ask ? .white : Ink.teal }
}
