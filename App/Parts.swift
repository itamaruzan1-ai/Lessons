import SwiftUI

struct PressStyle: ButtonStyle {
    /// For a button whose action has a vibration of its own
    var quiet = false
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed && !still ? 0.96 : 1).opacity(c.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.22), value: c.isPressed)
            .onChange(of: c.isPressed) { if c.isPressed && !quiet { Buzz.shared.play(.tick) } }
    }
}

struct Card<C: View>: View {
    var pad: CGFloat = 16
    var tint: Color?
    @ViewBuilder var content: C
    var body: some View {
        content.padding(pad).frame(maxWidth: .infinity, alignment: .leading).panel(tint)
    }
}

struct Chip: View {
    let text: String, on: Bool, action: () -> Void
    var body: some View {
        Button(action: action) {
            He(text).font(.he(16, on ? .bold : .regular)).lineLimit(1)
                .padding(.horizontal, 16).frame(minHeight: 42)
                .background(on ? Ink.accent : Ink.card2, in: Capsule()).foregroundStyle(on ? Ink.onAccent : Ink.text)
        }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Segmented choice with a sliding thumb
struct Choice<T: Hashable>: View {
    @Binding var value: T
    let options: [(T, String)]
    var art: [T: String] = [:]
    var quiet = false
    @Namespace private var space
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { v, title in
                Button { if value != v && !quiet { Buzz.shared.play(.tick) }; withAnimation(.snappy(duration: 0.28)) { value = v } } label: {
                    HStack(spacing: 7) {
                        if let a = art[v] { Image(a).resizable().scaledToFit().frame(width: 26, height: 26) }
                        He(title).font(.he(16, value == v ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                        .foregroundStyle(value == v ? Ink.text : Ink.mute)
                        .frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
                        .background { if value == v { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.accent.opacity(0.24)).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Ink.accent.opacity(0.75), lineWidth: 1.5)).matchedGeometryEffect(id: "thumb", in: space) } }
                }.buttonStyle(.plain).accessibilityAddTraits(value == v ? .isSelected : [])
            }
        }
        .padding(3).background(Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

struct Big: View {
    let title: String, icon: String?, tint: Color, on: Color, quiet: Bool, action: () -> Void
    init(_ title: String, icon: String? = nil, tint: Color = Ink.accent, on: Color = Ink.onAccent, quiet: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.tint = tint; self.on = on; self.quiet = quiet; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { if let icon { Image(systemName: icon) }; He(title) }
                .font(.he(18, .bold)).frame(maxWidth: .infinity, minHeight: 54)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)))
                .foregroundStyle(on)
        }.buttonStyle(PressStyle(quiet: quiet))
    }
}

struct Field: View {
    let title: String
    @Binding var text: String
    var keys: UIKeyboardType = .default
    var ltr = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            He(title).font(.he(14)).foregroundStyle(Ink.mute)
            Group {
                if keys == .decimalPad { PriceInput(text: $text) }
                else {
                    Input(text: $text, keys: keys, ltr: ltr).padding(.horizontal, 14).frame(minHeight: 50)
                        .background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
            }
                .accessibilityLabel(title)
        }
    }
}

struct Label2: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { He(t).font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
}

