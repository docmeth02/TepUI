import SwiftUI

/// Keeps one row in the middle, however high the scroll view is.
struct LowerScrollScreen: View {
    @State private var height = 400.0
    @State private var told = 0

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: "is \(told) high")
            HStack {
                Button("Lower") { height = 200 }
                Button("Higher") { height = 400 }
                Button("Slowly lower") { withAnimation(.linear(duration: 0.5)) { height = 200 } }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<40, id: \.self) { row in
                            if row == 20 {
                                Color.red.frame(height: 40).named("current").id(row)
                            } else {
                                Text(verbatim: "row \(row)").frame(height: 40).id(row)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.containerSize.height }) { _, new in
                    told = Int(new.rounded())
                    Task { proxy.scrollTo(20, anchor: .center) }
                }
            }
            .frame(height: height).named("view")
            Spacer()
        }
        .padding()
    }
}
