import SwiftUI
import UserNotifications
import BackgroundTasks

@main
struct LessonsApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    static let refresh = "com.gabriel.lessons.refresh"

    var body: some Scene {
        WindowGroup {
            Group {
                #if targetEnvironment(macCatalyst)
                ShotsView()
                #else
                RootView()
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
                Task { await store.settle() }
            case .background:
                Backup.daily(store.doc)
                PeerSync.shared.stop()
                LessonsApp.plan()
            default: break
            }
        }
        .backgroundTask(.appRefresh(LessonsApp.refresh)) {
            await Store.shared.settle()
            await MainActor.run { LessonsApp.plan() }
        }
    }

    /// Asks iOS for a moment after the next lesson, to clear its countdown. iOS decides when.
    @MainActor static func plan() {
        let now = Date()
        guard let l = Store.shared.ordered.first(where: { !$0.cx && $0.finish > now }) else { return }
        let r = BGAppRefreshTaskRequest(identifier: refresh)
        r.earliestBeginDate = l.finish.addingTimeInterval(600)
        try? BGTaskScheduler.shared.submit(r)
    }
}

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        guard !Store.demo else { return true }
        UNUserNotificationCenter.current().delegate = self
        Reminders.register()
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        LivePaidIntent.run = { id in await Delegate.paid(id, "") }
        LiveTimeIntent.run = { id, act in await Delegate.time(id, act == "end" ? .ended : .more(15)) }
        #endif
        return true
    }

    @MainActor static func paid(_ id: String, _ method: String) async {
        Store.shared.pay(id, method: method)
        await Store.shared.settle()
    }

    @MainActor static func time(_ id: String, _ m: Store.Move) async {
        Store.shared.change(id, m)
        await Store.shared.settle()
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        // With the app open the half hour has a feel of its own, instead of the one of every notification
        guard n.request.identifier.hasPrefix("ls-h-") else { return [.banner, .sound, .list] }
        await MainActor.run { Buzz.shared.play(.soon) }
        return [.banner, .list]
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        guard let id = r.notification.request.content.userInfo["lesson"] as? String else { return }
        let action = r.actionIdentifier
        await handle(id, action)
    }

    @MainActor private func handle(_ id: String, _ action: String) async {
        let store = Store.shared
        if let m = Reminders.methods[action] { await Delegate.paid(id, m); return }
        if action == "more" { await Delegate.time(id, .more(15)); return }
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
        case "zoom": if let u = URL(string: s?.zl ?? "") { await UIApplication.shared.open(u) }
        case "whatsapp": if let u = Phone.whatsapp(s?.anyPhone ?? "") { await UIApplication.shared.open(u) }
        case UNNotificationDefaultActionIdentifier: store.openLesson = id
        default: break
        }
    }
}
