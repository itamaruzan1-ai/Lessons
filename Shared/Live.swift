import SwiftUI
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
import AppIntents

struct LessonAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Set when the app itself updated the activity after the lesson began.
        /// Otherwise the system redraws it at the stale date, which is the start of the lesson.
        var began = false
        /// The times as they are now, when they differ from the plan
        var start: Date?, end: Date?
        var paid: Bool?
    }
    var lesson: String
    var name: String
    var place: String
    var zoom: String
    var start: Date
    var end: Date
    var color: UInt32
}

extension LessonAttributes {
    func from(_ s: ContentState) -> Date { s.start ?? start }
    func to(_ s: ContentState) -> Date { max(s.end ?? end, from(s)) }
    func phase(_ s: ContentState, stale: Bool) -> LivePhase { s.began ? (stale ? .over : .running) : (stale ? .running : .soon) }
}

/// "שולם" on the lock screen and in the Dynamic Island. Runs in the app's own process.
struct LivePaidIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "סימון שיעור כשולם"
    static var isDiscoverable = false
    @Parameter(title: "שיעור") var lesson: String
    init() {}
    init(_ id: String) { lesson = id }
    static var run: ((String) async -> Void)?
    func perform() async throws -> some IntentResult {
        await LivePaidIntent.run?(lesson)
        return .result()
    }
}

/// "סיים שיעור" and "עוד 15 דק׳"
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

enum LivePhase { case soon, running, over }

/// The countdown card, as shown on the lock screen
struct LiveCard<Buttons: View>: View {
    let name: String, place: String, start: Date, end: Date, color: Color, zoom: Bool, phase: LivePhase
    @ViewBuilder var buttons: Buttons

    var body: some View {
        Group {
            if phase == .soon {
                VStack(spacing: 11) {
                    HStack(spacing: 12) {
                        PlaceArt(zoom: zoom, size: 40)
                        title
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 0) {
                            He("מתחיל בעוד").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.85))
                            LiveTimer(start: start, end: end, phase: phase).font(.he(28, .black)).foregroundStyle(liveTeal).multilineTextAlignment(.trailing).frame(maxWidth: 112, alignment: .trailing)
                        }
                    }
                    LiveBar(start: start, end: end, phase: phase, color: color)
                    buttons
                }
            } else {
                VStack(spacing: 8) {
                    // The number stands beside the stopwatch, where it can be large
                    HStack(spacing: 10) {
                        LiveStopwatch(start: start, end: end, phase: phase, size: 70, time: phase == .over)
                        title
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: -2) {
                            He(phase == .over ? "השיעור הסתיים" : "נותרו לסיום").font(.he(13, .medium)).foregroundStyle(.white.opacity(0.85))
                            if phase == .running { LiveTimer(start: start, end: end, phase: phase).font(.he(38, .black)).foregroundStyle(liveOrange).multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 124, alignment: .trailing) }
                        }
                    }
                    buttons
                }
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, phase == .soon ? 14 : 10)
    }
    private var title: some View {
        VStack(alignment: .leading, spacing: 1) {
            He(name).font(.he(21, .black)).lineLimit(1).minimumScaleFactor(0.7)
            He(Day.range(start, end)).font(.he(17, .bold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).fixedSize()
        }
    }
}

/// During a lesson. The system itself advances the ring and the digits.
struct LiveStopwatch: View {
    let start: Date, end: Date, phase: LivePhase, size: CGFloat, time: Bool
    var body: some View {
        Stopwatch(size: size) {
            if phase == .running {
                ProgressView(timerInterval: start...max(end, start), countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.circular).tint(watchOrange)
            }
        } label: {
            if time {
                if phase == .running {
                    Text(timerInterval: start...max(end, start), countsDown: true).monospacedDigit().multilineTextAlignment(.center)
                        .font(.he(size * 0.165, .black)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(watchPurple)
                } else { Image(systemName: "checkmark").font(.system(size: size * 0.2, weight: .black)).foregroundStyle(watchPurple) }
            }
        }
    }
}

let liveTeal = Color(rgb: 0x3DEBD5), liveOrange = Color(rgb: 0xFF8A62)

struct LiveTimer: View {
    let start: Date, end: Date, phase: LivePhase
    /// Off in the smallest places: 77:30 is shorter than 1:17:30
    var hours = true
    var body: some View {
        switch phase {
        case .soon: Text(timerInterval: min(Date(), start)...start, countsDown: true, showsHours: hours).monospacedDigit()
        case .running: Text(timerInterval: start...max(end, start), countsDown: true, showsHours: hours).monospacedDigit()
        case .over: He("הסתיים")
        }
    }
}

struct LiveBar: View {
    let start: Date, end: Date, phase: LivePhase, color: Color
    var body: some View {
        switch phase {
        case .soon: ProgressView(timerInterval: min(Date(), start)...start, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() }).tint(color)
        case .running: ProgressView(timerInterval: start...max(end, start), countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).tint(color)
        case .over: ProgressView(value: 1).tint(color)
        }
    }
}
