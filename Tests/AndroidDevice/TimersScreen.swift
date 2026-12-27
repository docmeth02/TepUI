import Foundation
import SwiftUI

/// Timers of the main run loop, which Android's own loop doesn't know.
struct TimersScreen: View {
    private final class Ticker { var timer: Timer? }

    @State private var ticker = Ticker()
    @State private var ticks = 0
    @State private var performed = false

    var body: some View {
        VStack {
            Text(ticks < 5 ? "Counting" : "Counted")
            Text(performed ? "Performed" : "Waiting")
            Button("Perform") { RunLoop.main.perform { MainActor.assumeIsolated { performed = true } } }
        }
        .onAppear {
            let timer = Timer(timeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { ticks += 1 } }
            RunLoop.main.add(timer, forMode: .common)
            ticker.timer = timer
        }
        .onDisappear { ticker.timer?.invalidate() }
    }
}
