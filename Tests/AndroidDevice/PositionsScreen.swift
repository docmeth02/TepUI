import SwiftUI

/// A view that is centered on a point and gets another size by itself.
struct PositionsScreen: View {
    private struct Grower: View {
        @State private var isLarge = false
        var body: some View {
            Button(isLarge ? "a much longer title" : "short") { isLarge.toggle() }
        }
    }

    var body: some View {
        VStack {
            Text("positions")
            ZStack {
                Color.gray.opacity(0.3).accessibilityElement().accessibilityLabel("space")
                Grower().position(x: 150, y: 100)
            }
            .frame(width: 300, height: 200)
        }
    }
}
