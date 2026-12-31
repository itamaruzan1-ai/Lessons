import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main
struct LessonsWidgets: WidgetBundle {
    var body: some Widget { NextWidget(); DayWidget(); WeekWidget(); LessonLive() }
}

struct Entry: TimelineEntry { let date: Date; let g: Glance }

struct Provider: TimelineProvider {
    var sample = Glance.sample
    func placeholder(in: Context) -> Entry { Entry(date: Date(), g: sample) }
    func getSnapshot(in c: Context, completion done: @escaping (Entry) -> Void) { done(Entry(date: Date(), g: Glance.load() ?? (c.isPreview ? sample : Glance()))) }
    func getTimeline(in: Context, completion done: @escaping (Timeline<Entry>) -> Void) {
        let now = Date(), g = Glance.load() ?? Glance()
        // Redraws exactly when something changes: a lesson starts or ends, or a new day begins
        var at: Set<Date> = [now]
        for l in g.items { for d in [l.start, l.end, l.end.addingTimeInterval(3600), l.end.addingTimeInterval(Doc.grace), l.end.addingTimeInterval(-600), l.start.addingTimeInterval(-12 * 3600 + 1), l.start.addingTimeInterval(-3600), l.start.addingTimeInterval(-600)] where d > now { at.insert(d) } }
        let midnight = Calendar.current.startOfDay(for: now)
        for i in 1...7 { at.insert(midnight.addingTimeInterval(Double(i) * 86400 + 5)) }
        // And the sky changes with the hour
        for i in 0...1 { for h in WidgetSky.turns { let d = midnight.addingTimeInterval((Double(i) * 24 + h) * 3600 + 1); if d > now { at.insert(d) } } }
        done(Timeline(entries: at.sorted().prefix(30).map { Entry(date: $0, g: g) }, policy: .atEnd))
    }
}

