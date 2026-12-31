import SwiftUI
import UniformTypeIdentifiers

// Less common forms of what SwiftUI offers. Each of them has to compile here as it does with Apple's SwiftUI.

struct Signed: Identifiable, Hashable, Codable {
    var id = 0
    var name = ""
    var children: [Signed]?
}

@available(macOS 27, iOS 27, *)
struct SignedGestures: View {
    @GestureState(reset: { _, transaction in transaction.animation = .default }) private var isDown = false
    @State private var size = 0.0

    var body: some View {
        Text("Gestures")
            .onTapGesture(count: 2, inputKinds: .all) { _ in }
            .onLongPressGesture(minimumDuration: 1, inputKinds: .all) {} onPressingChanged: { _ in }
            .gesture(TapGesture(count: 1, inputKinds: .all).onEnded {})
            .gesture(DragGesture(minimumDistance: 4, inputKinds: .all).onChanged { size = $0.velocity.width })
            .gesture(LongPressGesture(minimumDuration: 1, inputKinds: .all).updating($isDown) { now, state, _ in state = now })
            .gesture(MagnifyGesture(minimumScaleDelta: 0.1, inputKinds: .all))
            .gesture(RotateGesture(minimumAngleDelta: .degrees(2), inputKinds: .all))
            #if !os(iOS)
            .gesture(TapGesture().modifiers(.shift).onEnded { _ in })
            #endif
    }
}

@available(macOS 27, iOS 27, *)
struct SignedModifiers: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    @Environment(\.pixelLength) private var pixel
    @Environment(\.backgroundMaterial) private var material
    @Environment(\.isPresented) private var isPresented
    @Environment(\.keyboardShortcut) private var shortcut
    @Environment(\.fontResolutionContext) private var fonts
    @Environment(\.accessibilityShowBorders) private var borders
    @Environment(\.accessibilityPlayAnimatedImages) private var plays
    @Environment(\.symbolRenderingMode) private var mode
    @Environment(\.autocorrectionDisabled) private var corrects
    @State private var nothing: Int?
    @State private var count = 0

    var body: some View {
        VStack {
            Text("Tasks").task(name: "load") {}.task(id: count, name: "again", priority: .low) {}
            Text("Suggestions").searchSuggestions(.hidden, for: .content)
            Text("Links").onOpenURL(prefersInApp: true)
            Text("Edges").ignoresSafeArea(.all, edges: .top, alignment: .top)
            Text("Extended").backgroundExtensionEffect(isEnabled: count > 0)
            Text("Caps").font(.body.smallCaps(count > 0)).font(.body.lowercaseSmallCaps(true).uppercaseSmallCaps(false))
            Text("Spelled").speechSpellsOutCharacters().speechAdjustedPitch(0.2).speechAlwaysIncludesPunctuation().speechAnnouncementsQueued()
            Text("Kind").accessibilityTextContentType(.sourceCode)
            Text("Small").textScale(.secondary, isEnabled: count > 0)
            Text("Open").onTapGesture { openURL(URL(string: "https://example.com")!, prefersInApp: true) }
            #if !os(iOS)
            Button("Window") { Task { try await openWindow(id: "a", sharingBehavior: .requested) } }
            #endif
            Text("\(fonts.resolved(.body))")
        }
        .environment(\.openURL, OpenURLAction { _ in .systemAction(prefersInApp: true) })
        .sensoryFeedback(.selection(.on), trigger: count)
        .sensoryFeedback(.press(.button), trigger: count)
        .sensoryFeedback(.release(.slider), trigger: count)
        .sensoryFeedback(.impact, trigger: count)
        .sensoryFeedback(.pathComplete, trigger: count)
        .sensoryFeedback(.impact(weight: .heavy), trigger: count)
        .modifier(SignedModifier().concat(SignedModifier()))
        .modifier(SignedModifier().animation(.default))
        .modifier(SignedModifier().transaction { $0.animation = nil })
        .visualEffect { content, _ in content.blur(radius: 1).offset(x: 1).scaleEffect(1.1).opacity(0.9).hueRotation(.zero).rotationEffect(.zero) }
    }
}

