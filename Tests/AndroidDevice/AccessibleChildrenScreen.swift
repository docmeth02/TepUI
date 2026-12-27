import SwiftUI

/// What only screen readers find in a view that has a menu.
struct AccessibleChildrenScreen: View {
    @State private var picked = "nothing"

    var body: some View {
        VStack(spacing: 20) {
            Text(verbatim: "picked \(picked)")
            Color.blue.frame(width: 300, height: 200)
                .contextMenu { Button("Pick it") { picked = "it" } }
                .accessibilityChildren {
                    HStack {
                        ForEach(0..<4) { cell in
                            Color.clear.accessibilityElement().accessibilityLabel(Text(verbatim: "cell \(cell)"))
                                .accessibilityAction { picked = "cell \(cell)" }
                        }
                    }
                }
        }
    }
}
