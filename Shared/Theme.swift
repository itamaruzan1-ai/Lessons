import SwiftUI
import UIKit

/// The site's colours, light and dark
enum Ink {
    private static func pair(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(rgb: light) : UIColor(rgb: dark) })
    }
    static let bg = pair(0x0B0D1C, 0xF3F3FB)
    static let card = pair(0x171A31, 0xFFFFFF)
    static let card2 = pair(0x242848, 0xE8E9F6)
    static let text = pair(0xF1F2FC, 0x14142B)
    static let mute = pair(0xA3AACB, 0x585E80)
    static let line = pair(0x2E3359, 0xDCDEF0)
    /// Buttons and links
    static let accent = pair(0x8794FF, 0x3A2BD0)
    static let onAccent = pair(0x0B0B2A, 0xFFFFFF)
    /// Progress, and what was paid
    static let green = pair(0x1FDCC4, 0x007A6D)
    /// Waiting for payment
    static let coral = pair(0xFF8159, 0xC23F14)
    /// Only deletion and faults
    static let red = pair(0xFF5F6B, 0xC8283A)
    static let orange = pair(0xFFC04D, 0x9A6200)
    /// Counting down, everywhere
    static let teal = Color(rgb: 0x26DCCD)
    /// The last ten minutes of a countdown, and time that has passed
    static let gold = Color(rgb: 0xFFB547)
    static let night = LinearGradient(colors: [Color(rgb: 0x2C20B8), Color(rgb: 0x120B66)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let sunset = LinearGradient(colors: [Color(rgb: 0xC2451C), Color(rgb: 0x6A1F5C)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let plus = LinearGradient(colors: [Color(rgb: 0x12CDB6), Color(rgb: 0x3B4DF0)], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// One for each student
    static let tones: [UInt32] = [0x0F9F8E, 0xDE4F26, 0x6242E0, 0x2F74E8, 0xCC3D7A, 0xB87800, 0x3B9148, 0x1389B3, 0x9A3FC4, 0xA83E30, 0x3A4BB8, 0x76831C, 0xD45570, 0x5E6E8C]

    /// Google Calendar palette, numbered as on the site
    static let palette: [(id: String, rgb: UInt32, name: String)] = [
        ("1", 0x7986CB, "לבנדר"), ("3", 0x8E24AA, "סגול"), ("4", 0xE67C73, "פלמינגו"), ("5", 0xF6BF26, "צהוב"),
        ("6", 0xF4511E, "כתום"), ("7", 0x039BE5, "תכלת"), ("8", 0x616161, "אפור"), ("9", 0x3F51B5, "כחול")
    ]
    static func palette(_ id: String) -> Color {
        if id == "2" { return Color(rgb: 0x33B679) }
        if id == "10" { return Color(rgb: 0x0B8043) }
        if id == "11" { return Color(rgb: 0xD50000) }
        return Color(rgb: palette.first { $0.id == id }?.rgb ?? 0x8E24AA)
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
extension Color {
    init(rgb: UInt32) { self.init(uiColor: UIColor(rgb: rgb)) }
}

/// The colour he chose for home or zoom, made to read well on black
enum Tint {
    /// On black the palette's purple turns pink and its light blue turns green, so these two get a truer tone
    private static let clear: [UInt32: UInt32] = [0x8E24AA: 0x7A45F0, 0x039BE5: 0x2F74F5]
    private static func shade(_ rgb: UInt32, _ change: (CGFloat, CGFloat) -> (CGFloat, CGFloat)) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(rgb: clear[rgb] ?? rgb).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let (x, y) = change(s, b)
        return Color(uiColor: UIColor(hue: h, saturation: x, brightness: y, alpha: 1))
    }
    /// For the digits and the bar
    static func bright(_ rgb: UInt32) -> Color { shade(rgb) { s, _ in (min(s, 0.6), 1) } }
    /// For the whole card on the lock screen
    static func deep(_ rgb: UInt32) -> Color { shade(rgb) { s, _ in (min(s, 0.85), 0.32) } }
}

enum Face {
    /// Text size chosen in the settings
    static var scale: CGFloat = 1
    static func name(_ w: Font.Weight) -> String {
        switch w {
        case .black, .heavy: return "LsnHeebo-900"
        case .bold, .semibold: return "LsnHeebo-700"
        case .medium: return "LsnHeebo-500"
        default: return "LsnHeebo-400"
        }
    }
}
extension Font {
    static func he(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(Face.name(weight), fixedSize: size * Face.scale)
    }
}

/// Marks a line as Hebrew, so that numbers and hours inside it keep their place
func rtl(_ s: String) -> String {
    s.split(separator: "\n", omittingEmptySubsequences: false).map { "\u{2067}\($0)\u{2069}" }.joined(separator: "\n")
}
func He(_ s: String) -> Text { Text(verbatim: rtl(s)) }

/// The illustrator's pictures
enum Art { static func place(_ zoom: Bool) -> String { zoom ? "ZoomS" : "HomeS" } }

struct PlaceArt: View {
    let zoom: Bool, size: CGFloat
    /// Only for a lesson that he made a meeting for
    var meet = false
    var body: some View { Image(meet ? "GoogleMeet" : Art.place(zoom)).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true) }
}

/// "פתח", and the logo completes the words. In the colour of the text around it, and read aloud in full.
struct ZoomLabel: View {
    let size: CGFloat
    var body: some View {
        HStack(alignment: .center, spacing: size * 0.36) {
            He("פתח").font(.he(size, .bold))
            Image("ZoomWord").renderingMode(.template).resizable().scaledToFit().frame(height: size * 0.8)
        }.lineLimit(1).accessibilityElement(children: .ignore).accessibilityLabel("פתח זום")
    }
}

/// The illustrated stopwatch. The dial is empty in the picture, its centre is at 0.4985, 0.585.
struct Stopwatch<Ring: View, Label: View>: View {
    let size: CGFloat
    @ViewBuilder var ring: Ring
    @ViewBuilder var label: Label
    var body: some View {
        Image("StopwatchS").resizable().frame(width: size, height: size)
            .overlay { ZStack { ring.frame(width: size * 0.53, height: size * 0.53); label.frame(width: size * 0.46) }.offset(x: -0.0015 * size, y: 0.085 * size) }
            .environment(\.layoutDirection, .leftToRight)
    }
}
/// Every card in the app: the same depth and the same lit upper edge, with an optional tint by its content
struct Panel: ViewModifier {
    var tint: Color?
    var radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape.fill(Ink.card)
                    .overlay(shape.fill(LinearGradient(colors: [(tint ?? Ink.accent).opacity(tint == nil ? 0.07 : 0.24), (tint ?? Ink.accent).opacity(tint == nil ? 0 : 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [(tint ?? .white).opacity(tint == nil ? 0.15 : 0.5), (tint ?? Ink.line).opacity(tint == nil ? 0.6 : 0.14)], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: Color(rgb: 0x05061A).opacity(0.22), radius: 9, y: 5)
            }
    }
}
extension View {
    func panel(_ tint: Color? = nil, radius: CGFloat = 20) -> some View { modifier(Panel(tint: tint, radius: radius)) }
}

/// On the cream dial of the stopwatch
let watchTeal = Color(rgb: 0x12B8A6), watchGold = Color(rgb: 0xF2A21E)
let watchOrange = Color(rgb: 0xFF5A2B), watchPurple = Color(rgb: 0x2E10A8)
