import SwiftUI
import UIKit

/// The site's colours, light and dark
enum Ink {
    private static func pair(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(rgb: light) : UIColor(rgb: dark) })
    }
    static let bg = pair(0x12151A, 0xF4F5F7)
    static let card = pair(0x1B2027, 0xFFFFFF)
    static let card2 = pair(0x262C35, 0xECEEF2)
    static let text = pair(0xECEFF4, 0x14181F)
    static let mute = pair(0x9AA4B3, 0x5C6677)
    static let line = pair(0x2D343F, 0xDFE2E8)
    static let accent = pair(0x6EA8FE, 0x2563EB)
    static let onAccent = pair(0x0B1220, 0xFFFFFF)
    static let green = pair(0x3DBB7E, 0x17804E)
    static let red = pair(0xEE5D5D, 0xCF3535)
    static let orange = pair(0xF2A33A, 0xB96A04)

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
    var body: some View { Image(Art.place(zoom)).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true) }
}

/// The illustrated stopwatch. The dial is empty in the picture, its centre is at 0.4985, 0.585.
struct Stopwatch<Ring: View, Label: View>: View {
    let size: CGFloat
    @ViewBuilder var ring: Ring
    @ViewBuilder var label: Label
    var body: some View {
        Image("StopwatchS").resizable().frame(width: size, height: size)
            .overlay { ZStack { ring.frame(width: size * 0.53, height: size * 0.53); label.frame(width: size * 0.43) }.offset(x: -0.0015 * size, y: 0.085 * size) }
            .environment(\.layoutDirection, .leftToRight)
    }
}
let watchOrange = Color(rgb: 0xFF5A2B), watchPurple = Color(rgb: 0x2E10A8)
