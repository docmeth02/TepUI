import Foundation
import Testing
@testable import TepCore
@testable import TepUserNotifications

@Suite("UserNotifications", .serialized)
@MainActor
struct UserNotificationsTests {
    private final class Delegate: UNUserNotificationCenterDelegate, @unchecked Sendable {
        var options: UNNotificationPresentationOptions = [.banner]
        var opened: [String] = []

        func userNotificationCenter(
            _ center: UNUserNotificationCenter, willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions { options }

        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
            opened.append(response.notification.request.content.userInfo["page"] as? String ?? "")
        }
    }

    private func request(_ id: String, page: String = "") -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        (content.title, content.subtitle, content.body, content.userInfo) = ("Title", "Subtitle", "Body", ["page": page])
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }

    @Test("A notification reaches the host, and a click on it the delegate, once")
    func showsAndOpens() async throws {
        let center = UNUserNotificationCenter.current(), delegate = Delegate()
        var shown: [TepNotification] = []
        // The hosts in other tests set their own, so this is set again before each use.
        let show: @MainActor (TepNotification) -> Bool = { shown.append($0); return true }
        TepPlatformNotifications.show = show
        center.delegate = delegate
        defer { (TepPlatformNotifications.show, center.delegate) = (nil, nil) }

        #expect(try await center.requestAuthorization(options: .alert))
        TepPlatformNotifications.show = show
        try await center.add(request("a", page: "messages"))
        #expect(shown == [TepNotification(id: "a", title: "Title", subtitle: "Subtitle", body: "Body")])

        TepPlatformNotifications.opened?("unknown")
        TepPlatformNotifications.opened?("a")
        TepPlatformNotifications.opened?("a")
        for _ in 0..<20 { await Task.yield() }
        #expect(delegate.opened == ["messages"])

        // In front, the delegate can keep it from being shown. The windows of other tests may not be in front.
        let window = ObjectIdentifier(delegate)
        TepAppLifecycle.shared.windowChanged(window, to: .active)
        defer { TepAppLifecycle.shared.windowClosed(window) }
        delegate.options = []
        TepPlatformNotifications.show = show
        try await center.add(request("b"))
        #expect(shown.count == 1)

        // Or only have the badge.
        var badge: String?
        let content = UNMutableNotificationContent()
        content.badge = 3
        for (options, expected) in [(UNNotificationPresentationOptions(), nil), (.badge, "3")] {
            delegate.options = options
            (TepPlatformNotifications.show, TepPlatformDock.setBadge) = (show, { badge = $0 })
            try await center.add(UNNotificationRequest(identifier: "c", content: content, trigger: nil))
            #expect(badge == expected && shown.count == 1)
        }
        TepPlatformDock.setBadge = nil
    }

    @Test("The center can be asked for on any thread")
    func otherThreads() async {
        let other = await Task.detached { UNUserNotificationCenter.current() }.value
        #expect(other === UNUserNotificationCenter.current())
    }

    @Test("Without a host there is no permission, and adding one fails")
    func withoutHost() async throws {
        let center = UNUserNotificationCenter.current(), delegate = Delegate()
        TepPlatformNotifications.show = nil
        center.delegate = delegate
        defer { center.delegate = nil }
        #expect(try await center.requestAuthorization(options: .alert) == false)
        TepPlatformNotifications.show = nil
        await #expect(throws: UNError.self) { try await center.add(request("a")) }
    }
}