/// The student's own colour, with the soft light of the illustrations
struct Avatar: View {
    @EnvironmentObject var store: Store
    let id: String
    var size: CGFloat = 44
    var body: some View {
        let s = store.doc.student(id)
        Clay(letter: String((s?.name ?? "?").prefix(1)), tone: Int(s?.tone ?? "") ?? 0, size: size)
    }
}
struct Clay: View {
    let letter: String, tone: Int, size: CGFloat
    var body: some View {
        let c = Color(rgb: Ink.tones[abs(tone) % Ink.tones.count])
        He(letter).font(.he(size * 0.46 / Face.scale, .black)).foregroundStyle(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            .frame(width: size, height: size)
            .background {
                Circle().fill(c.gradient.shadow(.inner(color: .black.opacity(0.32), radius: size * 0.09, y: -size * 0.06)).shadow(.inner(color: .white.opacity(0.55), radius: size * 0.05, y: size * 0.045)))
                    .shadow(color: c.opacity(0.35), radius: size * 0.1, y: size * 0.06)
            }.accessibilityHidden(true)
    }
}

/// The deep coloured card that opens a screen: a number, a line, and one illustration
struct Banner: View {
    let title: String, value: String, sub: String, art: String
    var fill = Ink.night
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                He(title).font(.he(15, .medium)).foregroundStyle(.white.opacity(0.88))
                He(value).font(.he(33, .black)).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                He(sub).font(.he(14)).foregroundStyle(.white.opacity(0.88)).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(art).resizable().scaledToFit().frame(width: 104, height: 96).shadow(color: .black.opacity(0.35), radius: 10, y: 7).accessibilityHidden(true)
        }
        .foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: .infinity)
        .background(fill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
        .shadow(color: Color(rgb: 0x05061A).opacity(0.28), radius: 14, y: 7)
    }
}

extension LessonStatus {
    var color: Color { switch self { case .paid: Ink.green; case .unpaid: Ink.coral; case .soon: Ink.mute; case .canceled: Ink.line } }
    var title: String { switch self { case .paid: "שולם"; case .unpaid: "לא שולם"; case .soon: "צפוי"; case .canceled: "בוטל" } }
}

/// Hour first, then the name. Colour says one thing only: green is paid, red is waiting for payment.
struct LessonRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let l: Lesson
    var showDate = false
    var named = true

    private var detail: String {
        var p = [String]()
        if showDate { p.append(l.hours) }
        p.append(l.isZoom ? "זום" : "בבית")
        if l.fm && !l.cx { p.append("מפגש ראשון") }
        if l.cx { p.append("בוטל") } else if l.taught != 60 { p.append(Day.long(l.taught)) }
        if l.paid && !l.cx && !l.method.isEmpty { p.append(l.method) }
        return p.joined(separator: " · ")
    }

    var body: some View {
        let st = store.status(l)
        HStack(spacing: 10) {
            Button { ui.sheet = .lesson(l.id) } label: {
                HStack(spacing: 12) {
                    VStack(spacing: 0) {
                        He(showDate ? Day.short(l.date) : l.time).font(.he(20, .black)).foregroundStyle(l.cx ? Ink.mute : Ink.text)
                        He(showDate ? "יום \(Day.letters[Day.weekday(l.date)])" : l.endTime).font(.he(14)).foregroundStyle(Ink.mute)
                    }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 60 * max(1, Face.scale))
                    Capsule().fill(st == .soon ? Ink.line : st.color).frame(width: 4, height: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        if named { He(store.name(l)).font(.he(18, .bold)).foregroundStyle(Ink.text).strikethrough(l.cx).lineLimit(1) }
                        HStack(spacing: 5) {
                            PlaceArt(zoom: l.isZoom, size: 20)
                            He(detail).font(.he(14)).lineLimit(1).minimumScaleFactor(0.8)
                        }.foregroundStyle(Ink.mute)
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(PressStyle())
            if st == .unpaid {
                Button { ui.sheet = .pay(l.id) } label: {
                    He(store.due(l) > 0 ? (store.received(l) > 0 ? "נשאר \(Money.shekel(store.due(l)))" : "שולם? \(Money.shekel(store.due(l)))") : "שולם?").font(.he(15, .bold)).lineLimit(1)
                        .padding(.horizontal, 13).frame(minHeight: 44).background(Ink.coral.opacity(0.17), in: Capsule()).foregroundStyle(Ink.coral)
                }.buttonStyle(PressStyle()).accessibilityLabel("סימון כשולם")
            } else if st == .paid {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    if store.received(l) > 0 { He(Money.shekel(store.received(l))) }
                }.font(.he(15, .bold)).foregroundStyle(Ink.green).accessibilityLabel("שולם")
            }
        }
        .padding(.vertical, 11).padding(.leading, 8).padding(.trailing, 13)
        .panel(radius: 18)
        .opacity(l.cx ? 0.65 : 1)
        .contextMenu {
            Button { ui.sheet = .lesson(l.id) } label: { Label("עריכה", systemImage: "pencil") }
            Button { ui.sheet = .repeatLesson(l.id) } label: { Label("קביעת שיעור דומה", systemImage: "plus.square.on.square") }
            if let u = Phone.whatsapp(store.doc.student(l.sid)?.anyPhone ?? "") { Link(destination: u) { Label("וואטסאפ", systemImage: "message") } }
            if st == .unpaid || st == .soon { Button { ui.sheet = .pay(l.id) } label: { Label("רישום תשלום", systemImage: "checkmark.circle") } }
        }
    }
}

