import Foundation
import TepCore
import TepWinUI

// Pages whose checks measure what a feature does, not only that it shows. Each view has an identifier to find it by.

private struct WidestKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// A modifier with a state of its own.
private struct Countable: ViewModifier {
    @State private var count = 0
    func body(content: Content) -> some View {
        HStack(spacing: 10) {
            content
            Button("Modifier \(count)") { count += 1 }
        }
    }
}

private struct Keeper: View {
    @State private var count = 0
    var body: some View { Button("Kept \(count)") { count += 1 } }
}

/// layout.measured: stacks, grids, splits, frames and what views tell of themselves.
public struct TepArrangementsDemoView: View {
    private struct Branch: Identifiable {
        let id: String
        var children: [Branch]?
    }

    @State private var isColumn = false
    @State private var widest: CGFloat = 0
    @State private var level = 0.25
    @State private var picture: URL?
    private let tree = [Branch(id: "Trunk", children: [Branch(id: "Twig"), Branch(id: "Leaf")]), Branch(id: "Stone")]
    public init() {}

    public var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) { lists }.frame(width: 380, alignment: .leading)
            VStack(alignment: .leading, spacing: 10) { frames }.frame(width: 380, alignment: .leading)
        }
        .padding()
    }

    @ViewBuilder private var lists: some View {
        ScrollView(.horizontal) {
            LazyHGrid(rows: [GridItem(.fixed(20), spacing: 4), GridItem(.fixed(30))], spacing: 6) {
                ForEach(0..<5) { index in Color.blue.frame(width: 40).accessibilityIdentifier("cell \(index)") }
            }
        }
        .frame(height: 60)
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(0..<200) { index in
                    Color.blue.frame(width: 50, height: 20).accessibilityIdentifier("chip \(index)")
                }
            }
        }
        .frame(height: 30)
        VStack(alignment: .leading) {
            OutlineGroup(tree, children: \.children) { Text($0.id) }
        }
        HSplitView {
            Color.blue.frame(minWidth: 60).accessibilityIdentifier("left part")
            VSplitView {
                Color.green.frame(minHeight: 20).accessibilityIdentifier("upper part")
                Color.orange.frame(minHeight: 20).accessibilityIdentifier("lower part")
            }
        }
        .frame(width: 300, height: 100)
        .accessibilityIdentifier("split")
        AsyncImage(url: picture) { phase in
            if let image = phase.image { image.accessibilityIdentifier("loaded") } else { Text(phase.error == nil ? "Waiting" : "Failed") }
        }
        Button("Load") {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("tepui-demo-picture.png")
            // 8 by 4 pixels.
            try? Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAECAIAAAA8r+mnAAAAEklEQVR4nGP4z8CAFWEXJUsCAFpeH+EeQoQoAAAAAElFTkSuQmCC")!.write(to: file)
            picture = file
        }
    }

    @ViewBuilder private var frames: some View {
        Text("Edge").padding(10).border(Color.red, width: 4).accessibilityIdentifier("bordered")
        HStack { Circle().fill(Color.blue).accessibilityIdentifier("round") }.frame(width: 60, height: 20)
        Text("Counted").modifier(Countable())
        let arrangement = isColumn ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) : AnyLayout(HStackLayout(spacing: 5))
        arrangement {
            Color.green.frame(width: 40, height: 20).accessibilityIdentifier("first of two")
            Keeper().accessibilityIdentifier("second of two")
        }
        Button("Turn") { isColumn.toggle() }
        HStack(spacing: 60) {
            Color.green.frame(width: 40, height: 20).accessibilityIdentifier("shifted").transformEffect(CGAffineTransform(translationX: 12, y: 4))
            Color.green.frame(width: 40, height: 20).accessibilityIdentifier("doubled").transformEffect(CGAffineTransform(scaleX: 2, y: 1.5))
            Color.green.frame(width: 40, height: 20).accessibilityIdentifier("leaning").transformEffect(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0))
        }
        HStack(spacing: 10) {
            Text("This one gives way to the other").lineLimit(1).accessibilityIdentifier("gives way")
            Text("This one stays whole").lineLimit(1).layoutPriority(1).accessibilityIdentifier("stays whole")
        }
        .frame(width: 220)
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(0..<4) { index in
                    Color.purple.frame(height: 20).containerRelativeFrame(.horizontal, count: 2, spacing: 10).accessibilityIdentifier("half \(index)")
                }
            }
        }
        .frame(width: 210)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(["Short", "The longest of them"], id: \.self) { word in
                Text(word).background { GeometryReader { Color.clear.preference(key: WidestKey.self, value: $0.size.width) } }
            }
            Color.red.frame(width: widest, height: 6).accessibilityIdentifier("as wide as the widest")
        }
        .onPreferenceChange(WidestKey.self) { widest = $0 }
        Gauge(value: level, in: 0...2) { Text("Level") } currentValueLabel: { Text(verbatim: "\(level)") }
            .frame(width: 200).accessibilityIdentifier("gauge")
        Button("Fill") { level = 1.5 }
    }
}

