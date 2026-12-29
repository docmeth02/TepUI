import Foundation
import Observation
@testable import TepCore
import Testing

@Suite("ViewThatFits proposal")
@MainActor
struct ViewThatFitsProposalTests {
    private struct Figure: View {
        var body: some View {
            ViewThatFits(in: .horizontal) {
                Text("Wide figure").frame(width: 288, height: 100)
                ScrollView(.horizontal) { Text("Wide figure").frame(width: 288, height: 100) }
            }
        }
    }

    @Test("ViewThatFits decides from the width its host offers, not the window's")
    func decidesFromTheReportedProposal() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Figure())
        func showsScrollView() -> Bool { backend.widgets.values.contains { $0.descriptor.kind == .scrollView } }

        // Before any report the window decides: the figure fits it.
        #expect(!showsScrollView())
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })

        // The host offers 267: the figure no longer fits, so the scrolling candidate is shown.
        backend.layOut(wrapper.handle, size: CGSize(width: 267, height: 0))
        reconciler.flushIfNeeded()
        #expect(showsScrollView())

        // Offered more again, the figure fits.
        backend.layOut(wrapper.handle, size: CGSize(width: 400, height: 0))
        reconciler.flushIfNeeded()
        #expect(!showsScrollView())
    }

    @Test("Its own padding is no room for its views", arguments: [Axis.Set.horizontal, .vertical], [false, true])
    func leavesOutItsPadding(axes: Axis.Set, isStretched: Bool) throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        let fits = ViewThatFits(in: axes) {
            Text("large").frame(width: 100, height: 100)
            Text("small").frame(width: 50, height: 50)
        }.padding(16)
        reconciler.mount(isStretched ? AnyView(fits.frame(maxWidth: .infinity, maxHeight: .infinity)) : AnyView(fits))
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        func shows(_ text: String) -> Bool { backend.widgets.values.contains { $0.descriptor.properties.text == text } }
        for (side, shown) in [(132.0, "large"), (130, "small"), (140, "large")] {
            backend.layOut(wrapper.handle, size: CGSize(width: side, height: side))
            reconciler.flushIfNeeded()
            #expect(shows(shown), "\(side)")
        }
    }

    @Test("What a menu opens doesn't count for its width, however many entries it has", arguments: [true, false])
    func countsOnlyAMenusLabel(isLabelView: Bool) throws {
        struct Bar: View {
            let isLabelView: Bool
            var body: some View {
                ViewThatFits(in: .horizontal) {
                    if isLabelView {
                        Menu { entries } label: { Text("Add") }
                    } else {
                        Menu("Add") { entries }
                    }
                    Text("Narrow")
                }
            }
            @ViewBuilder var entries: some View {
                Button("An entry with a title much wider than the menu") {}
                Button("Another entry with a title much wider than the menu") {}
                Button("A third entry with a title much wider than the menu") {}
            }
        }
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Bar(isLabelView: isLabelView))
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        func isNarrow() -> Bool { backend.widgets.values.contains { $0.descriptor.properties.text == "Narrow" } }
        backend.layOut(wrapper.handle, size: CGSize(width: 120, height: 0))
        reconciler.flushIfNeeded()
        #expect(!isNarrow())
        backend.layOut(wrapper.handle, size: CGSize(width: 50, height: 0))
        reconciler.flushIfNeeded()
        #expect(isNarrow())
    }

    @Test("What is in a frame with both sides fixed isn't made to measure it")
    func fixedFramesAreNotLookedInto() {
        let counts = WindowSizeTests.Counts()
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ViewThatFits(in: .horizontal) {
            VStack { WindowSizeTests.Plain(name: "too wide", counts: counts) { Text("a") } }.padding(5).frame(width: 5000, height: 50)
            VStack { WindowSizeTests.Plain(name: "free height", counts: counts) { Text("b") } }.frame(width: 80)
            Text("c")
        })
        // The first is known to be too wide; the second is made to measure it and to show it.
        #expect(counts.take() == ["free height": 2])
        #expect(backend.widgets.values.contains { $0.descriptor.properties.text == "b" })
    }

    @Test("A padding around a frame counts, and one in it doesn't")
    func paddingAroundFixedFrames() throws {
        for (outside, inside, fits) in [(0.0, 0.0, true), (0, 40, true), (40, 0, false)] {
            let backend = MockBackend(autoFlush: true)
            let reconciler = Reconciler(backend: backend)
            reconciler.mount(ViewThatFits(in: .horizontal) {
                Text("a").padding(inside).frame(width: 200, height: 50).padding(outside)
                Text("b")
            })
            let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
            backend.layOut(wrapper.handle, size: CGSize(width: 220, height: 0))
            reconciler.flushIfNeeded()
            #expect(backend.widgets.values.contains { $0.descriptor.properties.text == "a" } == fits, "\(outside) around, \(inside) in it")
        }
    }

    @Test("ViewThatFits measures custom Menu and Button labels when deciding narrow vs wide layouts")
    func measuresMenuAndButtonCustomLabels() throws {
        struct ControlBar: View {
            var body: some View {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Menu {
                            Button("Option A") {}
                        } label: {
                            HStack(spacing: 4) {
                                Text("Category: Primary (High/Low)")
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                Image(systemName: "chevron.down")
                            }
                        }
                        Spacer(minLength: 0)
                        Button {} label: {
                            Text("Options…").lineLimit(1)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Menu {
                            Button("Option A") {}
                        } label: {
                            Text("Category: Primary (High/Low)")
                        }
                        Button {} label: {
                            Text("Options…")
                        }
                    }
                }
            }
        }

        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ControlBar())
        func isStacked() -> Bool { backend.widgets.values.contains { $0.descriptor.kind == .vStack } }

        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        // Narrow inspector column (~240 pt): side-by-side menu + button (~330 pt) must stack.
        backend.layOut(wrapper.handle, size: CGSize(width: 240, height: 0))
        reconciler.flushIfNeeded()
        #expect(isStacked())

        // Wide container (~460 pt): side-by-side row fits cleanly.
        backend.layOut(wrapper.handle, size: CGSize(width: 460, height: 0))
        reconciler.flushIfNeeded()
        #expect(!isStacked())
    }

    @Test("ViewThatFits decides from the height its host offers, and doesn't go back and forth")
    func decidesFromTheReportedHeight() async throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ViewThatFits(in: .vertical) {
            Text("tall").frame(height: 300)
            Text("low").frame(height: 100)
        })
        func shown() -> [String] { backend.widgets.values.compactMap { $0.descriptor.properties.text } }
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        func offer(_ height: CGFloat) {
            backend.layOut(wrapper.handle, size: CGSize(width: 200, height: height))
            reconciler.flushIfNeeded()
        }
        offer(200)
        #expect(shown() == ["low"])
        // A quick change back is as good as a slow one.
        offer(400)
        #expect(shown() == ["tall"])
        try await Task.sleep(for: .milliseconds(300))
        offer(200)
        #expect(shown() == ["low"])
        // A stack that has more room only because the view is low: the taller one comes once, and not again.
        offer(320)
        #expect(shown() == ["tall"])
        offer(200)
        #expect(shown() == ["low"])
        offer(320)
        #expect(shown() == ["low"])
        reconciler.setColorScheme(.dark)
        reconciler.flushIfNeeded()
        #expect(shown() == ["low"])
        offer(400)
        #expect(shown() == ["tall"])
        // Unlimited, as in a scroll view: the window decides.
        offer(0)
        #expect(shown() == ["tall"])
    }

    @Test("A height matters only to a ViewThatFits that asks for it")
    func ignoresTheOtherAxis() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ViewThatFits(in: .horizontal) {
            Text("tall").frame(width: 100, height: 300)
            Text("low")
        })
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        backend.layOut(wrapper.handle, size: CGSize(width: 200, height: 400))
        reconciler.flushIfNeeded()
        let before = reconciler.renderPassCount
        backend.layOut(wrapper.handle, size: CGSize(width: 200, height: 50))
        reconciler.flushIfNeeded()
        #expect(reconciler.renderPassCount == before)
        #expect(backend.widgets.values.contains { $0.descriptor.properties.text == "tall" })
    }

    @Observable final class Name { var text = "ab" }

    @Test("A new size evaluates its views only if another one fits, and a change in them always")
    func keepsWhatItMeasured() throws {
        final class Count { var bodies = 0 }
        struct Entry: View {
            let name: Name, count: Count, title: String, width: CGFloat
            var body: some View {
                count.bodies += 1
                return Text(title + name.text).frame(width: width * CGFloat(name.text.count), height: 20)
            }
        }
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        let name = Name(), count = Count()
        reconciler.mount(ViewThatFits(in: .horizontal) {
            Entry(name: name, count: count, title: "wide ", width: 150)
            Entry(name: name, count: count, title: "", width: 100)
            Text("narrow")
        })
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        func shown() -> [String] { backend.widgets.values.compactMap(\.descriptor.properties.text).sorted() }
        /// Returns how many bodies that took.
        func offer(_ width: CGFloat) -> Int {
            count.bodies = 0
            backend.layOut(wrapper.handle, size: CGSize(width: width, height: 0))
            reconciler.flushIfNeeded()
            return count.bodies
        }
        _ = offer(280) // the first one takes the place of the window's
        #expect(shown() == ["ab"])
        for width in stride(from: 290 as CGFloat, through: 200, by: -10) { #expect(offer(width) == 0, "\(width)") }
        #expect(offer(190) > 0)
        #expect(shown() == ["narrow"])
        #expect(offer(100) == 0)
        #expect(offer(250) > 0)
        #expect(shown() == ["ab"])
        #expect(offer(300) > 0)
        #expect(shown() == ["wide ab"])
        #expect(offer(900) == 0)
        #expect(offer(310) == 0)
        // Each letter takes 150 or 100: now only the second one fits into the 310.
        name.text = "abc"
        reconciler.flushIfNeeded()
        #expect(shown() == ["abc"])
        #expect(offer(299) > 0)
        #expect(shown() == ["narrow"])
    }

    private func isWide(_ row: some View, at width: CGFloat) throws -> Bool {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ViewThatFits(in: .horizontal) {
            row
            Text("narrow")
        })
        let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
        backend.layOut(wrapper.handle, size: CGSize(width: width, height: 0))
        reconciler.flushIfNeeded()
        return !backend.widgets.values.contains { $0.descriptor.properties.text == "narrow" }
    }

    @Test("a menu takes the room of its label, not of what it opens")
    func countsMenus() throws {
        let items = Button("An item much longer than the label of the menu that shows it") {}
        let titled = HStack { Menu("Sort: Date Modified") { items }; Menu("Box") { items } }
        #expect(try !isWide(titled, at: 200))
        #expect(try isWide(titled, at: 320))
        let labeled = HStack {
            Menu { items } label: { Text("Sort: Date Modified") }
            Menu { items } label: { Text("Box") }
        }
        #expect(try !isWide(labeled, at: 200))
        #expect(try isWide(labeled, at: 320))
    }

    @Test("a button takes the room of a label that is a view")
    func countsButtonLabels() throws {
        let row = Button {} label: { Text("Every option of this figure") }
        #expect(try !isWide(row, at: 120))
        #expect(try isWide(row, at: 300))
    }

    @Test("Large buttons take the height they have")
    func countsButtonHeights() throws {
        func shows(_ size: ControlSize, in height: CGFloat) throws -> String? {
            let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
            defer { reconciler.unmount() }
            reconciler.mount(ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    Button("one") {}
                    Button {} label: { Text("two").font(.subheadline) }
                    Button {} label: { Text("three") }
                }.controlSize(size)
                Text("low")
            })
            let wrapper = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "proposal" })
            backend.layOut(wrapper.handle, size: CGSize(width: 200, height: height))
            reconciler.flushIfNeeded()
            return backend.widgets.values.contains { $0.descriptor.properties.text == "low" } ? "low" : "buttons"
        }
        // 32 to 40 each, and 40 to 48 if large.
        #expect(try shows(.regular, in: 124) == "buttons")
        #expect(try shows(.large, in: 116) == "low")
        #expect(try shows(.large, in: 148) == "buttons")
    }

    @Test("a link takes the room of a label that is a view")
    func countsLinkLabels() throws {
        let row = Link(destination: URL(string: "https://example.com")!) { Text("Every option of this figure") }
        #expect(try !isWide(row, at: 120))
        #expect(try isWide(row, at: 300))
    }
}
