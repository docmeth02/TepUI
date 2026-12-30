import SwiftUI

/// Pages that grow out of what was tapped, and go back into it.
struct ZoomScreen: View {
    @Namespace private var space
    @State private var path: [Int] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 16) {
                Button("Open the photo") { path = [1] }
                // Long enough for a slow emulator's picture on the way.
                Button("Open it slowly") { withAnimation(.linear(duration: 40)) { path = [1] } }
                Color.red.frame(width: 60, height: 60).matchedTransitionSource(id: 1, in: space).named("photo")
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding()
            .navigationTitle("Photos")
            .navigationDestination(for: Int.self) { _ in
                Color.red.overlay { Text(verbatim: "the page") }.navigationTransition(.zoom(sourceID: 1, in: space))
                    .navigationTitle("Photo")
            }
        }
    }
}
