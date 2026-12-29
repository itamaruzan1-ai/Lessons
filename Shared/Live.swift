import SwiftUI
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
import AppIntents

struct LessonAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Set when the app itself updated the activity after the lesson began.
        /// Otherwise the system redraws it at the stale date, which is the start of the lesson.
        var began = false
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
#endif

enum LivePhase { case soon, running, over }

/// The countdown card, as shown on the lock screen
struct LiveCard<Buttons: View>: View {
    let name: String, place: String, start: Date, end: Date, color: Color, zoom: Bool, phase: LivePhase
    @ViewBuilder var buttons: Buttons

    var body: some View {
        Group {
            if phase == .soon {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        PlaceArt(zoom: zoom, size: 48)
                        title
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 0) {
                            He("מתחיל בעוד").font(.he(12)).foregroundStyle(.white.opacity(0.75))
                            LiveTimer(start: start, end: end, phase: phase).font(.he(26, .bold)).multilineTextAlignment(.trailing).frame(maxWidth: 104, alignment: .trailing)
                        }
                    }
                    LiveBar(start: start, end: end, phase: phase, color: color)
                    buttons
                }
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 0) {
                            He(phase == .over ? "השיעור הסתיים" : "שיעור עכשיו").font(.he(13, .medium)).foregroundStyle(Color(rgb: 0xFF8A62))
                            title
                        }
                        buttons
                    }
                    Spacer(minLength: 0)
                    LiveStopwatch(start: start, end: end, phase: phase, size: 108, time: true)
                }
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, phase == .soon ? 14 : 10)
    }
    private var title: some View {
        VStack(alignment: .leading, spacing: 1) {
            He(name).font(.he(20, .bold)).lineLimit(1)
            He("\(Day.range(start, end)) · \(place)").font(.he(14)).foregroundStyle(.white.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.8)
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

struct LiveTimer: View {
    let start: Date, end: Date, phase: LivePhase
    var body: some View {
        switch phase {
        case .soon: Text(timerInterval: min(Date(), start)...start, countsDown: true).monospacedDigit()
        case .running: Text(timerInterval: start...max(end, start), countsDown: true).monospacedDigit()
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
