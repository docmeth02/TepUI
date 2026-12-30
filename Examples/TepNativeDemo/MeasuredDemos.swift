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

/// An outline of an app's own: the lower left half of its room.
private struct Half: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// drawing.measured: what is made of the picture of a view. Each is on white, 80 by 40.
public struct TepViewEffectsDemoView: View {
    @State private var isChanged = false
    @State private var clicks = 0
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                place("invert") { Color(red: 1, green: 0, blue: 0).colorInvert() }
                place("gray") { Color(red: 0, green: 0, blue: 1).grayscale(1) }
                place("hue") { Color(red: 1, green: 0, blue: 0).hueRotation(.degrees(120)) }
                place("brighter") { Color(red: 0.2, green: 0.2, blue: 0.2).brightness(0.4) }
                place("contrast") { Color(red: 0.6, green: 0.6, blue: 0.6).contrast(3) }
                place("multiplied") { Color(red: 1, green: 1, blue: 0).colorMultiply(Color(red: 0, green: 1, blue: 1)) }
            }
            HStack(spacing: 12) {
                place("luminance") {
                    HStack(spacing: 0) { Color.black; Color.white }.luminanceToAlpha().colorInvert()
                }
                place("blur") { HStack(spacing: 0) { Color.black; Color.white }.blur(radius: isChanged ? 1 : 6) }
                place("background") { Text("II").foregroundStyle(.black).blur(radius: 3).frame(width: 60, height: 30).background(Color(red: 1, green: 0, blue: 0)) }
                place("circle mask") { Color(red: 1, green: 0, blue: 0).mask { Circle() } }
                place("half clear") { Color(red: 1, green: 0, blue: 0).mask(alignment: .leading) { Color.black.opacity(0.5).frame(width: isChanged ? 60 : 20) } }
                place("moved") { Color(red: 1, green: 0, blue: 0).frame(width: 20, height: 20).offset(x: 10).opacity(0.5).mask { Rectangle() } }
            }
            HStack(spacing: 12) {
                place("outline") { Color(red: 1, green: 0, blue: 0).clipShape(Half()) }
                place("circle") { Color(red: 1, green: 0, blue: 0).clipShape(Circle()) }
                place("around") { Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 20).clipShape(Half()).padding(10).background(Color(red: 0, green: 0, blue: 1)) }
                place("multiply") { Color(red: 1, green: 1, blue: 0); Color(red: 0, green: 1, blue: 1).frame(width: 40).blendMode(.multiply) }
                place("difference") { Color(red: 1, green: 1, blue: 1); Color(red: 1, green: 0, blue: 1).frame(width: 40).blendMode(.difference) }
                place("both") { Color(red: 1, green: 0, blue: 0).clipShape(Half()).colorInvert() }
            }
            HStack(spacing: 12) {
                place("plain line") { Color.black.frame(width: 1) }
                place("drawn line") { Color.black.frame(width: 1).frame(width: 80).saturation(0.5) }
                place("material") { stripes; Color.clear.background(.ultraThinMaterial).frame(width: 48) }
                place("glass") { stripes; Text(" ").frame(width: 48, height: 40).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20)) }
                ScrollView {
                    VStack {
                        Color.white.frame(height: 100)
                        Color(red: 1, green: 0, blue: 0).frame(height: 40).mask { Circle() }.saturation(0.999)
                    }
                }
                .frame(width: 80, height: 40)
                .accessibilityIdentifier("scrolled")
            }
            HStack(spacing: 12) {
                place("mesh") {
                    MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: [
                        Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1), Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1),
                    ])
                }
                place("raised") {
                    Canvas { context, _ in context.draw(Text("low\(Text("high").baselineOffset(8))"), at: CGPoint(x: 40, y: 20)) }
                }
            }
            Button("Clicked \(clicks)") { clicks += 1 }.saturation(0.5).blur(radius: 0.3)
            Button("Change") { isChanged.toggle() }
        }
        .padding()
    }

    /// Each 4 wide, black and white.
    private var stripes: some View {
        HStack(spacing: 0) { ForEach(0..<20) { index in index % 2 == 0 ? Color.black : Color.white } }
    }

    private func place(_ name: String, @ViewBuilder _ content: () -> some View) -> some View {
        ZStack { Color.white; content() }.frame(width: 80, height: 40).accessibilityIdentifier(name)
    }
}

/// Sections that stay in view, sections in a grid, and a long row of views.
public struct TepLazyStacksDemoView: View {
    @State private var presses = 0

    public init() {}

    private let red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)

    public var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(0..<4) { index in
                            Section {
                                Color.white.frame(height: 400)
                            } header: {
                                ZStack {
                                    red
                                    Button("Header \(index): \(presses)") { presses += 1 }.buttonStyle(.plain)
                                }
                                .frame(height: 40)
                                .accessibilityIdentifier("header \(index)")
                            } footer: {
                                blue.frame(height: 20).accessibilityIdentifier("footer \(index)")
                            }
                        }
                    }
                }
                .frame(width: 240, height: 200)
                .accessibilityIdentifier("down")
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10, pinnedViews: .sectionFooters) {
                        ForEach(0..<2) { section in
                            Section {
                                ForEach(0..<10) { item in
                                    Text("\(section).\(item)").frame(maxWidth: .infinity, minHeight: 40).accessibilityIdentifier("cell \(section).\(item)")
                                }
                            } header: {
                                red.frame(height: 20).accessibilityIdentifier("grid header \(section)")
                            } footer: {
                                blue.frame(height: 20).accessibilityIdentifier("grid footer \(section)")
                            }
                        }
                    }
                }
                .frame(width: 240, height: 200)
                .accessibilityIdentifier("grid")
            }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0, pinnedViews: [.sectionHeaders, .sectionFooters]) {
                    Section {
                        Color.white.frame(width: 1000, height: 60)
                    } header: {
                        red.frame(width: 40, height: 60).accessibilityIdentifier("start")
                    } footer: {
                        blue.frame(width: 20, height: 60).accessibilityIdentifier("end")
                    }
                }
            }
            .frame(width: 492, height: 80)
            .accessibilityIdentifier("across")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(0..<1000) { index in Text("Column \(index)").frame(width: 90, height: 40) }
                }
            }
            .frame(width: 492, height: 60)
            .accessibilityIdentifier("columns")
        }
        .padding()
    }
}

@_cdecl("tepui_demo_create_winui_lazy_stacks_session")
public func tepui_demo_create_winui_lazy_stacks_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { TepLazyStacksDemoView() } } ?? 0
}

@_cdecl("tepui_demo_create_winui_arrangements_session")
public func tepui_demo_create_winui_arrangements_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { TepArrangementsDemoView() } } ?? 0
}

@_cdecl("tepui_demo_create_winui_passages_session")
public func tepui_demo_create_winui_passages_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { TepPassagesDemoView() } } ?? 0
}

@_cdecl("tepui_demo_create_winui_view_effects_session")
public func tepui_demo_create_winui_view_effects_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { TepViewEffectsDemoView() } } ?? 0
}
