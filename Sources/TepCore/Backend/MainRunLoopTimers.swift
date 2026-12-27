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
    private static var next: DispatchWallTime?
    private static var lastTurn: ContinuousClock.Instant?
    /// The first use of `RunLoop.main` makes it take the messages of Windows: not before that.
    private static let mayRun: Bool = {
        _ = RunLoop.main
        return tepui_runtime_leave_window_messages() != 0
    }()
    private static let source: any DispatchSourceTimer = {
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { takeTurn() } }
        source.activate()
        return source
    }()

    /// Called after each event and update, as Foundation doesn't tell when an app adds a timer. The turn itself wakes the
    /// windows too, which then have nothing to update: that is no reason for another one.
    static func mayHaveChanged(_ didSomething: Bool) {
        let since = lastTurn.map { $0.duration(to: .now) } ?? .seconds(1)
        if !didSomething, since < .milliseconds(5) { return }
        // While something moves, there is an update for each frame.
        wake(at: .now() + (since < .milliseconds(100) ? .milliseconds(100) : .milliseconds(20)))
    }

    private static func wake(at time: DispatchWallTime) {
        if let next, next <= time { return }
        next = time
        source.schedule(wallDeadline: time, leeway: .milliseconds(1))
    }

    private static func takeTurn() {
        next = nil
        guard mayRun else { return }
        // Fires what is due without waiting. The distant future if there is no timer.
        let due = RunLoop.main.limitDate(forMode: .default)
        lastTurn = .now
        guard let due, due < .distantFuture else { return }
        let seconds = min(max(due.timeIntervalSinceNow, 0.001), 86_400)
        wake(at: .now() + seconds)
    }
    #endif
}
