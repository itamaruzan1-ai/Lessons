import SwiftUI

/// The iPad lies in front of the student, so there it is a quiet helper: it takes over what the lesson needs from the iPhone,
/// and shows no clock, no countdown, no hours of an end, no other students and no money. The whole app is one choice away.
enum Companion {
    static let key = "companion"
    @MainActor static var on: Bool { UIDevice.current.userInterfaceIdiom == .pad && !Store.demo && UserDefaults.standard.object(forKey: key) as? Bool ?? true }
}

struct CompanionView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var peer: PeerSync
    @Environment(\.openURL) private var openURL
    @AppStorage(Companion.key) private var companion = true
    @State private var typed = ""
    @State private var notes = false
    @State private var whole = false
    private let beat = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    /// Only a lesson of now: from half an hour before it until it ends
    private var lesson: Lesson? {
        store.doc.focus(store.now).flatMap { $0.start.timeIntervalSince(store.now) <= 1800 ? $0 : nil }
    }
    private var linked: Bool { if case .connected = peer.state { return true }; return false }

    var body: some View {
        ZStack {
            Ink.bg.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                if peer.code.isEmpty { pairing }
                else if let l = lesson, let u = URL(string: l.link), !l.link.isEmpty { join(l, u) }
                else { quiet }
                if !peer.code.isEmpty, let l = lesson, let p = store.doc.lastNote(l.sid, before: l.startKey) { last(p) }
                Spacer()
                foot
            }.frame(maxWidth: 520).padding(28)
        }
        .foregroundStyle(Ink.text).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "he_IL"))
        .animation(.snappy, value: lesson?.link).animation(.snappy, value: linked)
        .onReceive(beat) { store.now = $0 }
        .onChange(of: lesson?.id) { notes = false }
        .confirmationDialog("האפליקציה המלאה מציגה באייפד גם שעונים, תלמידים ותשלומים", isPresented: $whole, titleVisibility: .visible) {
            Button("לפתוח את האפליקציה המלאה") { companion = false; Task { await store.settle() } }
        }
    }

    private func join(_ l: Lesson, _ u: URL) -> some View {
        VStack(spacing: 20) {
            Image("GoogleMeet").resizable().scaledToFit().frame(width: 96, height: 96)
            He("השיעור עם \(store.name(l))").font(.he(30, .black)).multilineTextAlignment(.center)
            Button { openURL(u) } label: { He("הצטרף לשיעור").font(.he(24, .black)).frame(maxWidth: .infinity, minHeight: 72).modifier(TealPill(radius: 24)) }.buttonStyle(PressStyle())
        }.transition(.scale(scale: 0.94).combined(with: .opacity))
    }
    private var quiet: some View {
        VStack(spacing: 14) {
            Image("empty-today").resizable().scaledToFit().frame(width: 230).accessibilityHidden(true)
            He("הכל מוכן").font(.he(30, .black))
            He("פגישה שתיצור באייפון תופיע כאן").font(.he(18)).foregroundStyle(Ink.mute).multilineTextAlignment(.center)
        }
    }
    /// Behind a tap, because the student may be looking
    private func last(_ p: Lesson) -> some View {
        VStack(spacing: 10) {
            Button { withAnimation(.snappy) { notes.toggle() } } label: { He(notes ? "הסתרה" : "מה למדנו בפעם הקודמת").font(.he(17, .bold)).foregroundStyle(Ink.accent).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle())
            if notes { He(p.ln).font(.he(19)).frame(maxWidth: .infinity, alignment: .leading).padding(18).panel(radius: 20).transition(.opacity) }
        }
    }
    private var pairing: some View {
        VStack(spacing: 16) {
            Image(systemName: "ipad.and.iphone").font(.system(size: 60, weight: .medium)).foregroundStyle(Ink.accent)
            He("חיבור לאייפון").font(.he(30, .black))
            He("באייפון: הגדרות, חיבור אייפון ואייפד, יצירת קוד. את הקוד מקלידים כאן פעם אחת.").font(.he(17)).foregroundStyle(Ink.mute).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Field(title: "הקוד מהאייפון", text: $typed, ltr: true)
            Big("חיבור", icon: "link") { let c = PeerSync.clean(typed); if c.count == 8 { peer.pair(c); typed = "" } else { store.fail("בקוד יש 8 אותיות וספרות") } }
            if let t = store.toast { He(t).font(.he(16, .medium)).foregroundStyle(Ink.orange) }
        }
    }
    private var foot: some View {
        HStack(spacing: 8) {
            if !peer.code.isEmpty {
                Circle().fill(linked ? Ink.green : Ink.orange).frame(width: 9, height: 9)
                He(linked ? "מחובר לאייפון" : "מחפש את האייפון. פתח בו את האפליקציה").font(.he(15)).foregroundStyle(Ink.mute)
            }
            Spacer()
            Menu {
                Button("האפליקציה המלאה באייפד") { whole = true }
                if !peer.code.isEmpty { Button("ניתוק מהאייפון", role: .destructive) { peer.unpair() } }
            } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundStyle(Ink.mute).frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel("עוד")
        }
    }
}
