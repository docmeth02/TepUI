import SwiftUI

/// Windows and covers whose content asks for a color scheme.
struct SchemesScreen: View {
    @State private var scheme: ColorScheme?
    @State private var covers = false
    @State private var asks = false

    var body: some View {
        VStack(spacing: 12) {
            Text("Schemes")
            Rectangle().fill(.background).frame(width: 200, height: 60).accessibilityLabel("the window")
            Button("Dark window") { scheme = .dark }
            Button("Own window") { scheme = nil }
            Button("Cover") { covers = true }
            Text("asks").preferredColorScheme(scheme)
        }
        .fullScreenCover(isPresented: $covers) {
            VStack(spacing: 12) {
                Text("In the cover")
                Rectangle().fill(.background).frame(width: 200, height: 60).accessibilityLabel("the cover")
                Button("Ask") { asks = true }
                Button("Down") { covers = false }
            }
            .preferredColorScheme(.dark)
            .alert("An alert", isPresented: $asks) { Button("Fine") {} }
        }
    }
}