@available(macOS 27, iOS 27, *)
extension Font.Context {
    func resolved(_ font: Font) -> Double { let one = font.resolve(in: self); return one.pointSize + (one.isBold || one.isItalic || one.isMonospaced ? 1 : 0) }
}

struct SignedModifier: ViewModifier {
    func body(content: Content) -> some View { content.padding(1) }
}

@available(macOS 27, iOS 27, *)
struct SignedInits: View {
    struct Alarm { var isOn = false }
    @State private var alarms = [Alarm(), Alarm()]
    @State private var items = [Signed()]
    @State private var chosen: Int?
    @State private var several: Set<Int> = []
    @State private var one = 1
    let configuration: ToggleStyleConfiguration?

    var body: some View {
        Form {
            AnyView(erasing: Text("Erased"))
            Toggle("All", sources: $alarms, isOn: \.isOn)
            Picker(sources: $alarms, selection: \.isOn) { Text("On").tag(true) } label: { Text("Which") } currentValueLabel: { Text("Now") }
            Gauge(value: 0.5) { Text("Gauge") } currentValueLabel: { Text("Half") } markedValueLabels: { Text("Mark").tag(0.5) }
            List($items, children: \.children) { $item in Text(item.name) }
            List($items, id: \.id, children: \.children, selection: $chosen) { $item in Text(item.name) }
            List($items, id: \.id, editActions: .all, selection: $chosen) { $item in Text(item.name) }
            List($items, id: \.id, editActions: .all, selection: $several) { $item in Text(item.name) }
            if let configuration { Toggle(configuration) }
            ForEach(items) { Text($0.name) }.onDelete(perform: Optional.none).onMove(perform: Optional.none)
        }
        .foregroundStyle(AngularGradient(stops: [.init(color: .red, location: 0)], center: .center, angle: .degrees(10)))
        .foregroundStyle(AnyGradient(Gradient(colors: [.red, .blue])))
        .foregroundStyle(Gradient(colors: [.red, .blue]).colorSpace(.perceptual))
        .foregroundStyle(Color.red.gradient.colorSpace(.device))
        .animation($one.transaction.animation, value: one)
        .keyboardShortcut(KeyboardShortcut("a", modifiers: .command, localization: .custom))
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Go") {} }.hidden(one > 1)
            ToolbarItem(placement: .primaryAction) { Button("On") {} }.sharedBackgroundVisibility(.hidden)
        }
    }
}

@available(macOS 27, iOS 27, *)
struct SignedShapes: View {
    @Namespace private var space
    var body: some View {
        ZStack {
            ConcentricRectangle(uniformTopCorners: .fixed(4), bottomLeadingCorner: .concentric, bottomTrailingCorner: .fixed(2))
            ConcentricRectangle(uniformLeadingCorners: .fixed(4), topTrailingCorner: .concentric, bottomTrailingCorner: .fixed(2))
            ConcentricRectangle(uniformTrailingCorners: .fixed(4), topLeadingCorner: .concentric, bottomLeadingCorner: .fixed(2))
            ConcentricRectangle(uniformBottomCorners: .fixed(4), topLeadingCorner: .concentric, topTrailingCorner: .fixed(2))
            Color.red.clipShape(.rect(corners: .concentric, isUniform: true))
            Color.red.clipShape(.rect(uniformTopCorners: .fixed(4), uniformBottomCorners: .fixed(2)))
            Color.red.clipShape(.rect(uniformLeadingCorners: .fixed(4), uniformTrailingCorners: .fixed(2)))
            Color.red.clipShape(.rect(topLeadingCorner: .fixed(4), topTrailingCorner: .fixed(2), bottomLeadingCorner: .concentric, bottomTrailingCorner: .fixed(1)))
            Circle().fill(.red).stroke(.blue, lineWidth: 2).strokeBorder(.green, lineWidth: 1)
            Circle().rotation(.degrees(4)).inset(by: 2)
            Circle().offset(x: 4).inset(by: 2)
            Circle().strokeBorder(.red, lineWidth: 2, antialiased: true)
            Circle().stroke(.red, style: StrokeStyle(lineWidth: 1), antialiased: false)
            Circle().stroke(.red, lineWidth: 1, antialiased: false)
        }
        .overlay { Canvas { context, size in
            let gradient = Color.red.gradient
            context.fill(Path(ellipseIn: .zero), with: .conicGradient(gradient, center: .zero))
            context.fill(Path(ellipseIn: .zero), with: .radialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 4))
            context.addFilter(.colorMatrix(ColorMatrix(), isPremultiplied: true))
            context.addFilter(.blur(radius: 1, options: .dithersResult))
            context.draw(context.resolve(Image("a")), at: CGPoint(x: 0, y: context.resolve(Image("a")).baseline))
        } }
    }
}

