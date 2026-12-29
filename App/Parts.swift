import SwiftUI

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed && !still ? 0.96 : 1).opacity(c.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.22), value: c.isPressed)
    }
}

struct Card<C: View>: View {
    var pad: CGFloat = 16
    @ViewBuilder var content: C
    var body: some View {
        content.padding(pad).frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Ink.line.opacity(0.6)))
    }
}

struct Chip: View {
    let text: String, on: Bool, action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.he(16, on ? .bold : .regular)).lineLimit(1)
                .padding(.horizontal, 16).frame(minHeight: 42)
                .background(on ? Ink.accent : Ink.card2, in: Capsule()).foregroundStyle(on ? Ink.onAccent : Ink.text)
        }.buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Segmented choice with a sliding thumb
struct Choice<T: Hashable>: View {
    @Binding var value: T
    let options: [(T, String)]
    @Namespace private var space
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { v, title in
                Button { withAnimation(.snappy(duration: 0.28)) { value = v } } label: {
                    Text(title).font(.he(16, value == v ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(value == v ? Ink.text : Ink.mute)
                        .frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
                        .background { if value == v { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.card).shadow(color: .black.opacity(0.18), radius: 4, y: 1).matchedGeometryEffect(id: "thumb", in: space) } }
                }.buttonStyle(.plain).accessibilityAddTraits(value == v ? .isSelected : [])
            }
        }
        .padding(3).background(Ink.card2, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .sensoryFeedback(.selection, trigger: value)
    }
}

struct Big: View {
    let title: String, icon: String?, tint: Color, on: Color, action: () -> Void
    init(_ title: String, icon: String? = nil, tint: Color = Ink.accent, on: Color = Ink.onAccent, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.tint = tint; self.on = on; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { if let icon { Image(systemName: icon) }; Text(title) }
                .font(.he(18, .bold)).frame(maxWidth: .infinity, minHeight: 54)
                .background(tint, in: RoundedRectangle(cornerRadius: 17, style: .continuous)).foregroundStyle(on)
        }.buttonStyle(PressStyle())
    }
}

struct Field: View {
    let title: String
    @Binding var text: String
    var keys: UIKeyboardType = .default
    var ltr = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.he(14)).foregroundStyle(Ink.mute)
            TextField("", text: $text).font(.he(17)).keyboardType(keys).multilineTextAlignment(ltr ? .trailing : .leading)
                .autocorrectionDisabled(ltr).textInputAutocapitalization(ltr ? .never : .sentences)
                .padding(.horizontal, 14).frame(minHeight: 48)
                .background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityLabel(title)
        }
    }
}

struct Label2: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.he(14)).foregroundStyle(Ink.mute).frame(maxWidth: .infinity, alignment: .leading) }
}

struct Avatar: View {
    let name: String
    var size: CGFloat = 44
    static let tones: [UInt32] = [0x3F6FD8, 0x8E4EC6, 0x0E8F8A, 0xC2571A, 0xB83A6B, 0x3B8745, 0x5B63C9, 0x9A6A00]
    var body: some View {
        let n = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        Text(String(name.prefix(1))).font(.he(size * 0.44 / Face.scale, .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Color(rgb: Avatar.tones[n % Avatar.tones.count]).gradient, in: Circle())
            .accessibilityHidden(true)
    }
}

extension LessonStatus {
    var color: Color { switch self { case .paid: Ink.green; case .unpaid: Ink.red; case .soon: Ink.orange; case .canceled: Ink.mute } }
    var title: String { switch self { case .paid: "שולם"; case .unpaid: "לא שולם"; case .soon: "צפוי"; case .canceled: "בוטל" } }
}

struct LessonRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    let l: Lesson
    var showDate = false

    private var detail: String {
        var p = [showDate ? l.place : l.hours]
        if !showDate { p.append(l.place) }
        if l.cx { p.append("בוטל") } else if l.units == 2 { p.append("כפול") } else if l.units > 2 { p.append("\(l.units) שיעורים") }
        if l.paid && !l.cx && !l.method.isEmpty { p.append(l.method) }
        let rest = p.joined(separator: " · ")
        return showDate ? "\(Day.full(l.date)) · \(l.hours)\n\(rest)" : rest
    }

