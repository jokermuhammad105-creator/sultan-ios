import Foundation
import UIKit
import UserNotifications
import FirebaseMessaging

/// Native push: permission, FCM token → Firestore pushTokens/{uid}, foreground banners, tap → deep link.
final class PushManager: NSObject, UNUserNotificationCenterDelegate, MessagingDelegate {
    static let shared = PushManager()
    weak var store: AppStore?

    private let enabledKey = "lamsa.pushOff"
    var userDisabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Ask the OS for permission (shows the system prompt the first time).
    @discardableResult
    func requestPermission() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
        userDisabled = !granted
        syncToken()
        return granted
    }

    func setEnabled(_ on: Bool) async -> Bool {
        if on {
            let st = await authorizationStatus()
            if st == .denied {
                await MainActor.run {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                return false
            }
            return await requestPermission()
        } else {
            userDisabled = true
            syncToken()
            return false
        }
    }

    func isOn() async -> Bool {
        let st = await authorizationStatus()
        return (st == .authorized || st == .provisional) && !userDisabled
    }

    /// Writes the current FCM token (or an empty token when the user switched notifications off).
    func syncToken() {
        Messaging.messaging().token { [weak self] token, _ in
            guard let self, let token else { return }
            Task {
                let on = await self.isOn()
                await MainActor.run { self.store?.savePushToken(on ? token : "", enabled: on) }
            }
        }
    }

    // MessagingDelegate
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        syncToken()
    }

    // Show banners while the app is open
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    // Tap on a notification → open the linked screen
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let link = (info["link"] as? String) ?? (info["gcm.notification.link"] as? String) ?? ""
        await MainActor.run { self.handleLink(link) }
    }

    /// Links look like "/?p=PRODUCT_ID" (notify-worker) or "https://…web.app/?p=ID".
    @MainActor func handleLink(_ link: String) {
        guard let store else { return }
        if let r = link.range(of: "p=") {
            let id = String(link[r.upperBound...]).components(separatedBy: CharacterSet(charactersIn: "&#")).first ?? ""
            if !id.isEmpty {
                store.tab = .home
                store.homePath = [.product(id)]
                return
            }
        }
        if link.contains("cart") { store.tab = .cart; return }
        if link.contains("order") { store.tab = .account; store.accountPath = [.orders]; return }
        store.tab = .home
    }
}
