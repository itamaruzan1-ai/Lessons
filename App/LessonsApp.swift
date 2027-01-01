import SwiftUI
import UserNotifications
import BackgroundTasks

@main
struct LessonsApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @AppStorage(Companion.key) private var companion = true
    static let refresh = "com.gabriel.lessons.refresh"

    var body: some Scene {
        WindowGroup {
            Group {
                #if targetEnvironment(macCatalyst)
                ShotsView()
                #else
                if companion && Companion.on { CompanionView() } else { RootView() }
                #endif
            }
            .environmentObject(Store.shared).environmentObject(PeerSync.shared)
        }
        .onChange(of: phase) { _, p in
            guard !Store.demo else { return }
            let store = Store.shared
            switch p {
            case .active:
                store.now = Date()
                Buzz.shared.warm()
                PeerSync.shared.start()
                CloudSync.start()
                Task { await store.settle() }
            case .background:
                Backup.daily(store.doc)
                PeerSync.shared.stop()
                CloudSync.stop()
                LessonsApp.plan()
            default: break
            }
        }
        .backgroundTask(.appRefresh(LessonsApp.refresh)) {
            // Whatever the other device left in the cloud, a new link included, is taken in even now
            await CloudSync.read()
            await Store.shared.settle()
            await MainActor.run { LessonsApp.plan() }
        }
    }

    /// Asks iOS for a moment after the next lesson, to clear its countdown. iOS decides when.
    @MainActor static func plan() {
        let now = Date()
        guard let l = Store.shared.ordered.first(where: { !$0.cx && $0.finish > now }) else { return }
        let r = BGAppRefreshTaskRequest(identifier: refresh)
        // A quarter of an hour before, so that it can offer to begin early, and otherwise after the end
        let early = l.start.addingTimeInterval(-900)
        r.earliestBeginDate = early > now ? early : l.finish.addingTimeInterval(600)
        try? BGTaskScheduler.shared.submit(r)
    }
}

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        guard !Store.demo else { return true }
        UNUserNotificationCenter.current().delegate = self
        Reminders.register()
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        LiveTimeIntent.run = { id, act in await Delegate.answer(id, act, notice: false) }
        #endif
        return true
    }

    /// An answer from outside the app. One that makes two lessons overlap is asked again before anything changes.
    @MainActor static func answer(_ id: String, _ act: String, notice: Bool) async {
        let store = Store.shared
        UserDefaults.standard.set(act == "go" || act == "no" ? id : "", forKey: "goOn")
        if act == "go" { await store.settle(); return }
        if act == "yes" {
            let n = Reminders.pending(id)
            Reminders.wait(id, nil)
            if let n { await time(id, .extend(n)) }
            return
        }
        Reminders.wait(id, nil)
        guard act != "no", let m = Reminders.moves[act] else { await store.settle(); return }
        if case .extend(let n) = m, let l = store.doc.lesson(id), store.doc.blocks(l, n) != nil {
            Reminders.wait(id, n)
            await store.settle()
            if notice { await Reminders.shared.sure(l, n, store.doc) }
            return
        }
        await time(id, m)
    }

    @MainActor static func time(_ id: String, _ m: Store.Move) async {
        let store = Store.shared
        store.change(id, m)
        await store.settle()
        guard UIApplication.shared.applicationState != .active, let l = store.doc.lesson(id), l.bm.isEmpty else { return }
        // It ended with the phone locked. The charge waits for him inside the app, and no sums are shown outside it.
        switch m { case .ended, .asPlanned: await Reminders.shared.ended(l, store.doc); default: break }
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        guard let id = r.notification.request.content.userInfo["lesson"] as? String else { return }
        let action = r.actionIdentifier
        // The notice that a link is ready joins with a plain tap
        await handle(id, action == UNNotificationDefaultActionIdentifier && r.notification.request.identifier.hasPrefix("ls-l-") ? "join" : action)
    }

    @MainActor private func handle(_ id: String, _ action: String) async {
        let store = Store.shared
        if Reminders.moves[action] != nil || action == "yes" || action == "no" { await Delegate.answer(id, action, notice: true); return }
        if let e = store.doc.exams.first(where: { $0.id == id }) {
            guard action == "luck", let s = store.doc.student(e.sid) else { return }
            var x = e; x.wished = true
            let text = e.wish(s, now: Date())
            store.put(x)
            if let u = Phone.whatsapp(s.phone.isEmpty ? s.pph : s.phone, text: text) { await UIApplication.shared.open(u) }
            return
        }
        let s = store.doc.lesson(id).flatMap { store.doc.student($0.sid) }
        switch action {
        case "join": if let u = URL(string: store.doc.lesson(id)?.link ?? "") { await UIApplication.shared.open(u) }
        case "whatsapp": if let u = Phone.whatsapp(s?.anyPhone ?? "") { await UIApplication.shared.open(u) }
        case UNNotificationDefaultActionIdentifier: store.openLesson = id
        default: break
        }
    }
}
