#if os(Linux) && canImport(CGTK4Adwaita)
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

/// What a screen reader is told about the part of a control that gets the focus.
extension GTK4LiveBackendTests {
    private struct NamedControls: View {
        var files = 1
        var body: some View {
            let on = Binding.constant(true), one = Binding.constant(1), text = Binding.constant("typed")
            VStack(alignment: .leading) {
                Toggle("Title", isOn: on).accessibilityIdentifier("switch")
                Toggle(isOn: on) {
                    Text("\(files) files")
                    Text("in all")
                }.accessibilityIdentifier("switch with views")
                Toggle("Unseen", isOn: on).labelsHidden().accessibilityIdentifier("hidden")
                Toggle("Title", isOn: on).accessibilityLabel("Own").accessibilityHint("Hint").accessibilityIdentifier("own")
                Stepper(value: one, in: 0...5) { Label("Copies", systemImage: "star") }.accessibilityIdentifier("stepper")
                ColorPicker("Color", selection: .constant(.red)).accessibilityIdentifier("color")
                Picker("Pages", selection: one) { Text("A").tag(1) }.pickerStyle(.segmented).accessibilityIdentifier("segments")
                Picker("Size", selection: one) { Text("A").tag(1) }.accessibilityHint("Of paper").accessibilityIdentifier("menu")
                DatePicker("Day", selection: .constant(Date(timeIntervalSince1970: 0))).accessibilityIdentifier("date")
                TextField("Name", text: text).accessibilityIdentifier("field")
                TextField("Name", text: text, prompt: Text("First and last")).accessibilityIdentifier("field with a prompt")
                TextEditor(text: text).accessibilityLabel("Notes").accessibilityIdentifier("editor")
            }
        }
    }

    @Test("What gets the focus of a control has its name")
    @MainActor
    func controlNames() throws {
        let session = GTK4HarnessSession(title: "NamesProbe", width: 500, height: 800)
        defer { session.close() }
        let backend = session.backend
        guard backend.isLiveDisplayActive else { return }
        session.mountAndPresent(NamedControls())
        session.pump(ticks: 10)
        func handle(_ id: String) throws -> WidgetHandle {
            try #require(backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == id }?.key, "\(id)")
        }
        let names = [
            "switch": "Title", "switch with views": "1 files, in all", "hidden": "Unseen", "own": "Own", "stepper": "Copies",
            "color": "Color", "segments": "Pages", "field": "Name", "field with a prompt": "Name", "editor": "Notes",
        ]
        for (id, name) in names { #expect(try backend.liveAccessibilityLabel(for: handle(id)) == name, "\(id)") }
        // These are called by what they show.
        for (id, text) in ["menu": "Size, Of paper", "date": "Day", "own": "Hint"] {
            #expect(try backend.liveAccessibilityDescription(for: handle(id)) == text, "\(id)")
        }
        session.reconciler.update(NamedControls(files: 2))
        session.pump(ticks: 10)
        #expect(try backend.liveAccessibilityLabel(for: handle("switch with views")) == "2 files, in all")
    }
}
#endif