/// The official WhatsApp glyph from its brand kit, or a system symbol
struct Glyph: View {
    let name: String, size: CGFloat
    var body: some View {
        if name == "whatsapp" { Image("whatsapp").renderingMode(.template).resizable().scaledToFit().frame(width: size * 1.25, height: size * 1.25) }
        else { Image(systemName: name).font(.system(size: size, weight: .semibold)) }
    }
}

struct IconLink: View {
    let url: URL, icon: String, tint: Color, label: String
    var body: some View {
        Link(destination: url) {
            Glyph(name: icon, size: 16).foregroundStyle(.white).frame(width: 40, height: 40).background(tint.gradient, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(PressStyle()).accessibilityLabel(label)
    }
}

struct Empty: View {
    var icon = "", art = ""
    let title: String, text: String
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(spacing: 8) {
            Group {
                if art.isEmpty { Image(systemName: icon).font(.system(size: 42, weight: .medium)).foregroundStyle(Ink.accent) }
                else { Image(art).resizable().scaledToFit().frame(width: 172, height: 172).shadow(color: .black.opacity(0.25), radius: 14, y: 10) }
            }.offset(y: up ? -5 : 3).accessibilityHidden(true)
            He(title).font(.he(20, .bold))
            He(text).font(.he(15)).foregroundStyle(Ink.mute).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 34)
            .onAppear { guard !still else { return }; withAnimation(.easeInOut(duration: 1.8).repeatForever()) { up = true } }
    }
}

/// Rows come in one after another when a screen opens
struct Rise: ViewModifier {
    let order: Int
    @State private var shown = Store.demo
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown || still ? 0 : 16)
            .onAppear { withAnimation(.spring(duration: 0.45, bounce: 0.18).delay(Double(min(order, 9)) * 0.035)) { shown = true } }
    }
}
/// The plus of the bar, small, for text that speaks about it
struct PlusSign: View {
    let size: CGFloat
    var body: some View {
        Image(systemName: "plus").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white).frame(width: size, height: size)
            .background(Ink.plus, in: Circle()).overlay(Circle().strokeBorder(.white.opacity(0.35)))
    }
}

/// The secondary action: clear glass-like teal, quieter than the plus
struct TealPill: ViewModifier {
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content.foregroundStyle(Ink.text)
            .background(Ink.green.opacity(0.22), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Ink.green.opacity(0.75), lineWidth: 1.2))
    }
}

/// Title and close stay on top, the main button stays at the bottom, above the keyboard
struct Pinned<Bottom: View>: ViewModifier {
    let title: String, sub: String, close: () -> Void
    @ViewBuilder var bottom: Bottom
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) { He(title).font(.he(23, .black)); if !sub.isEmpty { He(sub).font(.he(15, .bold)).foregroundStyle(Ink.green).lineLimit(1) } }
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.mute).frame(width: 44, height: 44).background(Ink.card2, in: Circle()) }.buttonStyle(PressStyle()).accessibilityLabel("סגור")
                }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 10).background(Ink.bg.opacity(0.97)).animation(.snappy(duration: 0.25), value: sub)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottom.padding(.horizontal, 20).padding(.vertical, 10).background(LinearGradient(colors: [Ink.bg.opacity(0), Ink.bg.opacity(0.96), Ink.bg], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            }
    }
}

