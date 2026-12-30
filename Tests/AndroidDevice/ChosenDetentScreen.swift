import SwiftUI

/// A sheet with heights that the app and a person choose, a view that hides the status bar, and texts with room for lines.
struct ChosenDetentScreen: View {
    @State private var isPresented = false
    @State private var detent = PresentationDetent.height(240)
    @State private var hidesBar = false

    var body: some View {
        VStack(spacing: 12) {
            Button("Sheet") { isPresented = true }
            Button("Bar") { hidesBar.toggle() }
            Text(verbatim: "one line").background(Color.yellow).named("one")
            Text(verbatim: "three lines").lineLimit(3, reservesSpace: true).background(Color.yellow).named("three")
            Spacer()
        }
        .statusBarHidden(hidesBar)
        .sheet(isPresented: $isPresented) {
            VStack {
                Text(verbatim: detent == .large ? "all of it" : detent == .medium ? "half of it" : "low")
                Button("Half") { detent = .medium }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .presentationDetents([.height(240), .medium, .large], selection: $detent)
            .presentationDragIndicator(.hidden)
        }
    }
}
