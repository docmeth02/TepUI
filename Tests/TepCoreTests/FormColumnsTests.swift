import Testing
@testable import TepCore

@Suite("formStyle(.columns)") @MainActor
struct FormColumnsTests {
    private struct Settings: View {
        var style = FormStyleDescriptor.columns
        var showsSheet = false
        var body: some View {
            Form {
                TextField("Name", text: .constant("Ada"))
                TextField("Mail", text: .constant(""), prompt: Text("you@example.com")).disabled(true)
                Section("Look") {
                    Picker("Color", selection: .constant("red")) { Text("red").tag("red") }
                    LabeledContent("Version", value: "1.2")
                    Toggle("Sounds", isOn: .constant(true))
                }
                ForEach([1, 2], id: \.self) { Text("note \($0)") }
                HStack { TextField("Inside", text: .constant("")) }
            }
            .sheet(isPresented: .constant(showsSheet)) { TextField("Sheet", text: .constant(""), prompt: Text("in a sheet")) }
            .formStyle(style)
        }
    }

    /// The rows as "label | control".
    private func rows(_ backend: MockBackend) -> [String] {
        func describe(_ handle: WidgetHandle) -> String {
            guard let widget = backend.widgets[handle] else { return "?" }
            let p = widget.descriptor.properties
            if widget.descriptor.kind == .text { return p.text ?? "" }
            let inside = widget.children.map(describe).joined(separator: " ")
            return "\(widget.descriptor.kind)" + (p.labelsHidden == true ? "" : "(\(p.title ?? p.placeholder ?? ""))") + (inside.isEmpty ? "" : "[\(inside)]")
        }
        let grid = backend.widgets.values.first { $0.descriptor.kind == .grid }
        return (grid?.children ?? []).map { row in backend.widgets[row]!.children.map(describe).joined(separator: " | ") }
    }

    @Test("Controls are in a column after their labels, and other views in it too")
    func columns() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Settings())
        #expect(backend.widgets.values.allSatisfy { $0.descriptor.kind != .form && $0.descriptor.kind != .section })
        #expect(rows(backend) == [
            "Name | textField", "Mail | textField", " | Look", "Color | picker", "Version | 1.2",
            " | toggle(Sounds)", " | note 1", " | note 2", " | hStack()[textField(Inside)]",
        ], "\(rows(backend))")
        let fields = backend.widgets.values.map(\.descriptor).filter { $0.kind == .textField }.map(\.properties)
        let name = try #require(fields.first { $0.text == "Ada" })
        #expect(name.accessibilityLabel == "Name" && (name.placeholder ?? "").isEmpty)
        #expect(fields.contains { $0.placeholder == "you@example.com" && $0.isDisabled == true && $0.accessibilityLabel == "Mail" })
        withExtendedLifetime(reconciler) {}
    }

    @Test("Other forms are grouped")
    func grouped() {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Settings(style: .grouped, showsSheet: true))
        #expect(backend.findFirst(kind: .form) != nil && backend.findFirst(kind: .grid) == nil)
        // A field has its title before it, with a prompt or without.
        let texts = backend.widgets.values.compactMap(\.descriptor.properties.text)
        #expect(texts.contains("Mail") && texts.contains("Name") && !texts.contains("Inside") && !texts.contains("Sheet"))
        #expect(backend.widgets.values.contains { $0.descriptor.properties.placeholder == "in a sheet" })
        let mail = backend.widgets.values.map(\.descriptor).first { $0.kind == .textField && $0.properties.placeholder == "you@example.com" }
        #expect(mail?.properties.isDisabled == true && mail?.properties.accessibilityLabel == "Mail")
        withExtendedLifetime(reconciler) {}
    }

    @Test("A field with something behind or over it is still a row of a grouped form")
    func layeredFields() {
        func texts<V: View>(_ view: V) -> [String] {
            let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            defer { reconciler.unmount() }
            return backend.widgets.values.compactMap(\.descriptor.properties.text).filter { !$0.isEmpty }.sorted()
        }
        let field = TextField("Mail", text: .constant(""), prompt: Text(verbatim: "you@example.com"))
        #expect(texts(Form { field.background { EmptyView() } }) == ["Mail"])
        #expect(texts(Form { field.overlay { EmptyView() } }) == ["Mail"])
        #expect(texts(Form { field.background { TextField("Behind", text: .constant(""), prompt: Text(verbatim: "none")) } }) == ["Mail"])
        #expect(texts(Form { HStack { field }.background { EmptyView() } }) == [])
        #expect(texts(VStack { field.background { EmptyView() } }) == [])
    }

    @Test("Text fields after a label in a grouped form have one width where a field has a box")
    func labeledFields() {
        struct Fields: View {
            var body: some View {
                LabeledContent("Name") { TextField("alone", text: .constant("")).disabled(false) }
                LabeledContent("Password") { SecureField("secret", text: .constant("")) }
                LabeledContent("Year") { TextField("own", text: .constant("")).frame(width: 60) }
                LabeledContent("Path") { HStack { TextField("inside", text: .constant("")); Text("...") } }
                TextField("no label", text: .constant("")).labelsHidden()
            }
        }
        func widths<V: View>(_ view: V) -> [String: Double?] {
            let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            defer { reconciler.unmount() }
            let fields = backend.widgets.values.map(\.descriptor).filter { $0.kind == .textField || $0.kind == .secureField }
            return Dictionary(uniqueKeysWithValues: fields.map { ($0.properties.placeholder ?? "", $0.properties.frame?.maxWidth ?? $0.properties.frame?.width) })
        }
        let usual = _LabeledFields.width
        defer { _LabeledFields.width = usual }
        _LabeledFields.width = 200
        #expect(widths(Form { Fields() }) == ["alone": 200, "secret": 200, "own": 60, "inside": nil, "no label": nil])
        #expect(widths(VStack { Fields() }) == ["alone": nil, "secret": nil, "own": 60, "inside": nil, "no label": nil])
        _LabeledFields.width = nil
        #expect(widths(Form { Fields() }) == ["alone": nil, "secret": nil, "own": 60, "inside": nil, "no label": nil])
    }
}
