import SwiftUI

/// A list that follows its current row until a person scrolls it, on a page that hears the keys.
struct FollowScreen: View {
    @State private var phases = ""
    @State private var keys = ""

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 20) {
                Text(verbatim: "phases\(phases)")
                Text(verbatim: "keys \(keys)")
                Button("Jump") { proxy.scrollTo(40, anchor: .top) }
                Button("Glide") { withAnimation { proxy.scrollTo(10, anchor: .top) } }
                ScrollView { LazyVStack(spacing: 0) { ForEach(0..<100) { Text(verbatim: "row \($0)").frame(height: 40).id($0) } } }
                    .onScrollPhaseChange { _, new in phases += " \(new.rawValue)" }
            }
        }
        .focusable()
        .onKeyPress { press in
            keys += press.characters
            return .handled
        }
    }
}
