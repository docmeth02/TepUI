import SwiftUI

// More forms that apps write now and then, and what types conform to. Apple's compiler and ours have to take all of them.

@available(macOS 27, iOS 27, *)
@Observable final class MoreModel { var name = "a"; var number = 1; var on = false }

func same<T: Equatable>(_ type: T.Type) {}
func ordered<T: Comparable>(_ type: T.Type) {}
func identified<T: Identifiable>(_ type: T.Type) {}
func sent<T: Sendable>(_ type: T.Type) {}
func collection<T: RandomAccessCollection>(_ type: T.Type) {}

@available(macOS 27, iOS 27, *)
@MainActor func conformances() {
    same(SimultaneousGesture<DragGesture, MagnifyGesture>.Value.self)
    same(SequenceGesture<LongPressGesture, DragGesture>.Value.self)
    same(ExclusiveGesture<LongPressGesture, DragGesture>.Value.self)
    same(LayoutSubviews.self); same(LayoutSubview.self)
    same(SensoryFeedback.Weight.self)
    ordered(TimelineViewDefaultContext.Cadence.self); ordered(ToolbarItemVisibilityPriority.self)
    identified(Bindable<MoreRow>.self); identified(InterfaceOrientation.self)
    sent(AnyLayout.self)
    collection(SubviewsCollectionSlice.self); collection(SubviewsCollection.self)
    same(ConcentricRectangle.AnimatableData.self)
    _ = ControlSize.allCases; _ = Edge.Corner.allCases
}
@available(macOS 27, iOS 27, *)
@Observable final class MoreRow: Identifiable { let id = 1; var name = "" }

