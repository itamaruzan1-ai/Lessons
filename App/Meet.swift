import AuthenticationServices
import CryptoKit
import SwiftUI

/// Creates a real Google Meet meeting in his own account, and only when he asks for one. The app talks straight to Google.
/// It may create meetings and nothing else: it cannot see his mail, calendar, or meetings that others made.
@MainActor
final class Meet: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = Meet()
    struct Trouble: Error { let say: String }

    @Published private(set) var linked = Meet.saved() != nil
    /// The lesson whose link is being made, so that a second tap makes no second meeting
    @Published private(set) var busy: String?
    @Published var client = UserDefaults.standard.string(forKey: "meetClient") ?? "" {
        didSet { UserDefaults.standard.set(client, forKey: "meetClient") }
    }
    private var token: (value: String, until: Date)?
    private var asking: ASWebAuthenticationSession?

    private static let tail = ".apps.googleusercontent.com"
    private var id: String { client.trimmingCharacters(in: .whitespacesAndNewlines) }
    var ready: Bool { id.hasSuffix(Meet.tail) && id.count > Meet.tail.count }
    private var scheme: String { "com.googleusercontent.apps." + id.dropLast(Meet.tail.count) }
    private var back: String { scheme + ":/oauth2redirect" }

    func presentationAnchor(for s: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    // MARK: Signing in, once

    func connect() async throws {
        guard ready else { throw Trouble(say: "המזהה של Google לא נראה תקין") }
        let secret = Meet.random(), state = Meet.random()
        var u = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        u.queryItems = ["client_id": id, "redirect_uri": back, "response_type": "code", "scope": "https://www.googleapis.com/auth/meetings.space.created",
                        "code_challenge": Meet.text(Data(SHA256.hash(data: Data(secret.utf8)))), "code_challenge_method": "S256", "state": state].map { URLQueryItem(name: $0.key, value: $0.value) }
        let url = u.url!, scheme = scheme
        let answer: URL = try await withCheckedThrowingContinuation { done in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { got, error in
                if let got { done.resume(returning: got) }
                else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin { done.resume(throwing: CancellationError()) }
                else { done.resume(throwing: Trouble(say: "ההתחברות ל־Google נכשלה")) }
            }
            s.presentationContextProvider = self
            asking = s
            if !s.start() { asking = nil; done.resume(throwing: Trouble(say: "ההתחברות ל־Google לא נפתחה")) }
        }
        asking = nil
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state, let code = items.first(where: { $0.name == "code" })?.value else { throw Trouble(say: "Google לא אישר את ההתחברות") }
        let r = try await post(["client_id": id, "code": code, "code_verifier": secret, "grant_type": "authorization_code", "redirect_uri": back])
        guard let keep = r["refresh_token"] as? String else { throw Trouble(say: "Google לא נתן הרשאה קבועה. נסה להתחבר שוב") }
        take(r)
        guard Meet.save(keep) else { throw Trouble(say: "לא הצלחתי לשמור את ההתחברות במכשיר") }
        linked = true
    }

    func disconnect() {
        if let t = Meet.saved() { Task { _ = try? await post(["token": t], to: "https://oauth2.googleapis.com/revoke") } }
        Meet.forget(); token = nil; linked = false
    }

    // MARK: A new meeting

    /// Nil when the same lesson is already being taken care of
    func create(for lesson: String) async throws -> String? {
        guard busy == nil else { return nil }
        busy = lesson
        defer { busy = nil }
        var r = URLRequest(url: URL(string: "https://meet.googleapis.com/v2/spaces")!, timeoutInterval: 20)
        r.httpMethod = "POST"
        let key = try await access()
        r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data("{}".utf8)
        let (d, code) = try await send(r)
        guard code == 200, let link = d["meetingUri"] as? String, Lesson.isMeet(link) else {
            if code == 401 { token = nil }
            throw Trouble(say: code == 403 ? "Google לא מאפשר ליצור פגישה. בדוק ש־Google Meet API מופעל בפרויקט" : "Google לא יצר פגישה, נסה שוב")
        }
        return link
    }

    private func access() async throws -> String {
        if let t = token, t.until > Date() { return t.value }
        guard let keep = Meet.saved() else { linked = false; throw Trouble(say: "צריך להתחבר לחשבון Google בהגדרות") }
        take(try await post(["client_id": id, "refresh_token": keep, "grant_type": "refresh_token"]))
        guard let t = token else { throw Trouble(say: "Google לא ענה כמו שצריך, נסה שוב") }
        return t.value
    }
    private func take(_ r: [String: Any]) {
        guard let v = r["access_token"] as? String else { token = nil; return }
        token = (v, Date().addingTimeInterval((r["expires_in"] as? Double ?? 3600) - 120))
    }
    private func post(_ fields: [String: String], to: String = "https://oauth2.googleapis.com/token") async throws -> [String: Any] {
        var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~")
        var r = URLRequest(url: URL(string: to)!, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data(fields.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: ok) ?? "")" }.joined(separator: "&").utf8)
        let (d, code) = try await send(r)
        guard code == 200 else {
            // The permission ran out or was taken back
            if d["error"] as? String == "invalid_grant" { Meet.forget(); token = nil; linked = false; throw Trouble(say: "ההתחברות ל־Google פגה. צריך להתחבר שוב בהגדרות") }
            throw Trouble(say: "Google לא אישר את הבקשה")
        }
        return d
    }
    private func send(_ r: URLRequest) async throws -> ([String: Any], Int) {
        do {
            let (d, a) = try await URLSession.shared.data(for: r)
            return ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:], (a as? HTTPURLResponse)?.statusCode ?? 0)
        } catch { throw Trouble(say: "אין חיבור לאינטרנט") }
    }

    // MARK: Kept in the keychain of this device only

    private static let slot: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "uzan.lessons.meet", kSecAttrAccount as String: "google"]
    private static func saved() -> String? {
        var q = slot, out: CFTypeRef?
        q[kSecReturnData as String] = true
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? (out as? Data).flatMap { String(data: $0, encoding: .utf8) } : nil
    }
    private static func save(_ t: String) -> Bool {
        forget()
        var q = slot
        q[kSecValueData as String] = Data(t.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    private static func forget() { SecItemDelete(slot as CFDictionary) }
    private static func random() -> String { text(Data((0..<48).map { _ in UInt8.random(in: 0...255) })) }
    private static func text(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
}

/// Google Meet for this one lesson, when he wants it: a quiet button that makes a meeting, and once there is one, a large button to join.
/// Nothing here starts the clock of the lesson, and nothing is remembered for the next one.
struct OnlineRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UI
    @Environment(\.openURL) private var openURL
    @ObservedObject private var meet = Meet.shared
    let l: Lesson
    /// White words on the sky, or the colours of a page
    var sky = false
    @State private var parent: String?
    @State private var setup = false
    @State private var again = false

    /// From half an hour before. A link that already exists stays in view the whole time.
    static func shown(_ l: Lesson, _ s: Stage, _ now: Date) -> Bool {
        l.isZoom && !l.cx && s != .ended && (!l.link.isEmpty || l.start.timeIntervalSince(now) <= 1800)
    }

    var body: some View {
        let s = store.doc.student(l.sid)
        VStack(spacing: 8) {
            if l.link.isEmpty {
                Button { if meet.linked { make(s) } else { setup = true } } label: {
                    HStack(spacing: 8) {
                        if meet.busy == l.id { ProgressView().tint(sky ? .white : Ink.text).frame(width: 20, height: 20) } else { Image("GoogleMeet").resizable().scaledToFit().frame(width: 20, height: 20) }
                        He(meet.busy == l.id ? "יוצר פגישה…" : "יצירת פגישת Google Meet").font(.he(15, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    }.frame(maxWidth: .infinity, minHeight: 44).background(sky ? .white.opacity(0.13) : Ink.card2, in: Capsule()).overlay(Capsule().strokeBorder(edge)).contentShape(Capsule())
                }.buttonStyle(PressStyle()).disabled(meet.busy != nil)
                // An old Zoom link is kept, and offered only in the page of the lesson
                if !sky, let z = s?.zl, !z.isEmpty, let u = URL(string: z) { Link(destination: u) { ZoomLabel(size: 15).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle()) }
            } else {
                Button { join() } label: {
                    HStack(spacing: 10) { Image("GoogleMeet").resizable().scaledToFit().frame(width: 31, height: 31); He("הצטרף לשיעור").font(.he(19, .black)) }.frame(maxWidth: .infinity, minHeight: 54).modifier(TealPill(radius: 18))
                }.buttonStyle(PressStyle())
                HStack(spacing: 9) {
                    Button { deliver(s) } label: { small { Image("whatsapp").renderingMode(.template).resizable().scaledToFit().frame(width: 18, height: 18); He("שלח קישור") } }.buttonStyle(PressStyle())
                    Button { UIPasteboard.general.string = l.link; store.say("הקישור הועתק"); Buzz.shared.play(.placed) } label: { small { Image(systemName: "doc.on.doc"); He("העתק") } }.buttonStyle(PressStyle(quiet: true))
                    Menu {
                        Button { go(s, "") } label: { Label(s?.viaParent == true ? "וואטסאפ להורה" : "וואטסאפ", systemImage: "message") }
                        if let u = Phone.call(s?.anyPhone ?? "") { Button { openURL(u) } label: { Label(s?.viaParent == true ? "חיוג להורה" : "חיוג", systemImage: "phone") } }
                        // Straight to the iPad beside him: no cloud, and the app may be closed there
                        if let u = URL(string: l.link) { ShareLink(item: u) { Label("שליחה לאייפד ב־AirDrop", systemImage: "square.and.arrow.up") } }
                        Divider()
                        Button { again = true } label: { Label("קישור חלופי", systemImage: "arrow.triangle.2.circlepath") }
                        Button(role: .destructive) { drop() } label: { Label("ביטול Meet, חזרה לאונליין רגיל", systemImage: "xmark.circle") }
                    } label: { small { if meet.busy == l.id { ProgressView() } else { Image(systemName: "ellipsis"); He("עוד") } } }.disabled(meet.busy != nil)
                }
                LinkLine(link: l.link, sky: sky)
            }
        }
        .foregroundStyle(sky ? .white : Ink.text)
        .confirmationDialog("יש רק את המספר של \(who(s)). ההודעה תיפתח אצל \(who(s)), לא אצל \(s?.name ?? "התלמיד").", isPresented: Binding(get: { parent != nil }, set: { if !$0 { parent = nil } }), titleVisibility: .visible) {
            Button("המשך לוואטסאפ") { if let t = parent, let u = Phone.whatsapp(s?.pph ?? "", text: t) { openURL(u) }; parent = nil }
        }
        .confirmationDialog("כדי ליצור פגישה צריך לחבר פעם אחת את חשבון Google", isPresented: $setup, titleVisibility: .visible) {
            Button("להגדרות של Google Meet") { ui.page = .meet; ui.sheet = .settings }
            Button("יש לי קישור, להדביק מהלוח") { paste(s) }
        }
        .confirmationDialog("הקישור הקודם יוחלף. מי שכבר קיבל אותו יצטרך את החדש.", isPresented: $again, titleVisibility: .visible) {
            if meet.linked { Button("ליצור קישור חדש") { make(s, again: true) } } else { Button("להתחבר ל־Google") { ui.page = .meet; ui.sheet = .settings } }
            Button("להדביק קישור מהלוח") { paste(s) }
        }
        // The iPad of the same Apple account offers this page by itself, even when the app is closed there
        .userActivity(NSUserActivityTypeBrowsingWeb, isActive: !l.link.isEmpty) { a in a.webpageURL = URL(string: l.link) }
    }

    private func small<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 6) { c() }.font(.he(14, .bold)).lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, 5).frame(maxWidth: .infinity, minHeight: 44).background(back, in: Capsule()).overlay(Capsule().strokeBorder(edge)).contentShape(Rectangle())
    }
    private var back: Color { sky ? .white.opacity(0.17) : Ink.card2 }
    private var edge: Color { sky ? .white.opacity(0.24) : Ink.line }
    private func who(_ s: Student?) -> String { s?.parentName.isEmpty == false ? s!.parentName : "ההורה" }

    // MARK: Actions

    /// Back to a plain lesson online, here and on the other device
    private func drop() {
        let link = l.link
        withAnimation(.snappy) { store.setLink(l.id, "off") }
        Buzz.shared.play(.removed)
        store.say("חזרנו לאונליין רגיל", Store.Act(title: "ביטול") { withAnimation(.snappy) { store.setLink(l.id, link) } })
    }
    private func deliver(_ s: Student?) {
        guard let s, let l = store.doc.lesson(l.id) else { return }
        go(s, LessonText.meet(l, s, now: store.now))
    }
    /// The student's own number always comes first. When there is only a parent's, he sees that before anything opens.
    private func go(_ s: Student?, _ text: String) {
        guard let s, !s.phone.isEmpty || !s.pph.isEmpty else { store.fail("אין מספר טלפון לתלמיד"); return }
        if s.phone.isEmpty { parent = text } else if let u = Phone.whatsapp(s.phone, text: text) { openURL(u) } else { store.fail("המספר של התלמיד לא תקין") }
    }
    private func join() { if let u = URL(string: l.link) { openURL(u) } }
    private func make(_ s: Student?, again: Bool = false) {
        Task {
            do {
                // It may have come from the other device in the meantime
                if !again, let x = store.doc.lesson(l.id), !x.link.isEmpty { return }
                guard let link = try await meet.create(for: l.id) else { return }
                await keep(link, s)
            } catch let e as Meet.Trouble { store.fail(e.say) } catch {}
        }
    }
    private func paste(_ s: Student?) {
        let t = (UIPasteboard.general.string ?? "").split(whereSeparator: \.isWhitespace).map(String.init).first(where: { Lesson.isMeet($0) })
        guard let t else { store.fail("לא נמצא בלוח קישור של Google Meet"); return }
        Task { await keep(t, s) }
    }
    private func keep(_ link: String, _ s: Student?) async {
        LinkTrail.shared.make(link)
        withAnimation(.snappy) { store.setLink(l.id, link) }
        Buzz.shared.play(.placed)
        // On its way to the iPad by both roads, before this app steps aside for WhatsApp
        await CloudSync.write(store.doc)
        await PeerSync.shared.flush()
        deliver(s)
    }
}

