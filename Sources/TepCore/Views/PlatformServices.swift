// What an app asks of the whole system rather than of a view: that the screen stays on, and whether it may quit.

import Foundation

/// Whether the screen stays on while the app shows. Apps ask with `UIApplication.isIdleTimerDisabled`, or with
/// `ProcessInfo.beginActivity(options: .idleDisplaySleepDisabled, reason:)` as on the Mac.
@MainActor
package enum TepPlatformScreen {
    /// Set by a host; told at once if the screen is to stay on already.
    public static var onKeepsOnChanged: (@MainActor (Bool) -> Void)? {
        didSet { if keepsOn { onKeepsOnChanged?(true) } }
    }

    public private(set) static var keepsOn = false

    static var isIdleTimerDisabled = false { didSet { update() } }
    static var activities = 0 { didSet { update() } }

    private static func update() {
        let wanted = isIdleTimerDisabled || activities > 0
        guard wanted != keepsOn else { return }
        keepsOn = wanted
        onKeepsOnChanged?(wanted)
    }
}

/// Whether the computer stays awake while the app runs, though its screen may turn off. Apps ask with
/// `ProcessInfo.beginActivity(options: .idleSystemSleepDisabled, reason:)`, which `.userInitiated` contains.
@MainActor
package enum TepPlatformSleep {
    /// Set by a host; told at once if the computer is to stay awake already.
    public static var onStaysAwakeChanged: (@MainActor (Bool) -> Void)? {
        didSet { if staysAwake { onStaysAwakeChanged?(true) } }
    }

    public static var staysAwake: Bool { activities > 0 }

    static var activities = 0 {
        didSet { if (oldValue > 0) != staysAwake { onStaysAwakeChanged?(staysAwake) } }
    }
}

#if !canImport(Darwin)
/// What `beginActivity` returns. Ending it twice does nothing.
private final class TepActivity: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = true
    let options: ProcessInfo.ActivityOptions

    init(_ options: ProcessInfo.ActivityOptions) { self.options = options }

    @MainActor
    func count(_ change: Int) {
        if options.contains(.idleDisplaySleepDisabled) { TepPlatformScreen.activities += change }
        if options.contains(.idleSystemSleepDisabled) { TepPlatformSleep.activities += change }
    }

    func close() -> Bool {
        lock.withLock {
            defer { isOpen = false }
            return isOpen
        }
    }
}

public extension ProcessInfo {
    struct ActivityOptions: OptionSet, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }

        public static let idleDisplaySleepDisabled = Self(rawValue: 1 << 40)
        public static let idleSystemSleepDisabled = Self(rawValue: 1 << 20)
        public static let suddenTerminationDisabled = Self(rawValue: 1 << 14)
        public static let automaticTerminationDisabled = Self(rawValue: 1 << 15)
        public static let animationTrackingEnabled = Self(rawValue: 1 << 45)
        public static let trackingEnabled = Self(rawValue: 1 << 46)
        public static let userInitiated = Self(rawValue: 0x00FF_FFFF | (1 << 20))
        public static let userInitiatedAllowingIdleSystemSleep = Self(rawValue: 0x00FF_FFFF & ~(1 << 20))
        public static let userInteractive: Self = [.userInitiated, .latencyCritical]
        public static let background = Self(rawValue: 0xFF)
        public static let latencyCritical = Self(rawValue: 0xFF_0000_0000)
    }

    /// Until `endActivity(_:)`, the screen stays on with `.idleDisplaySleepDisabled`, and the computer awake with
    /// `.idleSystemSleepDisabled`. The other options have no effect.
    func beginActivity(options: ActivityOptions = [], reason: String) -> any NSObjectProtocol {
        let activity = TepActivity(options)
        Task { @MainActor in activity.count(1) }
        return activity
    }

    func endActivity(_ activity: any NSObjectProtocol) {
        guard let activity = activity as? TepActivity, activity.close() else { return }
        Task { @MainActor in activity.count(-1) }
    }

    func performActivity(options: ActivityOptions = [], reason: String, using block: @escaping () -> Void) {
        let activity = beginActivity(options: options, reason: reason)
        block()
        endActivity(activity)
    }
}
#endif

/// For hosts: whether the app may quit.
@MainActor
package enum TepAppTermination {
    static var proceed: (@MainActor () -> Void)?

    /// Asks the app's `NSApplicationDelegate`. If the answer is no, the app stays. An app that answers
    /// `.terminateLater`, to save something first, replies with `NSApplication.reply(toApplicationShouldTerminate:)`;
    /// `proceed` is called if that is yes.
    public static func canQuit(orLater proceed: @escaping @MainActor () -> Void) -> Bool {
        #if os(macOS) && !targetEnvironment(macCatalyst) && canImport(AppKit)
        return true
        #else
        // Still waiting for the last answer.
        guard self.proceed == nil else { return false }
        switch NSApplication.shared.delegate?.applicationShouldTerminate(.shared) ?? .terminateNow {
        case .terminateNow: return true
        case .terminateCancel: return false
        case .terminateLater:
            self.proceed = proceed
            return false
        }
        #endif
    }

    static func reply(_ quits: Bool) {
        let proceed = proceed
        self.proceed = nil
        if quits { proceed?() }
    }
}
