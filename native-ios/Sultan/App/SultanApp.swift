import SwiftUI
import FirebaseCore
import FirebaseMessaging
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Must run before anything touches Firebase (this was the root cause of the old app's dead push).
        FirebaseApp.configure()
        UNUserNotificationCenter.current().delegate = PushManager.shared
        Messaging.messaging().delegate = PushManager.shared
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // Without this line Messaging.token never resolves on iOS.
        Messaging.messaging().apnsToken = deviceToken
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("APNs registration failed:", error)
    }
}

@main
struct SultanApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, store.isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: store.lang == "ku" ? "ckb" : store.lang))
                .tint(T.pinkText)
                .preferredColorScheme(.light)
                .onAppear {
                    PushManager.shared.store = store
                    store.start()
                }
                .onOpenURL { url in PushManager.shared.handleLink(url.absoluteString) }
        }
    }
}
