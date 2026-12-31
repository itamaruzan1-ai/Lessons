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
        for l in g.items { for d in [l.start, l.end, l.start.addingTimeInterval(-12 * 3600 + 1)] where d > now { at.insert(d) } }
        let midnight = Calendar.current.startOfDay(for: now)
        for i in 1...7 { at.insert(midnight.addingTimeInterval(Double(i) * 86400 + 5)) }
        done(Timeline(entries: at.sorted().prefix(40).map { Entry(date: $0, g: g) }, policy: .atEnd))
    }
}

private struct Hebrew: ViewModifier {
    func body(content: Content) -> some View { content.environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL")) }
}

private func link(_ e: Entry) -> URL? {
    let l = e.g.current(e.date) ?? e.g.next(e.date)
    return URL(string: l.map { "uzanlessons://lesson/" + $0.id } ?? "uzanlessons://home")
}

struct NextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next", provider: Provider()) { NextView(e: $0).modifier(Hebrew()).widgetURL(link($0)) }
            .configurationDisplayName("השיעור הבא").description("ספירה לאחור לשיעור הקרוב")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

private struct NextView: View {
    @Environment(\.widgetFamily) private var family
    let e: Entry
    var body: some View {
        let run = e.g.current(e.date), l = run ?? e.g.next(e.date)
        switch family {
        case .accessoryInline:
            He(l.map { "\($0.name) \(Day.near(Day.key($0.start), now: e.date)) \(Day.time($0.start))" } ?? "אין שיעורים קרובים").containerBackground(.clear, for: .widget)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                if let l {
                    if run != nil {
                        ProgressView(timerInterval: l.start...l.end, countsDown: true, label: { EmptyView() }, currentValueLabel: { Image(systemName: l.zoom ? "video.fill" : "house.fill") }).progressViewStyle(.circular)
                    } else { VStack(spacing: -2) { Image(systemName: l.zoom ? "video.fill" : "house.fill").font(.system(size: 13)); He(Day.time(l.start)).font(.he(15, .bold)).minimumScaleFactor(0.7) } }
                } else { Image(systemName: "calendar") }
            }.containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                if let l {
                    He(run != nil ? "עכשיו, עד \(Day.time(l.end))" : "\(Day.near(Day.key(l.start), now: e.date)) \(Day.time(l.start)) · \(l.zoom ? "זום" : "בבית")").font(.he(13))
                    He(l.name).font(.he(18, .bold)).lineLimit(1).widgetAccentable()
                    let to = run != nil ? l.end : l.start
                    if to.timeIntervalSince(e.date) < 12 * 3600 { Text(timerInterval: e.date...max(to, e.date), countsDown: true).font(.he(14)).monospacedDigit() }
                } else { He("אין שיעורים קרובים").font(.he(15, .bold)) }
            }.frame(maxWidth: .infinity, alignment: .leading).containerBackground(.clear, for: .widget)
        default:
            NextFace(g: e.g, now: e.date, wide: family == .systemMedium).environment(\.colorScheme, .dark).containerBackground(for: .widget) { WidgetNight() }
        }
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
    var body: some View { DayFace(g: e.g, now: e.date, rows: family == .systemLarge ? 6 : 2).environment(\.colorScheme, .dark).containerBackground(for: .widget) { WidgetNight() } }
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
            let a = c.attributes, from = a.from(c.state), to = a.to(c.state), p = a.phase(c.state, stale: c.isStale)
            LiveCard(name: a.name, place: a.place, start: from, end: to, color: Tint.bright(a.color), zoom: a.place == "זום", phase: p) { buttons(a, c.state, p) }
                .modifier(Hebrew()).activityBackgroundTint((p == .soon ? Tint.deep(a.color) : Color(rgb: 0x110B52)).opacity(0.88)).activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "uzanlessons://lesson/" + a.lesson))
        } dynamicIsland: { c in
            let a = c.attributes, from = a.from(c.state), to = a.to(c.state), p = a.phase(c.state, stale: c.isStale), tint = Tint.bright(a.color)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Group {
                        if p == .soon { PlaceArt(zoom: a.place == "זום", size: 38).frame(width: 46, height: 52) } else { LiveStopwatch(start: from, end: to, phase: p, size: 58, time: false) }
                    }.padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(spacing: -1) {
                        He(p == .soon ? "מתחיל בעוד" : p == .running ? "נותרו לסיום" : "השיעור").font(.he(12, .medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8)
                        LiveTimer(start: from, end: to, phase: p).font(.he(27, .black)).multilineTextAlignment(.center).foregroundStyle(p == .soon ? tint : liveOrange).lineLimit(1).minimumScaleFactor(0.6)
                    }.frame(width: 94, height: 56)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        He(a.name).font(.he(20, .black)).lineLimit(1).minimumScaleFactor(0.7)
                        He(Day.range(from, to)).font(.he(16, .bold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                    }.modifier(Hebrew())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 9) { if p == .soon { LiveBar(start: from, end: to, phase: p, color: tint) }; buttons(a, c.state, p) }.padding(.top, 4).modifier(Hebrew())
                }
            } compactLeading: {
                if p == .soon { PlaceArt(zoom: a.place == "זום", size: 24) } else { LiveStopwatch(start: from, end: to, phase: p, size: 27, time: false) }
            } compactTrailing: {
                LiveTimer(start: from, end: to, phase: p, hours: false).font(.he(15, .black)).multilineTextAlignment(.center).foregroundStyle(p == .soon ? tint : liveOrange).lineLimit(1).minimumScaleFactor(0.7).frame(width: 52)
            } minimal: {
                // Beside music only this small circle is left, so the time comes before any picture
                if p == .over { Image(systemName: "checkmark").font(.system(size: 13, weight: .black)).foregroundStyle(liveOrange) }
                else { LiveTimer(start: from, end: to, phase: p, hours: false).font(.he(13, .black)).multilineTextAlignment(.center).foregroundStyle(p == .soon ? tint : liveOrange).lineLimit(1).minimumScaleFactor(0.7).frame(width: 38) }
            }.keylineTint(tint).widgetURL(URL(string: "uzanlessons://lesson/" + a.lesson))
        }
    }

    @ViewBuilder private func buttons(_ a: LessonAttributes, _ s: LessonAttributes.ContentState, _ p: LivePhase) -> some View {
        HStack(spacing: 7) {
            if p != .over, !a.zoom.isEmpty, let u = URL(string: a.zoom) {
                Link(destination: u) {
                    Group { if p == .soon { Label("פתח זום", systemImage: "video.fill").frame(maxWidth: .infinity) } else { Image(systemName: "video.fill").frame(width: 42) } }
                        .font(.he(15, .bold)).frame(minHeight: 36).background(.white.opacity(0.16), in: Capsule())
                }.accessibilityLabel("פתח זום")
            }
            // Money is asked about only after the end
            if p == .running { Button(intent: LiveTimeIntent(a.lesson, "end")) { face("סיים שיעור", .white, .white.opacity(0.16)) }.buttonStyle(.plain) }
            if p == .over && s.paid != true { Button(intent: LivePaidIntent(a.lesson)) { face("שולם", Color(rgb: 0x0B1220), Color(rgb: 0x1FDCC4)) }.buttonStyle(.plain) }
            if p != .soon { Button(intent: LiveTimeIntent(a.lesson, "more")) { face("עוד 15 דק׳", .white, .white.opacity(0.16)) }.buttonStyle(.plain) }
        }
    }
    private func face(_ t: String, _ ink: Color, _ fill: Color) -> some View {
        He(t).font(.he(15, .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 36).background(fill, in: Capsule())
    }
}
