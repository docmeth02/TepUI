import Charts
import Foundation
import SwiftUI

// Forms of SwiftUI that differ from others by the types of their arguments only.

private struct Record: Identifiable {
    var id = UUID()
    var date = Date()
    var size: Double = 1
    var ratio: Float = 1
    var small: UInt8 = 1
    var large: Int64 = 1
    var name = "A"
    var children: [Record]?
}

struct TypedGradientForms: View {
    private let colors = Gradient(colors: [.red, .blue]).colorSpace(.device)

    var body: some View {
        VStack {
            Rectangle().fill(.linearGradient(colors, startPoint: .leading, endPoint: .trailing))
            Rectangle().fill(.radialGradient(colors, endRadius: 40))
            Rectangle().fill(.ellipticalGradient(colors))
            Rectangle().fill(.angularGradient(colors, startAngle: .zero, endAngle: .degrees(180)))
            Rectangle().fill(.conicGradient(colors))
            Rectangle().fill(.linearGradient(Color.red.gradient, startPoint: .top, endPoint: .bottom))
        }
    }
}

@available(macOS 27, iOS 27, *)
struct TypedTableForms: View {
    private let records = [Record()]
    private let title: LocalizedStringKey = "Done"
    @State private var order: [KeyPathComparator<Record>] = []

    var body: some View {
        Table(records, sortOrder: $order) {
            TableColumn("Date", value: \.date) { Text($0.date, style: .date) }
            TableColumn(title, value: \.size) { Text("\($0.size)") }
            TableColumn("Ratio", value: \.ratio) { Text("\($0.ratio)") }
            TableColumn("Small", value: \.small) { Text("\($0.small)") }
            TableColumn("Large", value: \.large) { Text("\($0.large)") }
            TableColumn("Name", value: \.name, comparator: .localized)
        }
    }
}

struct TypedTextForms: View {
    private let key: LocalizedStringKey = "Key"
    private let part = "Substring".dropFirst(3)
    private let rich = AttributedString("rich")
    private let link = URL(string: "https://example.com")!

    var body: some View {
        VStack {
            Text("Part \(part), \(rich)")
            ShareLink(key, item: link, subject: Text("Subject"), message: Text("Message"))
            ShareLink(key, item: "Text", subject: Text("Subject"), message: Text("Message"))
            ShareLink(item: link, subject: Text("Subject"), message: Text("Message"))
            ShareLink(item: "Text", subject: Text("Subject")) { Text("Share") }
            Text("A")
                .accessibilityAction(named: key) {}
                .navigationSubtitle(key)
                .typeSelectEquivalent(key)
                .accessibilityCustomContent(key, key)
                .accessibilityCustomContent(key, Text("Value"))
        }
    }
}

struct TypedGestureForms: View {
    @State private var place = CGPoint.zero
    @State private var picked: Record?
    @State private var days: Set<DateComponents> = []

    var body: some View {
        NavigationStack {
            VStack {
                Text("Tap")
                    .onTapGesture(count: 2, coordinateSpace: .named("page")) { place = $0 }
                    .onContinuousHover(coordinateSpace: .named("page")) { phase in
                        if case .active(let point) = phase { place = point }
                    }
                    .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("page")).onChanged { place = $0.location })
                    .gesture(SpatialTapGesture(count: 1, coordinateSpace: .named("page")).onEnded { place = $0.location })
                    .sensoryFeedback(.impact(weight: .heavy, intensity: 0.5), trigger: place)
                MultiButtons(picked: $picked)
                    .sensoryFeedback(trigger: place) { .success }
                    .sensoryFeedback(trigger: place) { old, new in old == new ? nil : .warning }
            }
            .drawingGroup(opaque: true, colorMode: .linear)
            .coordinateSpace(.named("page"))
            .navigationDestination(item: $picked) { Text($0.name) }
        }
    }

    private struct MultiButtons: View {
        @Binding var picked: Record?
        var body: some View { Button("Pick") { picked = Record() } }
    }
}

extension Record: Hashable {}

struct TypedAnimationForms: View {
    private enum Phase: CaseIterable { case small, large }
    private struct Values { var scale = 1.0; var turn = Angle.zero }
    @State private var count = 0
    private let stops = [1.0, 1.4, 0.9]

