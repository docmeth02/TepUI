import Foundation
import Testing
@testable import TepCore

/// A resized window evaluates the views that read its size, and no others.
@Suite("Window size", .serialized)
@MainActor
struct WindowSizeTests {
    @MainActor
    final class Counts {
        var values: [String: Int] = [:]
        func add(_ name: String) { values[name, default: 0] += 1 }
        func take() -> [String: Int] {
            defer { values = [:] }
            return values
        }
    }

    struct Plain<Content: View>: View {
        let name: String
        let counts: Counts
        @ViewBuilder var content: Content
        var body: some View {
            let _ = counts.add(name)
            content
        }
    }

    struct Reader: View {
        let counts: Counts
        @Environment(\.viewportSize) private var size
        var body: some View {
            let _ = counts.add("reader")
            Text(verbatim: "\(Int(size.width))x\(Int(size.height))")
        }
    }

    private func texts(_ backend: MockBackend) -> Set<String> {
        Set(backend.widgets.values.compactMap(\.descriptor.properties.text))
    }

    private func mounted<V: View>(_ view: V) -> (MockBackend, Reconciler) {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.setViewportSize(CGSize(width: 900, height: 700))
        reconciler.mount(view)
        return (backend, reconciler)
    }

    @Test("Only a view that reads the size is evaluated, once for each size")
    func onlyReaders() {
        let counts = Counts()
        let (backend, reconciler) = mounted(Plain(name: "root", counts: counts) {
            VStack {
                Plain(name: "sibling", counts: counts) { Text("still") }
                Reader(counts: counts)
            }
        })
        #expect(texts(backend).contains("900x700"))
        _ = counts.take()
        for width in [910.0, 920, 930] {
            reconciler.setViewportSize(CGSize(width: width, height: 700))
            #expect(texts(backend).contains("\(Int(width))x700"))
            #expect(counts.take() == ["reader": 1])
        }
        reconciler.setViewportSize(CGSize(width: 930, height: 700))
        #expect(counts.take() == [:])
    }