extension View { func rise(_ n: Int) -> some View { modifier(Rise(order: n)) } }

/// A full tick, a ring and confetti when a lesson is marked as paid
struct Celebration: View {
    let text: String, sub: String
    @State private var t0 = Date()
    @State fileprivate var ring: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) fileprivate var still

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            if !still {
                TimelineView(.animation) { tl in
                    Canvas { g, size in confetti(&g, size, tl.date.timeIntervalSince(t0)) }
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            VStack(spacing: 14) {
                Image("paid").resizable().scaledToFit().frame(width: 150, height: 150)
                    .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
                    .scaleEffect(0.35 + 0.65 * ring).shadow(color: watchOrange.opacity(0.45 * ring), radius: 22, y: 8)
                He(text).font(.he(26, .black))
                He(sub).font(.he(16)).foregroundStyle(.white.opacity(0.85))
            }.foregroundStyle(.white).padding(30).background(Ink.night, in: RoundedRectangle(cornerRadius: 32, style: .continuous)).shadow(color: .black.opacity(0.35), radius: 30, y: 12)
        }
        .onAppear {
            Buzz.shared.play(.paid)
            withAnimation(.spring(duration: 0.85, bounce: 0.28)) { ring = 1 }
        }
    }
}

extension Celebration {
    fileprivate var turn: Double { still ? 0 : Double(ring - 1) * 540 }
    private static let colors: [Color] = [Color(rgb: 0x00D9C0), Color(rgb: 0xFF5A2B), Color(rgb: 0x5B3BE0), Color(rgb: 0xFBF0E3), Color(rgb: 0xFFC04D)]
    fileprivate func confetti(_ g: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let piece = Path(roundedRect: CGRect(x: -4, y: -6, width: 8, height: 12), cornerRadius: 2)
        for i in 0..<46 {
            let a: Double = Double(i) * 2.399
            let v: Double = 190 + Double((i * 53) % 190)
            let spread: Double = cos(a) * v * min(t, 2.2) * 0.85
            let fall: Double = sin(a) * v * t * 0.8 + 330 * t * t
            let spin: Double = t * (3 + Double(i % 5)) + a
            var c = g
            c.opacity = max(0, 1 - t / 1.6)
            c.translateBy(x: size.width / 2 + CGFloat(spread), y: size.height / 2 - 40 + CGFloat(fall))
            c.rotate(by: .radians(spin))
            c.fill(piece, with: .color(Celebration.colors[i % 5]))
        }
    }
}

/// The small sign beside the greeting, from the same art and the same hours as the sky below it
struct HourSign: View {
    let hour: Double
    var body: some View {
        let low = hour >= 17 && hour < 19.5, early = hour >= 5 && hour < 12, noon = hour >= 12 && hour < 17
        ZStack {
            if early || noon { Image("sun").resizable().scaledToFit().frame(width: early ? 32 : 36, height: early ? 32 : 36).offset(x: early ? 3 : 0, y: early ? -3 : 0) }
            else if low { Image("sun-low").resizable().scaledToFit().frame(width: 32, height: 32).offset(y: -2) }
            else { Image("moon").resizable().scaledToFit().frame(width: 34, height: 34).shadow(color: Color(rgb: 0xFFE9B0).opacity(0.45), radius: 6) }
            if early { Image("cloud-2").resizable().scaledToFit().frame(width: 38).offset(x: -5, y: 9) }
            if low { Image("cloud-2").resizable().scaledToFit().frame(width: 42).colorMultiply(Color(rgb: 0xFFB0CC)).offset(y: 10) }
        }.frame(width: 40, height: 40).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

/// The illustrator's sky of the current hour, in layers: the empty sky, sun or moon, and clouds that sail each at its own pace
struct Sky: View {
    let hour: Double
    @Environment(\.accessibilityReduceMotion) private var still

    private struct Look { var sky: String, body: String, size: Double, tint: Color, glow: Color, night = false }
    private var look: Look {
        switch hour {
        case 5..<8: return Look(sky: "sky-morning", body: "sun-low", size: 54, tint: Color(rgb: 0xFFDCE8), glow: Color(rgb: 0xFFC27A))
        case 8..<17: return Look(sky: "sky-day", body: "sun", size: 70, tint: .white, glow: Color(rgb: 0xFFE27A))
        case 17..<19.5: return Look(sky: "sky-evening", body: "sun-low", size: 54, tint: Color(rgb: 0xFFB0CC), glow: Color(rgb: 0xFF8A4D))
        default: return Look(sky: "sky-night", body: "moon", size: 50, tint: Color(rgb: 0x9C92E0), glow: Color(rgb: 0xFFE9B0), night: true)
        }
    }
    /// Small and high, so that the sun stays in view and the ring stays clear.
    /// name, width, height on the card, seconds for one crossing, starting point, strength
    private static let clouds: [(String, Double, Double, Double, Double, Double)] = [("cloud-3", 58, 62, 105, 0.72, 1), ("cloud-2", 92, 20, 140, 0.2, 1), ("cloud-1", 116, 40, 185, 0.5, 1), ("cloud-1", 200, 112, 260, 0.52, 0.2)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still || Store.demo)) { tl in
            Canvas { g, s in draw(&g, s, still || Store.demo ? 0 : tl.date.timeIntervalSinceReferenceDate) }
        }.environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }

