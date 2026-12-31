import SwiftUI

/// Two views that share the screen, and what a fold does with them.
struct ArrangementsScreen: View {
    @State private var taps = 0
    @State private var isOverlay = false
    @State private var hinge: DeviceHinge?
    @State private var covered = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("behind \(taps), hinge \(hinge.map { "\(Int($0.angle.degrees.rounded()))" } ?? "none")")
                Text("covered \(covered)")
                Button(isOverlay ? "Split" : "Overlay") { isOverlay.toggle() }
            }
            if isOverlay { both.arrangementViewStyle(.overlay) } else { both }
        }
        .background {
            Color.clear.onGeometryChange(for: Int.self) { proxy in
                proxy.reservedRegions(kind: .occlusion).map { Int($0.frame.height.rounded()) }.max() ?? 0
            } action: { covered = $0 }
            .ignoresSafeArea()
        }
        .onHingeChange { _, new in hinge = new.hinge }
    }

    private var both: some View {
        ArrangementView {
            Button("Front") { taps += 10 }.named("front").splitArrangementLayoutRatio(0.25)
        } secondary: {
            VStack {
                Color.clear.frame(height: 120)
                Button("Back") { taps += 1 }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .named("back")
        }
        .named("room")
    }
}
