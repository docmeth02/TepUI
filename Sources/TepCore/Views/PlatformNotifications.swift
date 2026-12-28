// What an app tells people while they are looking at something else: notifications, and the Mac's Dock.

import Foundation

/// A notification for a host to show.
public struct TepNotification: Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let body: String
    public let playsSound: Bool

    public init(id: String, title: String, subtitle: String = "", body: String = "", playsSound: Bool = false) {
        (self.id, self.title, self.subtitle, self.body, self.playsSound) = (id, title, subtitle, body, playsSound)
    }
}

@MainActor
public enum TepPlatformNotifications {
    /// Set by a host. The answer is whether it can show them.
    public static var show: (@MainActor (TepNotification) -> Bool)?
    /// Set by a host: takes back those with these identifiers.
    public static var remove: (@MainActor ([String]) -> Void)?
    /// Called by a host with the identifier of a notification that was clicked, after it has brought the app to the front.
    public static var opened: (@MainActor (String) -> Void)?
}

/// What stands for the app in the dock or taskbar.
@MainActor
public enum TepPlatformDock {
    /// Set by a host. Nil for no badge.
    public static var setBadge: (@MainActor (String?) -> Void)?
    /// Set by a host: asks for attention until the app is in front or, if it isn't urgent, only for a moment.
    public static var requestAttention: (@MainActor (_ isUrgent: Bool) -> Void)?
}

#if !(os(macOS) && !targetEnvironment(macCatalyst) && canImport(AppKit))
@MainActor
public final class NSDockTile {
    /// A dock on Linux shows only numbers.
    public var badgeLabel: String? {
        didSet { if badgeLabel != oldValue { TepPlatformDock.setBadge?(badgeLabel.flatMap { $0.isEmpty ? nil : $0 }) } }
    }

    init() {}
}

extension NSApplication {
    public enum RequestUserAttentionType: Int, Sendable {
        case criticalRequest = 0
        case informationalRequest = 10
    }

    /// Does nothing while the app is in front, as on the Mac.
    @discardableResult
    public func requestUserAttention(_ requestType: RequestUserAttentionType) -> Int {
        guard !isActive else { return 0 }
        TepPlatformDock.requestAttention?(requestType == .criticalRequest)
        return requestType.rawValue
    }
}
#endif
