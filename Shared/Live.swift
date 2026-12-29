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
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: zoom ? "video.fill" : "house.fill")
                    .font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(color.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.he(19, .bold)).lineLimit(1)
                    Text("\(Day.time(start))–\(Day.time(end)) · \(place)").font(.he(14)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(phase == .soon ? "מתחיל בעוד" : phase == .running ? "נגמר בעוד" : "השיעור")
                        .font(.he(12)).foregroundStyle(.white.opacity(0.75))
                    LiveTimer(start: start, end: end, phase: phase).font(.he(26, .bold))
                        .multilineTextAlignment(.trailing).frame(maxWidth: 104, alignment: .trailing)
                }
            }
            LiveBar(start: start, end: end, phase: phase, color: color)
            buttons
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

struct LiveTimer: View {
    let start: Date, end: Date, phase: LivePhase
    var body: some View {
        switch phase {
        case .soon: Text(timerInterval: min(Date(), start)...start, countsDown: true).monospacedDigit()
        case .running: Text(timerInterval: start...max(end, start), countsDown: true).monospacedDigit()
        case .over: Text("הסתיים")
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