private struct Hebrew: ViewModifier {
    func body(content: Content) -> some View { content.environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")) }
}

private func link(_ e: Entry) -> URL? {
    let l = Moment(e.g, e.date).lesson
    return URL(string: l.map { "uzanlessons://lesson/" + $0.id } ?? "uzanlessons://home")
}

struct NextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next", provider: Provider()) { NextView(e: $0).modifier(Hebrew()).widgetURL(link($0)) }
            .configurationDisplayName("השיעור הבא").description("ספירה לאחור לשיעור הקרוב")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct NextView: View {
    @Environment(\.widgetFamily) private var family
    let e: Entry
    var body: some View {
        NextFace(g: e.g, now: e.date, wide: family == .systemMedium).environment(\.colorScheme, .dark).containerBackground(for: .widget) { WidgetSky(now: e.date, wide: family == .systemMedium, clear: Moment(e.g, e.date).isClear(e.date, family == .systemMedium)) }
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: Provider()) { DayView(e: $0).modifier(Hebrew()).widgetURL(URL(string: "uzanlessons://home")) }
            .configurationDisplayName("השיעורים של היום").description("הלו״ז של היום, או של היום הבא שיש בו שיעורים")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}
private struct DayView: View {
    @Environment(\.widgetFamily) private var family
    let e: Entry
    var body: some View { DayFace(g: e.g, now: e.date, big: family == .systemLarge).environment(\.colorScheme, .dark).containerBackground(for: .widget) { WidgetNight() } }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: Provider(sample: .sampleWeek)) { e in
            WeekFace(g: e.g, now: e.date).environment(\.colorScheme, .dark).containerBackground(for: .widget) { WidgetNight() }.modifier(Hebrew())
        }
        .configurationDisplayName("השבוע שלי").description("שבעה ימים במבט אחד: איזה יום עמוס ואיזה פנוי")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: Dynamic Island and lock screen

struct LessonLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LessonAttributes.self) { c in
            let a = c.attributes, s = c.state, p = a.phase(s, stale: c.isStale), zoom = a.online
            LiveCard(name: a.name, start: s.start, end: s.end, zoom: zoom, phase: p, next: s.next, close: s.close, sky: s.sky, color: a.color, sure: sure(s, p), meet: s.meet) { buttons(a, s, p) }
                .modifier(Hebrew()).activityBackgroundTint(Color(rgb: 0x14207A)).activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "uzanlessons://lesson/" + a.lesson))
        } dynamicIsland: { c in
            let a = c.attributes, s = c.state, p = a.phase(s, stale: c.isStale), zoom = a.online, tone = LiveTimer.tone(p)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { LiveMark(start: s.start, end: s.end, zoom: zoom, phase: p, size: p == .overtime ? 42 : 52, meet: s.meet).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(spacing: -1) {
                        if p != .ask { He(LiveTimer.label(p)).font(.he(12, .medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.7) }
                        timer(s, p, p == .ask ? 21 : 27, tone)
                    }.frame(width: 94, height: 56)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        He(a.name).font(.he(20, .black)).lineLimit(1).minimumScaleFactor(0.7)
                        He(Day.range(s.start, s.end)).font(.he(16, .bold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                    }.modifier(Hebrew())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 7) {
                        if let n = s.next, p == .running { LiveNext(text: n, close: s.close) }
                        if let t = sure(s, p) { He(t).font(.he(14, .bold)).foregroundStyle(Ink.gold).lineLimit(1).minimumScaleFactor(0.65) }
                        buttons(a, s, p)
                    }.padding(.top, 4).modifier(Hebrew())
                }
            } compactLeading: {
                if p == .soon { PlaceArt(zoom: zoom, size: 24, meet: s.meet) } else { LiveStopwatch(start: s.start, end: s.end, phase: p, size: 27, time: false) }
            } compactTrailing: {
                timer(s, p, 15, tone, hours: false).frame(width: 50)
            } minimal: {
                // Beside music only this small circle is left, so the time comes before any picture
                if p == .ask { LiveStopwatch(start: s.start, end: s.end, phase: p, size: 25, time: false) } else { timer(s, p, 13, tone, hours: false) }
            }.keylineTint(tone).widgetURL(URL(string: "uzanlessons://lesson/" + a.lesson))
        }
    }
    private func timer(_ s: LessonAttributes.ContentState, _ p: LivePhase, _ size: CGFloat, _ tone: Color, hours: Bool = true) -> some View {
        LiveTimer(start: s.start, end: s.end, phase: p, hours: hours).font(.he(size, .black)).multilineTextAlignment(.center).foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.6)
    }

    private func sure(_ s: LessonAttributes.ContentState, _ p: LivePhase) -> String? {
        guard p == .overtime, let n = s.sure else { return nil }
        return "\(n == 90 ? "לשעה וחצי" : "לשעתיים") יחפוף ל\(s.who ?? "שיעור הבא"). להאריך בכל זאת?"
    }

    @ViewBuilder private func buttons(_ a: LessonAttributes, _ s: LessonAttributes.ContentState, _ p: LivePhase) -> some View {
        HStack(spacing: 7) {
            switch p {
            case .soon:
                door(a, s)
                if s.early { act(a, "start", "התחל עכשיו", true) }
            case .ask: act(a, "start", "התחל עכשיו", true); act(a, "ontime", "התחלנו בזמן"); act(a, "notyet", "עוד לא")
            case .waiting: act(a, "start", "התחל עכשיו", true); if s.meet { door(a, s) }
            case .running:
                Button(intent: LiveTimeIntent(a.lesson, "end")) { face("סיים שיעור").overlay(Capsule().strokeBorder(Ink.teal, lineWidth: 1.3)) }.buttonStyle(.plain)
            case .grace: act(a, "end", "סיים עכשיו", true); act(a, "go", "ממשיכים?")
            case .overtime:
                if s.sure != nil { act(a, "yes", "להאריך", true); act(a, "no", "חזרה") } else {
                    VStack(spacing: 6) {
                        if s.length < 120 { HStack(spacing: 7) { ForEach([90, 120].filter { $0 > s.length }, id: \.self) { n in longer(a, s, n) } } }
                        HStack(spacing: 7) { act(a, "end", "סיים עכשיו", true, low: true); act(a, "planned", "סיימנו בזמן", low: true) }
                    }
                }
            case .over: EmptyView()
            }
        }
    }
    /// The meeting when there is one, and a chat until then. Through the app, which is the only place that a link here may open.
    @ViewBuilder private func door(_ a: LessonAttributes, _ s: LessonAttributes.ContentState) -> some View {
        if s.meet, let u = URL(string: "uzanlessons://join/" + a.lesson) { Link(destination: u) { face("הצטרף ל־Meet", art: "GoogleMeet") } }
        else if a.chat, let u = URL(string: "uzanlessons://chat/" + a.lesson) { Link(destination: u) { face("וואטסאפ", art: "whatsapp") } }
    }
    /// Until when it would go on, and a warning only on the choice that needs one
    private func longer(_ a: LessonAttributes, _ s: LessonAttributes.ContentState, _ n: Int) -> some View {
        let hit = s.blocked.contains(n)
        return Button(intent: LiveTimeIntent(a.lesson, "m\(n)")) {
            VStack(spacing: -2) {
                He(n == 90 ? "לשעה וחצי" : "לשעתיים").font(.he(15, .bold))
                He((hit ? "⚠️ " : "") + "עד \(Day.time(s.start.addingTimeInterval(Double(n) * 60)))").font(.he(12, .medium)).foregroundStyle(hit ? Ink.gold : .white.opacity(0.88))
            }.foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 5).frame(maxWidth: .infinity, minHeight: 38)
                .background(.white.opacity(0.16), in: Capsule()).overlay { if hit { Capsule().strokeBorder(Ink.gold.opacity(0.8), lineWidth: 1) } }
        }.buttonStyle(.plain).accessibilityLabel(hit ? "חופף ל\(s.who ?? "שיעור הבא")" : "")
    }
    private func act(_ a: LessonAttributes, _ id: String, _ t: String, _ main: Bool = false, low: Bool = false) -> some View {
        Button(intent: LiveTimeIntent(a.lesson, id)) { face(t, main, low: low) }.buttonStyle(.plain)
    }
    private func face(_ t: String, _ main: Bool = false, art: String = "", low: Bool = false) -> some View {
        HStack(spacing: 7) {
            if art == "whatsapp" { Image(art).renderingMode(.template).resizable().scaledToFit().frame(width: 19, height: 19) }
            else if !art.isEmpty { Image(art).resizable().scaledToFit().frame(width: 20, height: 20).padding(4).background(.white, in: Circle()) }
            He(t).font(.he(low ? 15 : 17, .bold))
        }.foregroundStyle(main ? Color(rgb: 0x0B1220) : .white).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: low ? 34 : 40)
            .background(main ? Color(rgb: 0x1FDCC4) : .white.opacity(0.16), in: Capsule())
    }
}
