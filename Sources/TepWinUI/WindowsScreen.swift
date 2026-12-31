#if os(Windows)
import WinSDK

/// Keeps the screen on, and with it the computer, or only the computer. Windows forgets this when the thread that asked ends,
/// so it is asked on the UI thread, which lasts as long as the app.
@MainActor
enum WindowsScreen {
    private static let continuous: UInt32 = 0x8000_0000, systemRequired: UInt32 = 0x1, displayRequired: UInt32 = 0x2

    static var keepsOn = false { didSet { update() } }
    static var staysAwake = false { didSet { update() } }

    /// Each call replaces what the last one asked for.
    private static func update() {
        var state = continuous
        if keepsOn { state |= systemRequired | displayRequired }
        if staysAwake { state |= systemRequired }
        _ = SetThreadExecutionState(EXECUTION_STATE(state))
    }
}
#endif
