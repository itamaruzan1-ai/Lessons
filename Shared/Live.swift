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
    }
    var lesson: String
    var name: String
    var place: String
    var zoom: String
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

/// The countdown card, as shown on the lock screen
struct LiveCard<Buttons: View>: View {
    let name: String, start: Date, end: Date, color: Color, zoom: Bool, phase: LivePhase
    var next: String?
    @ViewBuilder var buttons: Buttons

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 11) {
                LiveMark(start: start, end: end, zoom: zoom, phase: phase, size: 62)
                VStack(alignment: .leading, spacing: 1) {
                    He(name).font(.he(21, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    He(Day.range(start, end)).font(.he(17, .bold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).fixedSize()
                    if phase == .soon { He(zoom ? "זום" : "בבית").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.85)) }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: -2) {
                    He(LiveTimer.label(phase)).font(.he(13, .medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    LiveTimer(start: start, end: end, phase: phase).font(.he(phase == .running ? 36 : 28, .black)).foregroundStyle(LiveTimer.tone(phase, color))
                        .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 124, alignment: .trailing)
                }
            }
            if let next, phase != .soon { He("אחריו \(next)").font(.he(14, .medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }
            buttons
        }
        .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 12)
    }
}

/// Before a lesson: its place, inside a ring that fills through the last hour, and turns golden in the last ten minutes.
/// Both rings are moved by the system, each through its own stretch of time, so nothing has to wake up for it.
struct LiveMark: View {
    let start: Date, end: Date, zoom: Bool, phase: LivePhase, size: CGFloat
    var body: some View {
        if phase == .soon {
            ZStack {
                ring(3600, Color(rgb: 0x26DCCD)); ring(600, Ink.gold)
                PlaceArt(zoom: zoom, size: size * 0.52)
            }.frame(width: size, height: size).environment(\.layoutDirection, .leftToRight)
        } else {
            LiveStopwatch(start: start, end: end, phase: phase, size: size * 1.12, time: false)
        }
    }
    private func ring(_ last: Double, _ tone: Color) -> some View {
        ProgressView(timerInterval: start.addingTimeInterval(-last)...start, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).progressViewStyle(.circular).tint(tone)
    }
}

/// During a lesson. The system itself advances the ring and the digits.
struct LiveStopwatch: View {
    let start: Date, end: Date, phase: LivePhase, size: CGFloat, time: Bool
    var digits: CGFloat = 0.165
    var body: some View {
        Stopwatch(size: size) {
            if phase == .running || phase == .ask {
                ProgressView(timerInterval: start...max(end, start), countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.circular).tint(watchOrange)
            }
        } label: {
            if !time && phase == .overtime { Image(systemName: "plus").font(.system(size: size * 0.2, weight: .black)).foregroundStyle(watchOrange) }
            if !time && phase == .waiting { Image(systemName: "hourglass").font(.system(size: size * 0.2, weight: .black)).foregroundStyle(watchPurple) }
            if time {
                if phase == .running {
                    Text(timerInterval: start...max(end, start), countsDown: true).monospacedDigit().multilineTextAlignment(.center)
                        .font(.he(size * digits, .black)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(watchPurple)
                } else if phase == .overtime {
                    VStack(spacing: -2) {
                        He("מעבר לזמן").font(.he(size * 0.075, .bold))
                        LiveTimer(start: start, end: end, phase: phase).multilineTextAlignment(.center).font(.he(size * digits, .black)).lineLimit(1).minimumScaleFactor(0.5)
                    }.foregroundStyle(watchPurple)
                } else { Image(systemName: "checkmark").font(.system(size: size * 0.2, weight: .black)).foregroundStyle(watchPurple) }
            }
        }
    }
}

let liveOrange = Color(rgb: 0xFF8A62)

struct LiveTimer: View {
    let start: Date, end: Date, phase: LivePhase
    /// Off in the smallest places: 77:30 is shorter than 1:17:30
    var hours = true
    var body: some View {
        switch phase {
        case .soon: Text(timerInterval: min(Date(), start)...start, countsDown: true, showsHours: hours).monospacedDigit()
        case .ask, .running: Text(timerInterval: start...max(end, start), countsDown: true, showsHours: hours).monospacedDigit()
        // Forward: how late it begins, or how long it goes on beyond its time
        case .waiting: Text(timerInterval: start...start.addingTimeInterval(4 * 3600), countsDown: false, showsHours: hours).monospacedDigit()
        case .overtime: Text(timerInterval: end...end.addingTimeInterval(4 * 3600), countsDown: false, showsHours: hours).monospacedDigit()
        case .over: He("הסתיים")
        }
    }
    static func label(_ p: LivePhase) -> String {
        switch p { case .soon: "מתחיל בעוד"; case .ask: "התחלתם?"; case .waiting: "עוד לא התחיל"; case .running: "נותרו לסיום"; case .overtime: "מעבר לזמן"; case .over: "השיעור" }
    }
    static func tone(_ p: LivePhase, _ color: Color) -> Color { p == .soon ? color : p == .overtime || p == .waiting ? Ink.gold : liveOrange }
}