    private struct Column: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            CGSize(width: proposal.width ?? 100, height: 100)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for subview in subviews { subview.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width / 2, height: nil)) }
        }
    }

    @Test("In an app's own layout, only a view that reads its size is evaluated when the layout gives it another")
    func ownLayout() throws {
        let counts = Counts()
        let (backend, reconciler) = mounted(Column() {
            // (A layout looks into a view of the app's that is directly in it, so that one is evaluated.)
            VStack { Plain(name: "plain", counts: counts) { VStack { Plain(name: "inside", counts: counts) { Text("still") } } } }
            Reader(counts: counts)
        })
        let layout = try #require(backend.widgets.values.first {
            $0.descriptor.properties.gestureKind == "geometry" && $0.descriptor.properties.measuresIdealHeight != true
        })
        backend.layOut(layout.handle, size: CGSize(width: 600, height: 100))
        reconciler.flushIfNeeded()
        #expect(texts(backend).contains("300x700"))
        _ = counts.take()
        for width in [610.0, 620, 630] {
            backend.layOut(layout.handle, size: CGSize(width: width, height: 100))
            reconciler.flushIfNeeded()
            #expect(texts(backend).contains("\(Int(width / 2))x700"))
            #expect(counts.take() == ["reader": 1])
        }
        // The window's height is still that of the views in it.
        reconciler.setViewportSize(CGSize(width: 900, height: 650))
        #expect(texts(backend).contains("315x650"))
        #expect(counts.take() == ["reader": 1])
    }

    @Test("In a grid, only a view that reads its size is evaluated when the columns get another width")
    func grid() {
        let counts = Counts()
        let (backend, reconciler) = mounted(LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())]) {
            Plain(name: "plain", counts: counts) { VStack { ForEach(0..<20) { _ in HStack { Text("still") } } } }
            Reader(counts: counts)
        })
        #expect(texts(backend).contains("445x700"))
        _ = counts.take()
        for width in [910.0, 920, 930] {
            let before = reconciler.evaluationCount
            reconciler.setViewportSize(CGSize(width: width, height: 700))
            // The views in the plain one aren't even looked through: they are more than 40.
            #expect(reconciler.evaluationCount - before < 10)
            #expect(texts(backend).contains("\(Int(width - 10) / 2)x700"))
            #expect(counts.take() == ["reader": 1])
        }
        reconciler.setViewportSize(CGSize(width: 930, height: 650))
        #expect(texts(backend).contains("460x650"))
        #expect(counts.take() == ["reader": 1])
    }

    @Test("A section in a grid is as wide as the grid, and its rows as a column, also after a resize")
    func sectionInGrid() {
        let counts = Counts(), header = Counts()
        let (backend, reconciler) = mounted(VStack {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())]) {
                Section { Reader(counts: counts) } header: { Reader(counts: header) }
            }
        })
        #expect(texts(backend) == ["445x700", "900x700"])
        reconciler.setViewportSize(CGSize(width: 800, height: 700))
        #expect(texts(backend) == ["395x700", "800x700"])
    }

    @Test("A view that has been given its own size isn't evaluated for the window's, unless it asks for that")
    func viewsWithTheirOwnSize() throws {
        for asks in [false, true] {
            let counts = Counts()
            let (backend, reconciler) = mounted(VStack {
                GeometryReader { proxy in
                    let _ = counts.add("geometry")
                    Text(verbatim: asks ? "in \(Int(proxy.source?.windowSize?.width ?? 0))" : "of \(Int(proxy.size.width))")
                }
            })
            let reader = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "geometry" })
            backend.layOut(reader.handle, size: CGSize(width: 500, height: 300))
            reconciler.flushIfNeeded()
            _ = counts.take()
            reconciler.setViewportSize(CGSize(width: 950, height: 700))
            #expect(counts.take() == (asks ? ["geometry": 1] : [:]))
            #expect(texts(backend) == [asks ? "in 950" : "of 500"])
        }
    }

    @Test("A view that compares only widths isn't evaluated for the window's height")
    func fittingOneSide() throws {
        let counts = Counts()
        let (backend, reconciler) = mounted(ViewThatFits(in: .horizontal) {
            Plain(name: "candidate", counts: counts) { Text(verbatim: "fits") }
            Text("narrow")
        })
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        backend.layOut(wrapper.handle, size: CGSize(width: 400, height: 0))
        reconciler.flushIfNeeded()
        #expect(texts(backend) == ["fits"])
        _ = counts.take()
        reconciler.setViewportSize(CGSize(width: 950, height: 600))
        #expect(counts.take() == [:])
    }

    @Test("A new size class still reaches every view")
    func sizeClass() {
        struct Class: View {
            @Environment(\.horizontalSizeClass) private var width
            var body: some View { Text(width == .compact ? "compact" : "regular") }
        }
        let (backend, reconciler) = mounted(VStack { Class() })
        #expect(texts(backend).contains("regular"))
        reconciler.setViewportSize(CGSize(width: 400, height: 700))
        #expect(texts(backend).contains("compact"))
        reconciler.setViewportSize(CGSize(width: 900, height: 700))
        #expect(texts(backend).contains("regular"))
    }

    @Test("A reader inside a reader is evaluated once")
    func nestedReaders() {
        struct Outer: View {
            let counts: Counts
            @Environment(\.viewportSize) private var size
            var body: some View {
                let _ = counts.add("outer")
                VStack {
                    Text(verbatim: "outer \(Int(size.width))")
                    Reader(counts: counts)
                }
            }
        }
        let counts = Counts()
        let (backend, reconciler) = mounted(Outer(counts: counts))
        _ = counts.take()
        reconciler.setViewportSize(CGSize(width: 950, height: 700))
        #expect(counts.take() == ["outer": 1, "reader": 1])
        #expect(texts(backend).isSuperset(of: ["outer 950", "950x700"]))
    }

    @Test("Frames relative to the window, and views that fit it, follow it")
    func builtins() {
        let (backend, reconciler) = mounted(VStack {
            Text("half").containerRelativeFrame(.horizontal) { width, _ in width / 2 }
            ViewThatFits {
                Color.red.frame(width: 800, height: 10).accessibilityLabel("wide")
                Text("narrow")
            }
        })
        func half() -> Double? {
            backend.widgets.values.compactMap { $0.descriptor.properties.frame?.width }.first { $0 != 800 }
        }
        #expect(half() == 450)
        #expect(!texts(backend).contains("narrow"))
        reconciler.setViewportSize(CGSize(width: 700, height: 700))
        #expect(half() == 350)
        #expect(texts(backend).contains("narrow"))
    }

    @Test("Frames relative to a scroll view follow its size, less the margins of its content")
    func inScrollView() throws {
        let (backend, reconciler) = mounted(ScrollView(.horizontal) {
            Text("half").containerRelativeFrame(.horizontal, count: 2, spacing: 10)
        }.contentMargins(.horizontal, 20))
        func half() -> Double? { backend.widgets.values.compactMap { $0.descriptor.properties.frame?.width }.first }
        // The window's, until the host has laid the scroll view out.
        #expect(half() == 425)
        let scroll = try #require(backend.widgets.values.first { $0.descriptor.kind == .scrollView }).handle
        backend.layOut(scroll, size: CGSize(width: 250, height: 40))
        reconciler.flushIfNeeded()
        #expect(half() == 100)
        backend.layOut(scroll, size: CGSize(width: 350, height: 40))
        reconciler.flushIfNeeded()
        #expect(half() == 150)
    }

    @Test("Frames follow the navigation stack or the column that they are in, and not one that a sheet was opened from")
    func inPages() throws {
        struct Kept: View {
            @State private var taps = 0
            var body: some View {
                Button("taps \(taps)") { taps += 1 }.containerRelativeFrame(.horizontal) { width, _ in width / 2 }
            }
        }
        func half(_ backend: MockBackend) -> Double? { backend.widgets.values.compactMap { $0.descriptor.properties.frame?.width }.first }
        for place in 0..<4 {
            let isColumn = place > 0
            let view = switch place {
            case 0: AnyView(NavigationStack { Kept() })
            case 1: AnyView(NavigationSplitView { Kept() } detail: { Text("detail") })
            case 2: AnyView(NavigationSplitView { Text("side") } content: { Kept() } detail: { Text("detail") })
            default: AnyView(NavigationSplitView { Text("side") } detail: { Kept() })
            }
            let (backend, reconciler) = mounted(view)
            #expect(half(backend) == 450)
            backend.tap(try #require(backend.widgets.values.first { $0.descriptor.properties.title == "taps 0" }).handle)
            reconciler.flushIfNeeded()
            let page = try #require(backend.widgets.values.first { $0.descriptor.kind == (isColumn ? .group : .navigationStack) }).handle
            backend.layOut(page, size: CGSize(width: 600, height: 400))
            reconciler.flushIfNeeded()
            #expect(half(backend) == 300)
            #expect(backend.widgets.values.contains { $0.descriptor.properties.title == "taps 1" }, "the column's state stays")
            let split = backend.widgets.values.first { $0.descriptor.kind == .navigationSplitView }
            #expect(split == nil || split?.children.firstIndex(of: page) == (place == 1 ? 0 : 1))
        }
        let (backend, reconciler) = mounted(NavigationStack {
            ScrollView { Text("page") }.sheet(isPresented: .constant(true)) { Kept() }
        })
        let page = try #require(backend.widgets.values.first { $0.descriptor.kind == .navigationStack }).handle
        backend.layOut(page, size: CGSize(width: 600, height: 400))
        reconciler.flushIfNeeded()
        #expect(half(backend) == 450)
    }

    @Test("What a candidate reads while it is measured counts for the view that measures it")
    func measuredCandidate() {
        struct Half: View {
            @Environment(\.viewportSize) private var size
            var body: some View { Color.red.frame(width: size.width / 2, height: 10) }
        }
        let (backend, reconciler) = mounted(ViewThatFits(in: .horizontal) {
            Half()
            Text("fallback")
        }.frame(width: 460))
        #expect(!texts(backend).contains("fallback"))
        reconciler.setViewportSize(CGSize(width: 1000, height: 700))
        #expect(texts(backend).contains("fallback"))
        reconciler.setViewportSize(CGSize(width: 800, height: 700))
        #expect(!texts(backend).contains("fallback"))
    }

    @Test("A size that a view set for its content stays")
    func ownSize() {
        let counts = Counts()
        let (backend, reconciler) = mounted(Reader(counts: counts).environment(\.viewportSize, CGSize(width: 300, height: 200)))
        _ = counts.take()
        reconciler.setViewportSize(CGSize(width: 950, height: 700))
        #expect(texts(backend).contains("300x200"))
        #expect(counts.take() == [:])
    }

    @Test("A size given to the root is the first, until the window has one")
    func initialSize() {
        var environment = EnvironmentValues()
        environment.viewportSize = CGSize(width: 640, height: 480)
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend, environment: environment)
        reconciler.mount(Reader(counts: Counts()))
        #expect(texts(backend).contains("640x480"))
        reconciler.setViewportSize(CGSize(width: 1000, height: 600))
        #expect(texts(backend).contains("1000x600"))
        reconciler.rootEnvironment.viewportSize = CGSize(width: 1, height: 1)
        reconciler.setViewportSize(CGSize(width: 1100, height: 600))
        #expect(texts(backend).contains("1100x600"))
    }

    @Test("A handler reads the size of now")
    func handler() {
        @MainActor final class Seen { var width = 0.0 }
        struct Press: View {
            let seen: Seen
            @Environment(\.viewportSize) private var size
            var body: some View { Button("Go") { seen.width = Double(size.width) } }
        }
        let seen = Seen()
        let (backend, reconciler) = mounted(Press(seen: seen))
        reconciler.setViewportSize(CGSize(width: 960, height: 700))
        let button = backend.widgets.first { $0.value.descriptor.kind == .button }?.key
        backend.tap(button!)
        #expect(seen.width == 960)
    }
}
