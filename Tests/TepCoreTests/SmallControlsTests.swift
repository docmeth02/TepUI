import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore

@Suite("Small controls") @MainActor
struct SmallControlsTests {
    private func widgets(of view: some View) -> [WidgetDescriptor] {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        return withExtendedLifetime(reconciler) { backend.findWidgets { _ in true }.map(\.descriptor) }
    }

    @Test("Labels are hidden and shown again inside")
    func labels() {
        let toggles = widgets(of: VStack {
            Toggle("a", isOn: .constant(true))
            Toggle("b", isOn: .constant(true)).labelsVisibility(.visible)
        }.labelsVisibility(.hidden)).filter { $0.kind == .toggle }
        #expect(toggles.count == 2 && toggles.filter { $0.properties.labelsHidden == true }.count == 1)
    }

    @Test("A label's space and its room for the icon")
    func labelSpacing() {
        let label = Label("title", systemImage: "star")
        #expect(widgets(of: label).first { $0.kind == .hStack }?.properties.spacing == 6)
        // In a row it is the platform's, but the app's own goes first.
        func inRow(_ view: some View) -> Double? {
            let backend = ComposeBackend(), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            return backend.liveWidgets.values.first { $0.kind == .hStack }?.properties.spacing
        }
        #expect(inRow(List { label }) == 16 && inRow(Form { label }) == 16)
        #expect(inRow(List { label }.labelIconToTitleSpacing(3)) == 3)
        let spaced = widgets(of: label.labelIconToTitleSpacing(20).labelReservedIconWidth(40))
        #expect(spaced.first { $0.kind == .hStack }?.properties.spacing == 20)
        #expect(spaced.contains { $0.properties.frame?.minWidth == 40 })
    }

    @Test("Flexible buttons are as wide as there is space, and one with a frame keeps it")
    func buttonSizing() {
        let buttons = widgets(of: VStack {
            Button("a") {}
            Button("b") {}.buttonSizing(.fitted)
            Button("c") {}.frame(width: 80)
        }.buttonSizing(.flexible)).filter { $0.kind == .button }
        func width(_ title: String) -> Double? { buttons.first { $0.properties.title == title }?.properties.frame?.maxWidth }
        #expect(width("a") == .infinity && width("b") == nil && width("c") == nil)
    }

    @Test("A view is mirrored only from right to left")
    func flips() {
        func scale(_ direction: LayoutDirection) -> Double? {
            widgets(of: Image(systemName: "star").flipsForRightToLeftLayoutDirection(true).environment(\.layoutDirection, direction))
                .compactMap(\.properties.scaleX).first
        }
        #expect(scale(.rightToLeft) == -1 && scale(.leftToRight) != -1)
    }

    /// Measured on iOS 27.
    @Test("From right to left a view is turned the other way, about the place on the other side")
    func mirroredTransforms() throws {
        func turned(_ view: some View) throws -> WidgetProperties {
            try #require(widgets(of: view.environment(\.layoutDirection, .rightToLeft)).first { $0.properties.transformAnchor != nil }).properties
        }
        #expect(try turned(Text(verbatim: "x").rotationEffect(.degrees(20), anchor: .topLeading)).rotationDegrees == -20)
        #expect(try turned(Text(verbatim: "x").rotationEffect(.degrees(20), anchor: .topLeading)).transformAnchor == .topTrailing)
        #expect(try turned(Text(verbatim: "x").rotation3DEffect(.degrees(40), axis: (x: 0, y: 1, z: 0), anchor: .leading)).rotationY == -40)
        let moved = try turned(Text(verbatim: "x").transformEffect(CGAffineTransform(translationX: 30, y: 0)))
        #expect(moved.offsetX == 30, "toward the trailing edge, as all offsets")
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .topTrailing)
        let colors = try #require(widgets(of: gradient.environment(\.layoutDirection, .rightToLeft)).first { $0.kind == .linearGradient }).properties
        #expect(colors.gradientStart == .trailing && colors.gradientEnd == .topLeading)
        let matrix = ProjectionTransform(CGAffineTransform(a: 1, b: 2, c: 3, d: 4, tx: 5, ty: 6))
        let shown = try #require(try turned(Text(verbatim: "x").projectionEffect(matrix)).projection).affine
        #expect([shown.a, shown.b, shown.c, shown.d, shown.tx, shown.ty] == [1, -2, -3, 4, -5, 6])
    }

    /// What iOS 27 says of its own.
    @Test("Shapes say whether they are mirrored from right to left, and changed ones do as what they are made of")
    func mirroredShapes() {
        let path = Path(CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(path.path(in: CGRect(x: 0, y: 0, width: 50, height: 50)) == path && path.layoutDirectionBehavior == .mirrors)
        #expect(UnevenRoundedRectangle(topLeadingRadius: 3).layoutDirectionBehavior == .mirrors && AnyShape(Circle()).layoutDirectionBehavior == .mirrors)
        #expect(Circle().layoutDirectionBehavior == .fixed && Rectangle().inset(by: 1).layoutDirectionBehavior == .fixed)
        #expect(Circle().trim(from: 0, to: 0.5).rotation(.zero).offset(x: 1).scale(2).layoutDirectionBehavior == .fixed)
        var environment = EnvironmentValues()
        environment.layoutDirection = .rightToLeft
        let proxy = GeometryProxy(size: CGSize(width: 10, height: 10))
        let all = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(path.outline(following: environment)(all, proxy).boundingRect == CGRect(x: 6, y: 2, width: 3, height: 4))
        #expect(path.outline(following: environment, isMirroredByHost: true)(all, proxy).boundingRect == path.boundingRect)
    }

    private struct Sized: EnvironmentalModifier {
        struct Padded: ViewModifier {
            let amount: CGFloat
            func body(content: Content) -> some View { VStack(spacing: amount) { content } }
        }
        func resolve(in environment: EnvironmentValues) -> Padded { Padded(amount: environment.labelIconToTitleSpacing ?? 1) }
    }

    @Test("A modifier is made from the environment, and an empty one changes nothing")
    func modifiers() {
        let shown = widgets(of: Text(verbatim: "x").modifier(EmptyModifier.identity).modifier(Sized()).labelIconToTitleSpacing(33))
        #expect(shown.contains { $0.kind == .vStack && $0.properties.spacing == 33 } && shown.contains { $0.properties.text == "x" })
    }
}
