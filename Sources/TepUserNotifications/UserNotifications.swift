// UserNotifications for local notifications that are shown at once. There are no triggers, actions or attachments.

import Foundation
import TepCore

public final class UNNotificationSound: Equatable, Sendable {
    public static let `default` = UNNotificationSound()

    private init() {}

    public static func == (left: UNNotificationSound, right: UNNotificationSound) -> Bool { left === right }
}

public class UNNotificationContent: @unchecked Sendable {
    fileprivate struct Values {
        var title = "", subtitle = "", body = ""
        var threadIdentifier = "", categoryIdentifier = ""
        var badge: Int?
        var sound: UNNotificationSound?
        var userInfo: [AnyHashable: Any] = [:]
    }

    fileprivate var values: Values

    public init() { values = Values() }
    fileprivate init(_ values: Values) { self.values = values }

    public var title: String { values.title }
    public var subtitle: String { values.subtitle }
    public var body: String { values.body }
    public var threadIdentifier: String { values.threadIdentifier }
    public var categoryIdentifier: String { values.categoryIdentifier }
    public var badge: Int? { values.badge }
    public var sound: UNNotificationSound? { values.sound }
    public var userInfo: [AnyHashable: Any] { values.userInfo }
}

public final class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable {
    public override var title: String { get { values.title } set { values.title = newValue } }
    public override var subtitle: String { get { values.subtitle } set { values.subtitle = newValue } }
    public override var body: String { get { values.body } set { values.body = newValue } }
    public override var threadIdentifier: String { get { values.threadIdentifier } set { values.threadIdentifier = newValue } }
    public override var categoryIdentifier: String { get { values.categoryIdentifier } set { values.categoryIdentifier = newValue } }
    public override var badge: Int? { get { values.badge } set { values.badge = newValue } }
    public override var sound: UNNotificationSound? { get { values.sound } set { values.sound = newValue } }
    public override var userInfo: [AnyHashable: Any] { get { values.userInfo } set { values.userInfo = newValue } }
}

/// No kind of trigger exists, so that code that would schedule a notification doesn't compile instead of losing it.
public final class UNNotificationTrigger: Sendable {
    private init() {}
}

public final class UNNotificationRequest: Sendable {
    public let identifier: String
    public let content: UNNotificationContent
    public let trigger: UNNotificationTrigger?

    /// Later changes of the content don't count.
    public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) {
        self.identifier = identifier
        self.content = UNNotificationContent(content.values)
        self.trigger = trigger
    }
}

public final class UNNotification: Sendable {
    public let date: Date
    public let request: UNNotificationRequest

    init(_ request: UNNotificationRequest) { (date, self.request) = (Date(), request) }
}

public let UNNotificationDefaultActionIdentifier = "com.apple.UNNotificationDefaultActionIdentifier"

public final class UNNotificationResponse: Sendable {
    public let notification: UNNotification
    public let actionIdentifier: String

    init(_ notification: UNNotification) { (self.notification, actionIdentifier) = (notification, UNNotificationDefaultActionIdentifier) }
}

public struct UNAuthorizationOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let badge = Self(rawValue: 1 << 0), sound = Self(rawValue: 1 << 1), alert = Self(rawValue: 1 << 2)
    public static let provisional = Self(rawValue: 1 << 6)
}

public struct UNNotificationPresentationOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let badge = Self(rawValue: 1 << 0), sound = Self(rawValue: 1 << 1)
    public static let list = Self(rawValue: 1 << 3), banner = Self(rawValue: 1 << 4)
}

public enum UNAuthorizationStatus: Int, Sendable {
    case notDetermined, denied, authorized, provisional
}

public final class UNNotificationSettings: Sendable {
    public let authorizationStatus: UNAuthorizationStatus

    init(_ status: UNAuthorizationStatus) { authorizationStatus = status }
}

public struct UNError: Error, Sendable {
    public enum Code: Int, Sendable {
        case notificationsNotAllowed = 1
    }

    public let code: Code
}

public protocol UNUserNotificationCenterDelegate: AnyObject, Sendable {
    /// Asked while the app is in front. Without `.banner` or `.list` nothing is shown.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions
    /// The person has clicked a notification of this run of the app.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async
}

extension UNUserNotificationCenterDelegate {
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [] }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {}
}

/// Whether notifications are shown is up to the settings of the system. It doesn't tell apps on Linux, so the
/// authorization is given wherever there is something to show them.
@MainActor
public final class UNUserNotificationCenter {
    /// Older ones are taken back.
    private static let maximumDelivered = 500
    nonisolated private static let center = UNUserNotificationCenter()

    /// Apple's can be asked for anywhere, so this doesn't wait for the main thread.
    nonisolated public static func current() -> UNUserNotificationCenter { center }

    public weak var delegate: (any UNUserNotificationCenterDelegate)?
    private var delivered: [UNNotification] = []

    nonisolated private init() {}

    @discardableResult
    public func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool {
        TepPlatformNotifications.show != nil
    }

    public func notificationSettings() async -> UNNotificationSettings {
        UNNotificationSettings(TepPlatformNotifications.show != nil ? .authorized : .denied)
    }

    /// Tests say so themselves, as the phase of the app is shared with all others.
    var isInFront: @MainActor () -> Bool = { TepAppLifecycle.shared.phase == .active }

    /// Replaces the one with the same identifier.
    public func add(_ request: UNNotificationRequest) async throws {
        guard let show = TepPlatformNotifications.show else { throw UNError(code: .notificationsNotAllowed) }
        TepPlatformNotifications.opened = { [unowned self] in open($0) }
        let notification = UNNotification(request)
        let content = request.content
        // In front, the delegate decides about each part. A sound comes only with a notification.
        var options: UNNotificationPresentationOptions = [.badge, .sound, .list, .banner]
        if isInFront() {
            options = await delegate?.userNotificationCenter(self, willPresent: notification) ?? []
        }
        if options.contains(.badge), let badge = content.badge { TepPlatformDock.setBadge?(badge > 0 ? String(badge) : nil) }
        guard !options.isDisjoint(with: [.banner, .list]) else { return }
        let shown = show(TepNotification(
            id: request.identifier, title: content.title, subtitle: content.subtitle, body: content.body,
            playsSound: content.sound != nil && options.contains(.sound)
        ))
        guard shown else { throw UNError(code: .notificationsNotAllowed) }
        delivered.removeAll { $0.request.identifier == request.identifier }
        delivered.append(notification)
        let old = delivered.prefix(max(0, delivered.count - Self.maximumDelivered)).map(\.request.identifier)
        if !old.isEmpty { removeDeliveredNotifications(withIdentifiers: old) }
    }

    public func deliveredNotifications() async -> [UNNotification] { delivered }

    public func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        delivered.removeAll { identifiers.contains($0.request.identifier) }
        TepPlatformNotifications.remove?(identifiers)
    }

    public func removeAllDeliveredNotifications() {
        removeDeliveredNotifications(withIdentifiers: delivered.map(\.request.identifier))
    }

    private func open(_ id: String) {
        guard let index = delivered.firstIndex(where: { $0.request.identifier == id }) else { return }
        let response = UNNotificationResponse(delivered.remove(at: index))
        Task { await delegate?.userNotificationCenter(self, didReceive: response) }
    }
}