@available(macOS 27, iOS 27, *)
@MainActor
func signedValues(path: NavigationPath, edges: EdgeInsets, position: ScrollPosition, spring: Spring) throws {
    let kept = try JSONEncoder().encode(path.codable)
    _ = NavigationPath(try JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: kept))
    _ = try JSONEncoder().encode(UnitPoint.center)
    _ = try JSONEncoder().encode(Font.TextStyle.body)
    _ = try JSONEncoder().encode(Text.DateStyle.date)
    _ = try JSONEncoder().encode(NavigationSplitViewVisibility.all)
    _ = try JSONEncoder().encode(TableColumnCustomization<Signed>())
    _ = try JSONEncoder().encode(Angle.degrees(4))
    _ = try JSONEncoder().encode(HorizontalEdge.leading)
    _ = (Edge.Set(.top), VerticalEdge.Set(.top), HorizontalEdge.Set(.leading), HorizontalEdge.Set.all)
    _ = (Axis.allCases, Edge.allCases, TextAlignment.allCases, ContentMode.allCases, Visibility.allCases, ColorScheme.allCases, Font.TextStyle.allCases)
    _ = (DynamicTypeSize.allCases, ControlSize.allCases, LayoutDirection.allCases, HorizontalEdge.allCases, VerticalEdge.allCases, Image.Orientation.allCases)
    _ = (ColorSchemeContrast.allCases, Edge.Corner.allCases)
    _ = position.viewID
    _ = Binding(get: { 1 }, set: { _, transaction in _ = transaction.animation })
    _ = spring.force(fromValue: UnitPoint.zero, toValue: .center, position: .zero, velocity: .zero)
    _ = spring.settlingDuration(fromValue: UnitPoint.zero, toValue: .center, initialVelocity: .zero, epsilon: 0.1)
    _ = (CoordinateSpace.global.isGlobal, CoordinateSpace.local.isLocal)
    _ = RectangleCornerRadii(topLeading: 4)[.topLeading]
    _ = CGPoint(x: 1, y: 1).applying(ProjectionTransform())
    _ = (Image("a") == Image("a"), Text("a") == Text("a"))
    _ = DropProposal(withinApplication: .move, outsideApplication: .copy).operationOutsideApplication
    _ = (EventModifiers.capsLock, EventModifiers.numericPad)
    _ = (KeyboardShortcut.defaultAction.localization, SymbolVariants.fill.contains(.fill))
    _ = (BackgroundTask<String, Void>.urlSession, ViewSpacing().union(ViewSpacing(), edges: .all))
    var number = 4.0
    number.scale(by: 2)
    number = number.scaled(by: 2)
    _ = number.interpolate(towards: 2, amount: 0.5)
    _ = GraphicsContext.BlendMode.multiply.rawValue
}