    private func draw(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let k = look
        let sky = g.resolve(Image(k.sky)), fill = max(s.width / sky.size.width, s.height / sky.size.height)
        g.draw(sky, in: CGRect(x: 0, y: 0, width: sky.size.width * fill * 1.35, height: sky.size.height * fill * 1.35))
        if k.night {
            for i in 0..<34 {
                let x: CGFloat = CGFloat((i * 97) % 101) / 101 * s.width
                let y: CGFloat = CGFloat((i * 61) % 89) / 89 * s.height * 0.75
                let r: CGFloat = 0.7 + CGFloat(i % 3) * 0.45
                let glow: Double = 0.4 + 0.35 * sin(t * (0.9 + Double(i % 4) * 0.3) + Double(i))
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(glow)))
            }
        }
        let float: Double = k.night ? sin(t * 0.5) * 3 : 0
        let c = CGPoint(x: 142, y: 46 + float)
        let halo: Double = k.size * (0.95 + 0.07 * sin(t * 0.8))
        g.fill(Path(ellipseIn: CGRect(x: c.x - halo, y: c.y - halo, width: halo * 2, height: halo * 2)),
               with: .radialGradient(Gradient(colors: [k.glow.opacity(0.5), k.glow.opacity(0)]), center: c, startRadius: 0, endRadius: halo))
        // Clouds fade out before they reach the words on the right
        let from: Double = -120, to: Double = min(Double(s.width) * 0.72, 330)
        // Only the smallest one passes in front of the sun
        for (name, w, y, time, begin, strength) in Sky.clouds.reversed() {
            let part: Double = (t / time + begin).truncatingRemainder(dividingBy: 1)
            let x: Double = from + (to - from) * part
            var one = g
            one.opacity = strength * min(1, max(0, (1 - part) / 0.25))
            one.addFilter(.colorMultiply(k.tint))
            paint(&one, name, width: w, at: CGPoint(x: x, y: y + sin(t * 0.35 + begin * 9) * 2))
            if name == "cloud-2" { body(g, k, c, t) }
        }
    }
    private func body(_ g: GraphicsContext, _ k: Look, _ c: CGPoint, _ t: Double) {
        var b = g
        b.translateBy(x: c.x, y: c.y)
        if k.body == "sun" { b.rotate(by: .degrees(t.truncatingRemainder(dividingBy: 120) * 3)) }
        paint(&b, k.body, width: k.size, at: .zero)
    }
    private func paint(_ g: inout GraphicsContext, _ name: String, width: Double, at p: CGPoint) {
        let i = g.resolve(Image(name)), h = width * i.size.height / i.size.width
        g.draw(i, in: CGRect(x: p.x - width / 2, y: p.y - h / 2, width: width, height: h))
    }
}