/// motion.measured: views on their way, whose places a check reads from frame to frame.
public struct TepPassagesDemoView: View {
    @State private var isShown = false
    @State private var isFaded = false
    @State private var runs = 0
    @State private var isRight = false
    @State private var start = Date()
    @Namespace private var places
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TimelineView(.periodic(from: start, by: 0.25)) { context in
                Text("Beat \(Int((context.date.timeIntervalSince(start) / 0.25).rounded()))")
            }
            Button("Pass") { withAnimation(.linear(duration: 1)) { isShown.toggle() } }
            HStack(spacing: 60) {
                place { if isShown { Color.green.accessibilityIdentifier("moved in").transition(.move(edge: .leading)) } }
                place { if isShown { Color.green.accessibilityIdentifier("offset in").transition(.offset(x: 0, y: 40)) } }
                place { if isShown { Color.green.accessibilityIdentifier("grown in").transition(.scale(scale: 0.2, anchor: .topLeading)) } }
                place { if isShown { Color.green.accessibilityIdentifier("one way").transition(.asymmetric(insertion: .move(edge: .bottom), removal: .opacity)) } }
            }
            Button("Run") { runs += 1 }
            Color.blue.frame(width: 40, height: 20).accessibilityIdentifier("phases")
                .phaseAnimator([0.0, 80.0], trigger: runs) { $0.offset(x: $1) } animation: { _ in .linear(duration: 0.4) }
            Color.blue.frame(width: 40, height: 20).accessibilityIdentifier("keys")
                .keyframeAnimator(initialValue: 0.0, trigger: runs) { $0.offset(x: $1) } keyframes: { _ in
                    LinearKeyframe(120, duration: 0.5)
                    LinearKeyframe(30, duration: 0.5)
                }
            Button("Swap") { withAnimation(.linear(duration: 1)) { isRight.toggle() } }
            HStack {
                if !isRight { Color.orange.frame(width: 40, height: 40).matchedGeometryEffect(id: "one", in: places).accessibilityIdentifier("at the left") }
                Spacer()
                if isRight { Color.orange.frame(width: 80, height: 20).matchedGeometryEffect(id: "one", in: places).accessibilityIdentifier("at the right") }
            }
            .frame(width: 500, height: 50)
        }
        .padding()
    }

    private func place(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack { content() }.frame(width: 80, height: 40)
    }
}

@_cdecl("tepui_demo_create_winui_arrangements_session")
public func tepui_demo_create_winui_arrangements_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { TepArrangementsDemoView() } } ?? 0
}

@_cdecl("tepui_demo_create_winui_passages_session")
public func tepui_demo_create_winui_passages_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { TepPassagesDemoView() } } ?? 0
}