    var body: some View {
        VStack {
            PhaseAnimator([1.0, 1.5]) { Text("A").scaleEffect($0) } animation: { $0 > 1 ? .bouncy : .smooth }
            PhaseAnimator(Phase.allCases, trigger: count) { Text("B").opacity($0 == .small ? 0.5 : 1) } animation: { _ in nil }
            Text("C").keyframeAnimator(initialValue: Values(), repeating: true) { content, value in
                content.scaleEffect(value.scale).rotationEffect(value.turn)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    for stop in stops { LinearKeyframe(stop, duration: 0.2) }
                }
                KeyframeTrack(\.turn) { CubicKeyframe(.degrees(20), duration: 0.3) }
            }
            ProgressView(Progress(totalUnitCount: 3))
            OutlineGroup([Record()], children: \.children) { Text($0.name) }
            OutlineGroup([Record()], id: \.name, children: \.children) { Text($0.name) }
        }
    }
}

struct TypedCanvasForms: View {
    var body: some View {
        Canvas { context, size in
            let shading = context.resolve(.color(.red))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: shading)
        }
    }
}

struct TypedStorageForms: View {
    @AppStorage("columns") private var columns: TableColumnCustomization<Record>
    @SceneStorage("sceneColumns") private var sceneColumns: TableColumnCustomization<Record>

    var body: some View { Text("A") }
}

@available(macOS 27, iOS 27, *)
struct TypedChartForms: View {
    private let records = [Record()]

    var body: some View {
        Chart {
            PointMark(x: .value("Size", 3.0), y: 20)
            PointMark(x: .value("Size", 4.0))
            PointMark(y: .value("Size", 4.0))
        }
        .chartXAxis { AxisMarks { AxisGridLine(); AxisValueLabel() } }
        .chartYAxis { AxisMarks(values: [1, 2]) { AxisGridLine() } }
        .chartXAxisStyle { $0.background(.blue.opacity(0.1)) }
        .chartSymbolScale(["A": Circle(), "B": Circle()])
    }
}

struct TypedTitleForms: View {
    private let records = [Record()]
    private let title = Text("Title")
    private let key: LocalizedStringKey = "Key"
    private let name = "Name"
    @State private var text = ""
    @State private var isOpen = false
    @State private var order: [KeyPathComparator<Record>] = []

    var body: some View {
        VStack {
            Table(records, sortOrder: $order) {
                TableColumn(title) { Text($0.name) }
                TableColumn(title, value: \.name)
                TableColumn(title, value: \.name) { Text($0.name) }
                TableColumn(title, value: \.size) { Text("\($0.size)") }
                TableColumn(title, value: \.name, comparator: .localized)
            }
            Form {
                TextField(key, text: $text)
                SecureField(key, text: $text)
                SecureField(key, text: $text, prompt: title)
                Section(key) { Text("A") }
                Section(key, isExpanded: $isOpen) { Text("A") }
                ProgressView(key)
                ProgressView(key, value: 0.5)
                Menu(key) { Text("A") } primaryAction: {}
                ShareLink(title, item: name)
                Label(key, image: "picture")
                Label(name, image: "picture")
            }
            Text("A").help(title).help(key).help(name)
                .accessibilityLabel(key).accessibilityValue(key).accessibilityHint(key)
                .accessibilityInputLabels([key]).accessibilityInputLabels([title]).accessibilityInputLabels([name])
            Text("B")
                .fileDialogMessage(title).fileDialogMessage(key).fileDialogMessage(name)
                .fileDialogConfirmationLabel(title).fileDialogConfirmationLabel(key)
                .accessibilityRotor(title, entries: records, entryID: \.id, entryLabel: \.name)
                .accessibilityCustomContent(AccessibilityCustomContentKey(key, id: "one"), title)
                .alert(title, isPresented: $isOpen) {}
                .navigationTitle(title)
        }
    }
}

struct TypedScenes: Scene {
    private let title = Text("Title")

    var body: some Scene {
        WindowGroup(title) { Text("A") }
        WindowGroup(title, id: "group") { Text("A") }
        WindowGroup(title, id: "value", for: Int.self) { _ in Text("A") }
            .commands { CommandMenu(title) { Button("A") {} } }
        #if os(macOS) || os(Linux) || os(Windows)
        Window(title, id: "window") { Text("A") }
        #endif
    }
}
