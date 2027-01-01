import SwiftUI

// What few apps write: layouts with guides of their own, options of texts, tables and pictures. Apple's compiler and ours
// have to take all of it.

@available(macOS 27, iOS 27, *)
struct OwnGuides: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { .zero }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        subviews.first.map { $0.dimensions(in: proposal)[guide] }
    }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { ViewSpacing() }
}
@available(macOS 27, iOS 27, *)
struct RareForms: View {
    @State private var chosen = 0
    @State private var rows = [1, 2]
    @State private var showsSheet = false
    var body: some View {
        VStack {
            AnyLayout(GridLayout(alignment: .leading, horizontalSpacing: 3, verticalSpacing: 3)) { GridRow { Text("a") } }
            AnyLayout(OwnGuides()) { Text("a") }
            Text("a").draggable(Color.red).draggable(Image(systemName: "star"))
            Text("a").itemProvider { nil }.textScale(.secondary, isEnabled: true)
            Text("a").speechAdjustedPitch(1).speechAlwaysIncludesPunctuation().speechAnnouncementsQueued().speechSpellsOutCharacters().accessibilityTextContentType(.console)
            Circle().fill(.red).stroke(.blue, lineWidth: 2).strokeBorder(.green, lineWidth: 1)
            Text("a").clipShape(.buttonBorder).background(.red, in: .buttonBorder)
            Text("a").transition(OpacityTransition().animation(.default)).transition(.scale.animation(.default).combined(with: .opacity))
            Text("a").visualEffect { content, proxy in
                content.blur(radius: 1).offset(x: proxy.size.width).scaleEffect(x: 1, y: 2, anchor: .top).rotation3DEffect(.degrees(3), axis: (x: 1, y: 0, z: 0)).hueRotation(.degrees(3))
            }
            #if os(macOS)
            Text("a").onCommand(#selector(NSResponder.selectAll(_:))) {}.pointerStyle(.frameResize(position: .bottom, directions: .all))
            #endif
        }
        VStack {
            List { ForEach($rows, id: \.self, editActions: .all) { $row in Text("\(row)") }.onDelete { _ in }.onMove { _, _ in } }
            TimelineView(.periodic(from: .now, by: 1)) { context in Text(context.date, style: .time).onTapGesture {  } }
            Text("a").symbolEffect(.wiggle.custom(angle: 3), value: chosen)
            Image(systemName: "star").symbolVariableValueMode(.draw).symbolColorRenderingMode(.gradient)
            GeometryReader { proxy in Text("\(proxy.size.width)") }
            TabView(selection: $chosen) { Tab("a", systemImage: "star", value: 0) { Text("a") }.badge(3).popover(isPresented: $showsSheet) { Text("p") } }
        }
        .toolbar {
            #if !os(macOS)
            ToolbarItem(placement: .topBarPinnedTrailing) { Button("a") {} }
            #endif
            ToolbarItem(placement: .automatic) { Button("a") {} }.sharedBackgroundVisibility(.hidden).contentMarginsRemoved()
            ToolbarItem(id: "a", placement: .automatic) { Button("a") {} }.visibilityPriority(.high)
        }
        #if os(macOS)
        .toolbar(.visible, for: .windowToolbar)
        #endif
    }
}
@available(macOS 27, iOS 27, *)
@MainActor func rareValues(_ values: EnvironmentValues, _ size: UserInterfaceSizeClass?) {
    let renderer = ImageRenderer(content: Text("a"))
    renderer.scale = 2; renderer.proposedSize = .init(width: 30, height: 30); renderer.isOpaque = true
    #if os(macOS)
    _ = renderer.nsImage
    #else
    _ = renderer.uiImage
    #endif
    _ = renderer.cgImage
    renderer.render { size, draw in _ = size.width }
    var behavior: TableColumnCustomizationBehavior = [.reorder]
    _ = behavior.insert(.resize); behavior.formUnion(.visibility); _ = behavior.contains(.resize); _ = behavior.subtracting(.resize)
    _ = Circle().sizeThatFits(.unspecified); _ = Circle().path(in: .zero); _ = Capsule().style; _ = Rectangle().inset(by: 3).path(in: .zero)
    _ = AttributeScopes.SwiftUIAttributes.self
    var text = AttributedString("a"); text.font = .body; text.foregroundColor = .red; text.swiftUI.font = .title; text.underlineStyle = .single; text.kern = 2
    _ = text.runs[\.font].map { $0.0 }
    _ = (Font.body.resolve(in: EnvironmentValues().fontResolutionContext).isSmallCaps)
    _ = InterfaceOrientation.portrait.id
    _ = EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1)
    _ = Color.red.resolve(in: values).linearRed
}
