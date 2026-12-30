import Foundation
import Testing
@testable import TepCore
import TepWinUI

@Suite("What a sheet's content says about the sheet")
@MainActor
struct SheetOptionsTests {
    #if !os(Linux) && !os(Windows)
    private struct Heights: TepCore.View {
        @TepCore.State private var detent = TepCore.PresentationDetent.height(120)

        var body: some TepCore.View {
            TepCore.Text(verbatim: "now \(detent.description)")
                .presentationDetents([.height(120), .medium, .large], selection: $detent)
            TepCore.Button("Grow") { detent = .large }
        }
    }

    @Test("The chosen detent goes to the host, and one that a person drags to comes back")
    func selection() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(TepCore.VStack { Heights() })
        func sheet() throws -> (key: WidgetHandle, value: MockBackend.WidgetRecord) {
            try #require(backend.widgets.first { $0.value.descriptor.properties.sheetDetent != nil })
        }
        #expect(try sheet().value.descriptor.properties.sheetDetent == 120)
        #expect(try sheet().value.descriptor.properties.presentationDetents?.count == 3)
        backend.setDoubleValue(try sheet().key, value: 0.5)
        reconciler.flushIfNeeded()
        #expect(try sheet().value.descriptor.properties.sheetDetent == 0.5)
        #expect(!backend.findWidgets { $0.descriptor.properties.text == "now medium" }.isEmpty)
        backend.tap(try #require(backend.widgets.first { $0.value.descriptor.kind == .button }?.key))
        reconciler.flushIfNeeded()
        #expect(try sheet().value.descriptor.properties.sheetDetent == 1)
    }
    #endif

    @Test("Only a hidden drag indicator is told")
    func indicator() {
        for (visibility, hides) in [(TepCore.Visibility.hidden, true), (.visible, false), (.automatic, false)] {
            let backend = MockBackend(autoFlush: true)
            Reconciler(backend: backend).mount(TepCore.Text("content").presentationDragIndicator(visibility))
            #expect(backend.widgets.values.contains { $0.descriptor.properties.hidesSheetHandle == true } == hides)
        }
    }
}

@Suite("Smallest numbers of lines")
@MainActor
struct LineRoomTests {
    @Test("They reach the text beside the greatest one, also from a container, and the environment has only the greatest")
    func lines() {
        struct Limit: TepCore.View {
            @TepCore.Environment(\.lineLimit) var limit
            var body: some TepCore.View { TepCore.Text(verbatim: "limit \(limit ?? 0)") }
        }
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(TepCore.VStack {
            TepCore.Text("a").lineLimit(3, reservesSpace: true)
            TepCore.Text("b").lineLimit(3, reservesSpace: false)
            TepCore.Text("c").lineLimit(2...)
            TepCore.VStack { TepCore.Text("d"); Limit() }.lineLimit(2...4)
        })
        let texts = backend.findWidgets { $0.descriptor.kind == .text }.map(\.descriptor.properties)
        #expect(texts.map(\.text) == ["a", "b", "c", "d", "limit 4"])
        #expect(texts.map(\.lineLimit) == [3, 3, nil, 4, 4])
        #expect(texts.map(\.minLines) == [3, nil, 2, 2, 2])
    }

    @Test("On Windows a sheet is told the largest of its heights in points", arguments: [
        ([.medium, .height(120), .height(300)], 300), ([.medium, .large, .fraction(0.3)], nil),
    ] as [(Set<TepCore.PresentationDetent>, Double?)])
    func largestHeight(_ detents: Set<TepCore.PresentationDetent>, _ height: Double?) throws {
        let backend = MockBackend(), reconciler = Reconciler(backend: backend)
        reconciler.mount(TepCore.Text(verbatim: "a").presentationDetents(detents))
        let text = try #require(backend.findFirst(kind: .text))
        #expect(WinUIWidgetPayload(descriptor: text.descriptor).sheetHeight == height)
    }

    @Test("On Windows a sheet is told whether only the app closes it")
    func held() throws {
        func isHeld(_ view: some TepCore.View) throws -> Bool? {
            let backend = MockBackend(), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            return WinUIWidgetPayload(descriptor: try #require(backend.findFirst(kind: .text)).descriptor).interactiveDismissDisabled
        }
        let text = TepCore.Text(verbatim: "a")
        #expect(try isHeld(text.interactiveDismissDisabled()) == true)
        #expect(try isHeld(text.interactiveDismissDisabled(false)) == nil)
        #expect(try isHeld(text) == nil)
    }

    @Test("On Windows a sheet is told its size, and what of it is the content's")
    func sizes() throws {
        func size(_ view: some TepCore.View) throws -> String? {
            let backend = MockBackend(), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            return WinUIWidgetPayload(descriptor: try #require(backend.findFirst(kind: .text)).descriptor).sheetSize
        }
        let text = TepCore.Text(verbatim: "a")
        #expect(try size(text.presentationSizing(.page)) == "840.0,760.0")
        #expect(try size(text.presentationSizing(.form.fitted(horizontal: false, vertical: true))) == "520.0,")
        #expect(try size(text.presentationSizing(.fitted)) == ",")
        #expect(try size(text) == nil)
    }

    @Test("Return submits in a field with several lines only if there is an action")
    func returnInFields() {
        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(TepCore.VStack {
            TepCore.TextField("a", text: .constant(""), axis: .vertical)
            TepCore.TextField("b", text: .constant(""), axis: .vertical).onSubmit {}
            TepCore.TextField("c", text: .constant("")).onSubmit {}
        })
        let fields = backend.findWidgets { $0.descriptor.kind == .textField }.map(\.descriptor.properties)
        #expect(fields.map(\.isMultiline) == [true, true, nil])
        #expect(fields.map(\.returnSubmits) == [nil, true, nil])
    }
}