    var body: some View {
        let st = store.status(l), tint = store.tint(l)
        HStack(spacing: 10) {
            Button { ui.sheet = .lesson(l.id) } label: {
                HStack(spacing: 12) {
                    Image(systemName: l.isZoom ? "video.fill" : "house.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(tint.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.name(l)).font(.he(18, .bold)).foregroundStyle(Ink.text).strikethrough(l.cx).lineLimit(1)
                        Text(detail).font(.he(14)).foregroundStyle(Ink.mute).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(PressStyle())
            if st == .unpaid {
                Button { ui.sheet = .pay(l.id) } label: {
                    VStack(spacing: 0) {
                        Text("שולם?").font(.he(15, .bold))
                        if store.doc.cost(l) > 0 { Text(Money.shekel(store.doc.cost(l))).font(.he(12, .medium)) }
                    }.padding(.horizontal, 12).frame(minHeight: 44).background(Ink.accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).foregroundStyle(Ink.onAccent)
                }.buttonStyle(PressStyle())
            } else if st == .paid {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    if let a = Money.value(l.amount) { Text(Money.shekel(a)) }
                }.font(.he(15, .bold)).foregroundStyle(Ink.green).accessibilityLabel("שולם")
            }
            if st == .soon, let s = store.doc.student(l.sid) {
                if l.isZoom, let u = URL(string: s.zl), !s.zl.isEmpty { IconLink(url: u, icon: "video.fill", tint: Ink.palette("7"), label: "פתח זום") }
                if let u = Phone.whatsapp(s.anyPhone) { IconLink(url: u, icon: "message.fill", tint: Color(rgb: 0x1FA855), label: "וואטסאפ") }
            }
        }
        .padding(.vertical, 11).padding(.horizontal, 13)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Ink.card)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.opacity(l.cx ? 0.05 : 0.12)))
                .overlay(alignment: .leading) { Rectangle().fill(st.color).frame(width: 4) }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .opacity(l.cx ? 0.7 : 1)
        .contextMenu {
            Button { ui.sheet = .lesson(l.id) } label: { Label("עריכה", systemImage: "pencil") }
            Button { ui.sheet = .repeatLesson(l.id) } label: { Label("קביעת שיעור דומה", systemImage: "plus.square.on.square") }
            if st == .unpaid || st == .soon { Button { ui.sheet = .pay(l.id) } label: { Label("סימון כשולם", systemImage: "checkmark.circle") } }
        }
    }
}

struct IconLink: View {
    let url: URL, icon: String, tint: Color, label: String
    var body: some View {
        Link(destination: url) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).frame(width: 40, height: 40).background(tint.gradient, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
        }.accessibilityLabel(label)
    }
}

struct Empty: View {
    let icon: String, title: String, text: String
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 42, weight: .medium)).foregroundStyle(Ink.accent).offset(y: up ? -5 : 3)
            Text(title).font(.he(20, .bold))
            Text(text).font(.he(15)).foregroundStyle(Ink.mute).multilineTextAlignment(.center)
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
extension View { func rise(_ n: Int) -> some View { modifier(Rise(order: n)) } }

/// A full tick, a ring and confetti when a lesson is marked as paid
struct Celebration: View {
    let text: String, sub: String
    @State private var t0 = Date()
    @State private var ring: CGFloat = 0
    @State private var tick: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            if !still {
                TimelineView(.animation) { tl in
                    Canvas { g, size in
                        let t = tl.date.timeIntervalSince(t0)
                        for i in 0..<46 {
                            let a: Double = Double(i) * 2.399
                            let v: Double = 190 + Double((i * 53) % 190)
                            let spread: Double = cos(a) * v * min(t, 2.2) * 0.85
                            let fall: Double = sin(a) * v * t * 0.8 + 330 * t * t
                            let x: CGFloat = size.width / 2 + CGFloat(spread)
                            let y: CGFloat = size.height / 2 - 40 + CGFloat(fall)
                            var c = g
                            c.opacity = max(0, 1 - t / 1.6)
                            c.translateBy(x: x, y: y); c.rotate(by: .radians(t * (3 + Double(i % 5)) + a))
                            c.fill(Path(roundedRect: CGRect(x: -4, y: -6, width: 8, height: 12), cornerRadius: 2),
                                   with: .color([Ink.green, Ink.accent, Ink.orange, Color(rgb: 0xE67C73), Color(rgb: 0xF6BF26)][i % 5]))
                        }
                    }
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            VStack(spacing: 14) {
                ZStack {
                    Circle().trim(from: 0, to: ring).stroke(Ink.green, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
                    Tick().trim(from: 0, to: tick).stroke(Ink.green, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round)).padding(28)
                }.frame(width: 108, height: 108).environment(\.layoutDirection, .leftToRight)
                Text(text).font(.he(26, .black))
                Text(sub).font(.he(16)).foregroundStyle(Ink.mute)
            }.padding(30).background(Ink.card, in: RoundedRectangle(cornerRadius: 30, style: .continuous)).shadow(color: .black.opacity(0.35), radius: 30, y: 12)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.45)) { ring = 1 }
            withAnimation(.easeOut(duration: 0.3).delay(0.35)) { tick = 1 }
        }
        .sensoryFeedback(.success, trigger: ring)
    }
    struct Tick: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.06)); p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY - r.height * 0.14)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.14))
            return p
        }
    }
}

