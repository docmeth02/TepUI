import Testing
@testable import TepCore

@MainActor
@Suite("Self._printChanges()")
struct ChangeReportTests {
    private final class Model: TepCore.ObservableObject { @TepCore.Published var count = 0 }

    private struct Row: View {
        let title: String
        @Binding var text: String
        @ObservedObject var model: Model
        @State private var taps = 0
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            let _ = Self._printChanges()
            Button("\(title) \(taps) \(text) \(model.count) \(isEnabled)") { taps += 1 }
        }
    }

    private struct Page: View {
        let model: Model
        @State private var title = "a"
        @State private var text = ""
        @State private var isOff = false
        var body: some View {
            Row(title: title, text: $text, model: model).disabled(isOff)
            TextField("Text", text: $text)
            Toggle("Off", isOn: $isOff)
            Button("Rename") { title += "b" }
        }
    }

    @Test("It names what is another one than when the body last ran")
    func names() throws {
        let model = Model(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        func told(_ change: () -> Void) -> [String] { TepDiagnostics.collecting { change(); reconciler.flushIfNeeded() } }
        func press(_ title: String) { backend.tap(backend.findWidgets { $0.descriptor.properties.title?.hasPrefix(title) == true }.first!.handle) }

        #expect(told { reconciler.mount(Page(model: model)) } == ["Row: @self, @identity changed."])
        #expect(told { press("a 0") } == ["Row: _taps changed."])
        #expect(told { press("a 1") } == ["Row: _taps changed."], "It is told each time.")
        #expect(told { press("Rename") } == ["Row: @self, title changed."])
        #expect(told { backend.enterText(backend.findFirst(kind: .textField)!.handle, text: "x") } == ["Row: _text changed."])
        #expect(told { model.count += 1 } == ["Row: @dependencies changed."])
        #expect(told { backend.setToggle(backend.findFirst(kind: .toggle)!.handle, isOn: true) } == ["Row: _isEnabled changed."])
        #expect(backend.findWidgets { $0.descriptor.properties.title == "ab 2 x 1 false" }.count == 1)
    }
}