@available(macOS 27, iOS 27, *)
struct SignedPictures: View {
    var body: some View {
        TimelineView(.animation) { context in Text(context.cadence <= .seconds ? "Often" : "Seldom").opacity(context.cadence == .live ? 1 : 0.5) }
        TimelineView(.everyMinute) { SignedTime(context: $0) }
        Image(systemName: "star").symbolRenderingMode(.palette).symbolVariableValueMode(.draw).symbolColorRenderingMode(.gradient)
        ForEach(sections: Group { Text("a") }) { section in
            Text("Section")
            section.actions
            ForEach(subviews: section.content) { one in one.opacity(one.containerValues.hasTag(1) ? 1 : 0).id(one.containerValues.tag(for: Int.self)) }
        }
        Group(subviews: Text("a")) { all in ForEach(all[0..<1]) { $0 } }
        Text("Moves").keyframeAnimator(initialValue: 0.0) { content, value in content.opacity(value) } keyframes: { _ in
            KeyframeTrack { for step in 0..<3 { LinearKeyframe(Double(step), duration: 1) } }
        }
        Text("Either").keyframeAnimator(initialValue: 0.0) { content, value in content.opacity(value) } keyframes: { value in
            if value > 1 { LinearKeyframe(1, duration: 1) } else { CubicKeyframe(1, duration: 1) }
        }
        Slider(value: .constant(1), in: 0...10) { Text("Ticks") } ticks: { SliderTick(1); SliderTick(4); if true { SliderTick(8) } }
    }
}

@available(macOS 27, iOS 27, *)
struct SignedTime: View {
    let context: TimelineViewDefaultContext
    var body: some View { Text(context.date, style: .time) }
}

@available(macOS 27, iOS 27, *)
struct SignedTabs: View {
    @State private var tab = 0
    @State private var isShown = false
    var body: some View {
        TabView(selection: $tab) {
            Tab("One", systemImage: "1.circle", value: 0) { Text("One") }
                .badge(3).accessibilityLabel("First").accessibilityIdentifier("one").disabled(tab > 4).hidden(tab > 5)
                .accessibilityHint("Shows one").accessibilityValue("1").accessibilityInputLabels(["One"])
                .popover(isPresented: $isShown) { Text("Popover") }
            TabSection("More") { Tab("Two", systemImage: "2.circle", value: 1) { Text("Two") } }
                .defaultVisibility(.hidden, for: .tabBar).customizationID("more").sectionActions { Button("Add") {} }
            Tab("Go", systemImage: "plus", value: 2, role: .prominent) { Text("Go") }
        }
    }
}

@available(macOS 27, iOS 27, *)
struct SignedTable: View {
    @State private var chosen: Int?
    @State private var columns = TableColumnCustomization<Signed>()
    let rows: [Signed]
    var body: some View {
        Table(of: Signed.self, selection: $chosen, columnCustomization: $columns) {
            TableColumn("Name", value: \.name).customizationID("name").disabledCustomizationBehavior([.reorder, .resize]).alignment(.trailing)
            TableColumn("Id") { Text("\($0.id)") }.defaultVisibility(.hidden).customizationID("id")
        } rows: {
            ForEach(rows) { row in
                if row.id > 0 { TableRow(row).draggable(row.name).contextMenu { Button("Open") {} } }
            }
            .dropDestination(for: String.self) { _, _ in }
            ForEach(rows)
            OutlineGroup(rows, children: \.children)
        }
        .onAppear { columns.resetOrder() }
    }
}

@available(macOS 27, iOS 27, *)
@MainActor
struct SignedApp {
    @SceneBuilder var scenes: some Scene {
        WindowGroup(makeContent: { Text("Main") })
        WindowGroup(id: "other", makeContent: { Text("Other") }).transformEnvironment(\.controlSize) { $0 = .small }
    }
}

@available(macOS 27, iOS 27, *)
struct SignedSwipes: View {
    var body: some View {
        List { Text("Row").swipeActions(edge: .leading) { Button("Pin") {} } onPresentationChanged: { _ in } }
        Text("Drawn").containerCornerOffset(.leading, sizeToFit: true)
    }
}