/// The sky of the current hour: sun, clouds, stars, moon
struct Sky: View {
    let hour: Double
    @Environment(\.accessibilityReduceMotion) private var still
    private var colors: [Color] {
        switch hour {
        case 5..<8: return [Color(rgb: 0x2F4F8F), Color(rgb: 0xA8587A), Color(rgb: 0xC97A4A)]
        case 8..<16.5: return [Color(rgb: 0x1A5FB4), Color(rgb: 0x2F7CCB), Color(rgb: 0x3D8BC9)]
        case 16.5..<19: return [Color(rgb: 0x3A3F86), Color(rgb: 0x97476F), Color(rgb: 0xBD6238)]
        default: return [Color(rgb: 0x0D1533), Color(rgb: 0x1C2A5E), Color(rgb: 0x32407C)]
        }
    }
    private var night: Bool { hour < 5 || hour >= 19 }
    var body: some View {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            .overlay {
                TimelineView(.animation(minimumInterval: 1 / 20, paused: still || Store.demo)) { tl in
                    Canvas { g, s in draw(&g, s, still ? 0 : tl.date.timeIntervalSinceReferenceDate) }
                }
            }.environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
    private func draw(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let c = CGPoint(x: s.width * 0.14, y: 44)
        if night {
            for i in 0..<38 {
                let x: CGFloat = CGFloat((i * 97) % 101) / 101 * s.width
                let y: CGFloat = CGFloat((i * 61) % 89) / 89 * s.height * 0.8
                let r: CGFloat = 0.7 + CGFloat(i % 3) * 0.5
                let glow: Double = 0.35 + 0.35 * sin(t * 1.3 + Double(i))
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(glow)))
            }
            g.fill(Path(ellipseIn: CGRect(x: c.x - 34, y: c.y - 34, width: 68, height: 68)), with: .color(.white.opacity(0.08)))
            var moon = g
            moon.clip(to: Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 29, width: 42, height: 42)), options: .inverse)
            moon.fill(Path(ellipseIn: CGRect(x: c.x - 20, y: c.y - 20, width: 40, height: 40)), with: .color(Color(rgb: 0xFFF3CF)))
        } else {
            for i in 0..<3 {
                let pulse: Double = sin(t * 0.8 + Double(i)) * 3
                let r: CGFloat = CGFloat(26 + Double(i) * 15 + pulse)
                g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color(rgb: 0xFFE08A).opacity(0.16)))
            }
            g.fill(Path(ellipseIn: CGRect(x: c.x - 20, y: c.y - 20, width: 40, height: 40)), with: .color(Color(rgb: 0xFFD75E)))
            for i in 0..<3 {
                let w: Double = Double(s.width) + 160
                let speed: Double = 5 + Double(i) * 3
                let along: Double = t * speed + Double(i) * w / 2.6 + 60
                let x: CGFloat = CGFloat(along.truncatingRemainder(dividingBy: w) - 100)
                let y: CGFloat = 20 + CGFloat(i) * 32
                var p = Path()
                p.addEllipse(in: CGRect(x: x, y: y + 8, width: 40, height: 20)); p.addEllipse(in: CGRect(x: x + 18, y: y, width: 38, height: 28)); p.addEllipse(in: CGRect(x: x + 42, y: y + 9, width: 38, height: 19))
                g.fill(p, with: .color(.white.opacity(0.17)))
            }
        }
    }
}
