import SwiftUI

// Forms that apps write now and then. Apple's compiler and ours have to take all of them.

@available(macOS 27, iOS 27, *)
struct Sample: PreviewModifier {
    static func makeSharedContext() async throws -> Int { 1 }
    func body(content: Content, context: Int) -> some View { content.tag(context) }
}
@available(macOS 27, iOS 27, *)
struct Mixed: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.$isOn.wrappedValue.toggle() } label: { Text(configuration.isMixed ? "-" : configuration.isOn ? "x" : "") }
    }
}
@available(macOS 27, iOS 27, *)
struct Dates: DatePickerStyle {
    func makeBody(configuration: Configuration) -> some View { DatePicker(selection: configuration.$selection) { configuration.label } }
}
@available(macOS 27, iOS 27, *)
struct Fold: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View { Toggle(isOn: configuration.$isExpanded) { configuration.label }; if configuration.isExpanded { configuration.content } }
}
@available(macOS 27, iOS 27, *)
struct Dial: GaugeStyle {
    func makeBody(configuration: Configuration) -> some View { HStack { configuration.minimumValueLabel; configuration.currentValueLabel; configuration.maximumValueLabel } }
}
@available(macOS 27, iOS 27, *)
struct Shifted: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews.layoutDirection == .leftToRight ? .zero : .zero }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { 5 }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { ViewSpacing() }
}
@available(macOS 27, iOS 27, *)
struct Waves: InsettableShape {
    var inset = 0.0
    func path(in rect: CGRect) -> Path { Circle().path(in: rect) }
    func inset(by amount: CGFloat) -> Self { Waves(inset: inset + amount) }
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
}
@available(macOS 27, iOS 27, *)
final class Model: ObservableObject { @Published var name = "" }
@available(macOS 27, iOS 27, *)
struct Row: Identifiable { let id: Int; var name: String }

@available(macOS 27, iOS 27, *)
struct Everything: View {
    @EnvironmentObject var model: Model
    @ObservedObject var other = Model()
    @Environment(\.backgroundStyle) var backgroundStyle
    @Environment(\.contentTransition) var transition
    @Environment(\.allowedDynamicRange) var range
    @State var rows: [Row] = []
    @State var date = Date()
    @State var selected: Row.ID?
    @State var isOn = false
    var wrapper: EnvironmentObject<Model>.Wrapper { $model }

    var body: some View {
        VStack {
            Image(systemName: "star").symbolRenderingMode(.hierarchical).resizable().symbolVariableValueMode(.draw).resizable()
            TextField("a", text: $model.name)
            TextField("a", text: $other.name)
            ForEach($rows) { $row in TextField("n", text: $row.name) }
            Table(of: Row.self, selection: $selected) {
                TableColumn("Name") { (row: Row) in Text(row.name) }.width(40).alignment(.numeric)
            } rows: {
                ForEach(rows) { row in
                    TableRow(row).contextMenu { Button("a") {} }.draggable("a").onHover { _ in }.selectionDisabled(true)
                }
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if context.cadence <= .seconds { Text(context.date, style: .time) }
            }
            Rectangle().fill(.red).strokeBorder(.blue, lineWidth: 2, antialiased: false).stroke(.green, style: StrokeStyle(lineWidth: 1), antialiased: true)
            Circle().strokeBorder(.red, style: StrokeStyle(lineWidth: 2), antialiased: true)
            Text("x").visualEffect { content, proxy in content.offset(x: proxy.size.width).scaleEffect(x: 1, y: 2, anchor: .top).blur(radius: 1).hueRotation(.degrees(1)) }
            Button("g") {}.buttonStyle(.glassProminent)
            Text("a").accessibilityAction(.showMenu) {}.accessibilityAction(.delete) {}
            Text("a").transition(.symbolEffect(.disappear, options: .default)).transition(.opacity.animation(.default))
        }
        .toolbar {
            #if !os(macOS)
            ToolbarItem(placement: .largeSubtitle) { Text("s") }
            #endif
            ToolbarItem(placement: .accessoryBar(id: "a")) { Text("s") }
            ToolbarTitleMenu()
        }
        .searchable(text: $model.name, placement: .toolbarPrincipal)
    }
}
@available(macOS 27, iOS 27, *)
struct Tabs: View {
    @State var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            Tab("a", systemImage: "star", value: 0) { Text("a") }.disabled(true).help("h").contextMenu { Button("x") {} }.draggable("a")
                .swipeActions(edge: .trailing) { Button("x") {} }.accessibilityInputLabels(["a"], isEnabled: true)
            TabSection("s") { Tab("b", systemImage: "star", value: 1) { Text("a") } }.sectionActions { Button("x") {} }.defaultSectionExpansion(.automatic)
        }
    }
}
@available(macOS 27, iOS 27, *)
@MainActor func lessCommonValues(_ geometry: ScrollGeometry, _ context: GraphicsContext, _ color: Color, _ binding: Binding<Row>, _ proxy: GeometryProxy) {
    _ = (geometry.bounds, binding.id, Color.red.resolve(in: EnvironmentValues()).cgColor)
    _ = (Edge.top.rawValue, Axis.vertical.rawValue, HorizontalEdge.leading.rawValue, RoundedRectangle(cornerRadius: 3).cornerSize)
    let edges = EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1)
    _ = (edges, SensoryFeedback.impact(weight: .heavy), ControlSize.large)
    var traits: AccessibilityTraits = [.isButton]
    _ = traits.insert(.isHeader); traits.formUnion(.isLink); _ = traits.contains(.isButton); _ = traits.remove(.isLink)
    var technologies: AccessibilityTechnologies = [.voiceOver]
    _ = technologies.insert(.switchControl); _ = technologies.contains(.voiceOver)
    let renderer = ImageRenderer(content: Text("a")); renderer.scale = 2; _ = renderer.cgImage
    _ = PagingScrollTargetBehavior.paging
    _ = VerticalAlignment.center.combineExplicit([1, nil])
    let pictures = context
    pictures.fill(Path(CGRect.zero), with: .foreground)
}
@available(macOS 27, iOS 27, *)
#Preview("a", traits: .sizeThatFitsLayout, .modifier(Sample())) { @Previewable @State var on = false; Toggle("a", isOn: $on) }