@available(macOS 27, iOS 27, *)
struct MoreForms: View {
    @State private var model = MoreModel()
    @State private var number = 1.0
    @State private var chosen = 0
    @State private var text = "abc"
    @State private var selection: TextSelection?
    @State private var order = [KeyPathComparator(\MoreRow.name)]
    var body: some View {
        @Bindable var model = model
        VStack {
            Stepper("a", value: $number, in: 0...3, step: 0.5, format: .number) { _ in }
            Stepper("a", value: $number, step: 0.5, format: .number)
            Stepper(value: $number, in: 0...3, format: .number) { Text("a") }
            Picker("a", image: ImageResource(name: "x", bundle: .main), selection: $chosen) { Text("1").tag(1) }
            Picker("a", selection: $chosen) { Text("1").tag(1) } currentValueLabel: { Text("now") }
            Picker("a", systemImage: "star", selection: $chosen) { Text("1").tag(1) } currentValueLabel: { Text("now") }
            Text("a").task(name: "load") { }.task(id: chosen, name: "load", priority: .background) { }
            Text("a").focusedSceneValue(model).focusedValue(model).focusedSceneObject(OldModel()).focusedObject(OldModel())
            Button("a") {}.buttonStyle(.glass).buttonStyle(.glassProminent)
            Text("Icon x") .opacity(0) .hidden()
        }
        VStack {
            TextField("a", text: $text, selection: $selection)
            Text(Date.now, format: .dateTime.hour()).monospacedDigit()
            Text(timerInterval: Date.now...Date.now.addingTimeInterval(9), countsDown: true)
            Text(.currentDate, format: .timer(countingDownIn: Date.now..<Date.now.addingTimeInterval(3)))
            Text(Date.now, style: .relative)
            ProgressView(timerInterval: Date.now...Date.now.addingTimeInterval(9), countsDown: false) { Text("a") } currentValueLabel: { Text("b") }
            Gauge(value: 0.5, in: 0...1) { Text("a") } currentValueLabel: { Text("b") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("1") } markedValueLabels: { Text("5").tag(0.5) }
            DisclosureGroup("a") { Text("b") }.disclosureGroupStyle(OwnDisclosure())
            Link("a", destination: URL(string: "https://example.com")!)
            ShareLink(item: "a", subject: Text("s"), message: Text("m"), preview: SharePreview("p", image: Image(systemName: "star")))
        }
        VStack {
            Slider(value: $number, in: 0...3, step: 1) { Text("a") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("3") } onEditingChanged: { _ in }
            Slider(value: $number, in: 0...3) { Text("a") } ticks: { SliderTick(1); SliderTick(2) { Text("two") } }
            GroupBox { Text("a") } label: { Label("b", systemImage: "star") }.groupBoxStyle(OwnBox())
            LabeledContent("a", value: 3, format: .number)
            LabeledContent { Text("a") } label: { Text("b"); Text("c") }
            ControlGroup { Button("a") {} } label: { Text("b") }
            Menu("a", systemImage: "star") { Button("a") {} } primaryAction: {}
            ViewThatFits(in: .horizontal) { Text("abc"); Text("a") }
            Text("a").gesture(DragGesture().simultaneously(with: MagnifyGesture()).onChanged { value in _ = (value.first?.translation, value.second?.magnification) })
            Text("a").onChange(of: chosen, initial: true) { old, new in _ = old + new }
        }
        Table(of: MoreRow.self, sortOrder: $order) {
            TableColumn("a") { Text($0.name) }
            TableColumn("b", sortUsing: KeyPathComparator(\MoreRow.name)) { Text($0.name) }
            TableColumn("c", value: \.name)
        } rows: { TableRow(MoreRow()) }
    }
}
final class OldModel: ObservableObject { @Published var a = 1 }
struct OwnDisclosure: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack { Button { configuration.isExpanded.toggle() } label: { configuration.label }; if configuration.isExpanded { configuration.content } }
    }
}
struct OwnBox: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View { VStack { configuration.label; configuration.content } }
}
@available(macOS 27, iOS 27, *)
struct MoreScenes: App {
    @State private var error: OldError?
    @State private var shown = false
    var body: some Scene {
        WindowGroup("a", id: "main", for: Int.self) { $value in Text("\(value)") } defaultValue: { 3 }
            .commands {
                CommandGroup(after: .newItem) { Button("a") {} }
                CommandMenu("b") { Button("a") {} }
                SidebarCommands(); ToolbarCommands(); TextEditingCommands(); TextFormattingCommands(); InspectorCommands()
            }
            .defaultSize(width: 300, height: 200).windowResizability(.contentSize)
        #if os(macOS)
        MenuBarExtra("a", image: "x") { Text("a") }
        MenuBarExtra("a", systemImage: "star", isInserted: $shown) { Text("a") }
        MenuBarExtra { Text("a") } label: { Text("b") }
        AlertScene("a", isPresented: $shown) { Button("b") {} } message: { Text("m") }
        Settings { Text("s") }
        Window("w", id: "w") { Text("w") }.keyboardShortcut("0")
        UtilityWindow("u", id: "u") { Text("u") }
        #endif
    }
}
struct OldError: Error {}
@available(macOS 27, iOS 27, *)
@MainActor func moreValues(_ values: FocusedValues, _ timeline: TimelineViewDefaultContext) {
    _ = TextSelection(range: "a".startIndex..<"a".endIndex)
    _ = timeline.cadence <= .seconds
    var set = Edge.Set.horizontal; set.insert(.top)
    _ = (Text("a") + Text("b")).bold()
    _ = Font.custom("x", size: 3, relativeTo: .body).weight(.bold).width(.condensed)
    _ = Color(red: 1, green: 0, blue: 0).opacity(0.5).mix(with: .blue, by: 0.3)
    _ = Animation.spring(.bouncy).delay(1).repeatCount(3).speed(2).logicallyComplete(after: 1)
    withAnimation(.default, completionCriteria: .removed) { } completion: { }
    _ = Path { $0.addArc(tangent1End: .zero, tangent2End: .zero, radius: 3); $0.addRelativeArc(center: .zero, radius: 1, startAngle: .zero, delta: .degrees(3)) }
        .trimmedPath(from: 0, to: 0.5).strokedPath(StrokeStyle(lineWidth: 3)).union(Path()).contains(.zero)
}