/// In the settings: once, and then never again
struct MeetPage: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var meet = Meet.shared
    @State private var working = false
    var body: some View {
        HStack(spacing: 12) {
            Image("GoogleMeet").resizable().scaledToFit().frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 0) { He(meet.linked ? "החשבון מחובר" : "עוד לא מחובר").font(.he(18, .bold)); He("האפליקציה יכולה רק ליצור פגישות, ורק כשאתה לוחץ").font(.he(14)).foregroundStyle(Ink.mute) }
        }
        if meet.linked {
            Button("ניתוק החשבון", role: .destructive) { meet.disconnect() }.font(.he(16, .medium)).foregroundStyle(Ink.red).frame(minHeight: 44)
        } else {
            Field(title: "מזהה הלקוח (Client ID) מ־Google", text: $meet.client, keys: .URL, ltr: true)
            Big(working ? "מתחבר…" : "התחברות ל־Google", icon: "person.crop.circle.badge.checkmark") {
                working = true
                Task {
                    do { try await meet.connect(); store.say("החשבון מחובר"); Buzz.shared.play(.placed) }
                    catch let e as Meet.Trouble { store.fail(e.say) } catch {}
                    working = false
                }
            }.disabled(!meet.ready || working).opacity(meet.ready ? 1 : 0.5)
            He("את המזהה יוצרים פעם אחת ב־Google Cloud. מחברים כל מכשיר שבו רוצים ליצור פגישות. במכשיר השני הקישורים מופיעים גם בלי להתחבר.").font(.he(14)).foregroundStyle(Ink.mute).fixedSize(horizontal: false, vertical: true)
        }
    }
}
