import CTepRuntimeShims
import Dispatch
import Foundation

/// Fires the timers of the main run loop, and what `RunLoop.main.perform` leaves there. Apple's apps run that loop. Other
/// hosts have loops of their own and only drain the main queue, so a timer on that queue gives the run loop its turns.
@MainActor
enum MainRunLoopTimers {
    #if canImport(Darwin)
    static func mayHaveChanged(_ didSomething: Bool) {}
    #else
    /// A window at rest sleeps: there is one turn soon after something happened, and then one when a timer is due.
    private static var next: Date?
    private static var lastTurn: ContinuousClock.Instant?
    #if !os(Windows)
    private static let source: any DispatchSourceTimer = {
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { takeTurn() } }
        source.activate()
        return source
    }()
    #endif

    /// Called after each event and update, as Foundation doesn't tell when an app adds a timer. The turn itself wakes the
    /// windows too, which then have nothing to update: that is no reason for another one.
    static func mayHaveChanged(_ didSomething: Bool) {
        let since = lastTurn.map { $0.duration(to: .now) } ?? .seconds(1)
        if !didSomething, since < .milliseconds(5) { return }
        // While something moves, there is an update for each frame.
        wake(after: since < .milliseconds(100) ? 0.1 : 0.02)
    }

    private static func wake(after seconds: Double) {
        let time = Date(timeIntervalSinceNow: seconds)
        if let next, next <= time { return }
        next = time
        #if os(Windows)
        // The main queue has its turns in the middle of WinUI's work, and a turn of the run loop also takes a message.
        tepui_runtime_call_from_message_loop(UInt32(seconds * 1000)) { MainActor.assumeIsolated { MainRunLoopTimers.takeTurn() } }
        #else
        source.schedule(wallDeadline: .now() + seconds, leeway: .milliseconds(1))
        #endif
    }

    private static func takeTurn() {
        next = nil
        // Fires what is due without waiting. The distant future if there is no timer.
        let due = RunLoop.main.limitDate(forMode: .default)
        lastTurn = .now
        #if os(Windows)
        // The window takes what the timers changed when the main queue has something.
        DispatchQueue.main.async {}
        #endif
        guard let due, due < .distantFuture else { return }
        wake(after: min(max(due.timeIntervalSinceNow, 0.001), 86_400))
    }
    #endif
}
