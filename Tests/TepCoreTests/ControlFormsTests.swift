import Foundation
import Testing
@testable import TepCore

/// The initializers of controls that existing apps call, by what they do.
@MainActor
@Suite("Forms of the controls")
struct ControlFormsTests {
    struct Thing: Identifiable, Equatable {
        var id = 0
        var isOn = false
        var size = 1
    }

    @MainActor final class Log {
        var lines: [String] = []
        func add(_ line: String) -> @MainActor () -> Void { { self.lines.append(line) } }
    }

    private func mounted(_ view: some View) -> (MockBackend, Reconciler) {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        return (backend, reconciler)
    }

    private func texts(_ backend: MockBackend) -> [String] {
        backend.findWidgets { $0.descriptor.kind == .text }.compactMap(\.descriptor.properties.text)
    }

    @Test("A choice with an empty name stays empty, and one without a name shows its tag")
    func pickerWithEmptyName() throws {
        let picker = Picker("Limit", selection: .constant(Int?.none)) {
            Text("").tag(Int?.none)
            Text("10").tag(Int?.some(10))
            Color.red.tag(Int?.some(20))
        }
        let (backend, _) = mounted(picker)
        let record = try #require(backend.findFirst(kind: .picker))
        #expect(record.descriptor.properties.options == ["", "10", "Optional(20)"])
    }

    @Test("A picker or toggle for several things sets them all, and shows no choice while they differ")
    func sources() throws {
        struct Root: View {
            @State var things = [Thing(id: 1, isOn: true, size: 1), Thing(id: 2, isOn: false, size: 2)]
            var body: some View {
                Picker("Size", sources: $things, selection: \.size) {
                    Text(verbatim: "small").tag(1)
                    Text(verbatim: "large").tag(2)
                }
                Toggle("On", sources: $things, isOn: \.isOn)
                Text(verbatim: things.map { "\($0.size)\($0.isOn)" }.joined(separator: " "))
            }
        }
        let (backend, reconciler) = mounted(Root())
        func picker() throws -> MockBackend.WidgetRecord { try unwrapped(backend.findFirst(kind: .picker)) }
        func toggle() throws -> MockBackend.WidgetRecord { try unwrapped(backend.findFirst(kind: .toggle)) }
        #expect(try picker().descriptor.properties.selectedIndex == nil)
        #expect(try toggle().descriptor.properties.isOn == false)
        backend.selectOption(try picker().handle, index: 1)
        reconciler.flushIfNeeded()
        backend.setToggle(try toggle().handle, isOn: true)
        reconciler.flushIfNeeded()
        #expect(texts(backend).contains("2true 2true"))
        #expect(try picker().descriptor.properties.selectedIndex == 1)
        #expect(try toggle().descriptor.properties.isOn == true)
    }

    @Test("A binding to a list is a list of bindings")
    func bindingCollection() {
        var things = [Thing(id: 1), Thing(id: 2)]
        let all = Binding(get: { things }, set: { things = $0 })
        #expect(all.count == 2)
        all[1].size.wrappedValue = 5
        for one in all { one.isOn.wrappedValue = true }
        #expect(things == [Thing(id: 1, isOn: true), Thing(id: 2, isOn: true, size: 5)])
    }

    @Test("A menu with a primary action does that on a click, and opens beside it")
    func menuAction() throws {
        let log = Log()
        let (backend, reconciler) = mounted(Menu("Save") { Button("Save As", action: log.add("as")) } primaryAction: { log.lines.append("save") })
        let menus = backend.findWidgets { $0.descriptor.kind == .menu }
        #expect(menus.count == 1)
        let saves = backend.findWidgets { widget in
            widget.descriptor.kind == .button && widget.children.contains { backend.widgets[$0]?.descriptor.properties.text == "Save" }
        }
        backend.tap(try #require(saves.first).handle)
        reconciler.flushIfNeeded()
        #expect(log.lines == ["save"])
    }

    @Test("A stepper without a value tells of its steps, and one that can't step is disabled")
    func steps() throws {
        let log = Log()
        let (backend, reconciler) = mounted(Stepper("Size", onIncrement: log.add("up"), onDecrement: nil) { log.lines.append("\($0)") })
        let buttons = backend.findWidgets { $0.descriptor.kind == .button }
        #expect(buttons.count == 2)
        #expect(buttons.map { $0.descriptor.properties.isDisabled == true } == [true, false])
        backend.tap(buttons[1].handle)
        reconciler.flushIfNeeded()
        #expect(log.lines == ["true", "up", "false"])
        #expect(texts(backend).contains("Size"))
    }

    @Test("A stepper steps any kind of number within its bounds")
    func strideable() throws {
        struct Root: View {
            @State var value: Float = 1
            @State var whole = 1
            var body: some View {
                Stepper("Any", value: $value, in: 0...2, step: 0.75)
                Stepper("Whole", value: $whole, in: 0...9, onEditingChanged: { _ in })
                Text(verbatim: "\(value) \(whole)")
            }
        }
        let (backend, reconciler) = mounted(Root())
        let buttons = backend.findWidgets { $0.descriptor.kind == .button }
        #expect(buttons.count == 2)
        backend.tap(buttons[1].handle)
        reconciler.flushIfNeeded()
        #expect(texts(backend).contains("1.75 1"))
        backend.tap(buttons[1].handle)
        reconciler.flushIfNeeded()
        #expect(texts(backend).contains("2.0 1"))
        // The native control for a number that it knows.
        backend.setDoubleValue(try #require(backend.findFirst(kind: .stepper)).handle, value: 4)
        reconciler.flushIfNeeded()
        #expect(texts(backend).contains("2.0 4"))
    }

    @Test("Text fields tell of the focus and of Return as in SwiftUI's first versions")
    func commit() throws {
        let log = Log()
        let (backend, reconciler) = mounted(VStack {
            TextField("Name", text: .constant(""), onEditingChanged: { log.lines.append("\($0)") }, onCommit: log.add("name"))
            SecureField("Password", text: .constant(""), onCommit: log.add("password"))
        }.onSubmit(log.add("submit")))
        let name = try #require(backend.findFirst(kind: .textField)).handle
        backend.setFocused(name, isFocused: true)
        reconciler.flushIfNeeded()
        backend.tap(name)
        reconciler.flushIfNeeded()
        backend.setFocused(name, isFocused: false)
        reconciler.flushIfNeeded()
        backend.tap(try #require(backend.findFirst(kind: .secureField)).handle)
        reconciler.flushIfNeeded()
        #expect(log.lines == ["true", "name", "submit", "false", "password", "submit"])
    }

    @Test("A link with isActive or a selection opens when the app says so, and tells when it is left")
    func activeLinks() throws {
        struct Root: View {
            @State var isActive = false
            @State var choice: Int?
            var body: some View {
                NavigationStack {
                    VStack {
                        NavigationLink("First", destination: Text(verbatim: "first page"), isActive: $isActive)
                        NavigationLink(destination: Text(verbatim: "second page"), tag: 2, selection: $choice) { Text(verbatim: "Second") }
                        Button("Open") { choice = 2 }
                    }
                }
                Text(verbatim: "\(isActive) \(choice ?? 0)")
            }
        }
        let (backend, reconciler) = mounted(Root())
        func shows(_ text: String) -> Bool { texts(backend).contains(text) }
        let links = backend.findWidgets { $0.descriptor.kind == .navigationLink }
        #expect(links.count == 2)
        #expect(!shows("first page"))
        backend.tap(links[0].handle)
        reconciler.flushIfNeeded()
        #expect(shows("first page"))
        #expect(shows("true 0"))
        backend.tap(try #require(backend.findFirst(kind: .navigationStack)).handle) // back
        reconciler.flushIfNeeded()
        #expect(shows("false 0"))
        let open = backend.findWidgets { $0.descriptor.properties.title == "Open" }
        backend.tap(try #require(open.first).handle)
        reconciler.flushIfNeeded()
        #expect(shows("second page"))
        #expect(shows("false 2"))
    }

    @Test("A destination that a value shows is a page of the stack, also on a path of the app")
    func presentedPages() throws {
        struct Root: View {
            @State var path: [Int]
            @State var isShown = false
            @State var item: String?
            var body: some View {
                NavigationStack(path: $path) {
                    VStack {
                        Text(verbatim: "home \(isShown) \(item ?? "-") \(path)")
                        NavigationLink("Link", destination: Text(verbatim: "linked"))
                        Button("Show") { isShown = true }
                        Button("Reset") { path = [] }
                    }
                    .navigationDestination(isPresented: $isShown) {
                        VStack {
                            Text(verbatim: "shown")
                            Button("On") { path.append(7) }
                            Button("Hide") { isShown = false }
                        }
                    }
                    .navigationDestination(item: $item) { Text(verbatim: "item \($0)") }
                    .navigationDestination(for: Int.self) { number in
                        VStack {
                            Text(verbatim: "number \(number)")
                            Button("Item") { item = "a" }
                        }
                    }
                }
            }
        }
        let (backend, reconciler) = mounted(Root(path: []))
        func press(_ title: String) throws {
            let found = backend.findWidgets { $0.descriptor.properties.title == title }
            backend.tap(try #require(found.last).handle)
            reconciler.flushIfNeeded()
        }
        func stack() throws -> MockBackend.WidgetRecord { try unwrapped(backend.findFirst(kind: .navigationStack)) }
        func back() throws {
            backend.tap(try stack().handle)
            reconciler.flushIfNeeded()
        }
        /// What the stack shows: its top page.
        func shown() throws -> [String] {
            func texts(_ handle: WidgetHandle) -> [String] {
                guard let widget = backend.widgets[handle] else { return [] }
                return (widget.descriptor.kind == .text ? [widget.descriptor.properties.text ?? ""] : []) + widget.children.flatMap(texts)
            }
            return try stack().children.flatMap(texts)
        }
        #expect(try stack().descriptor.properties.canGoBack == false)
        try press("Show")
        #expect(try shown() == ["shown"])
        #expect(try stack().descriptor.properties.navigationDepth == 1)
        try back()
        #expect(try shown() == ["home false - []"])
        #expect(try stack().descriptor.properties.canGoBack == false)
        // The app takes it away itself.
        try press("Show")
        try press("Hide")
        #expect(try shown() == ["home false - []"])
        // A value's page on it, and an item's on that.
        try press("Show")
        try press("On")
        #expect(try shown() == ["number 7"])
        try press("Item")
        #expect(try shown() == ["item a"])
        #expect(try stack().descriptor.properties.navigationDepth == 3)
        try back()
        try back()
        #expect(try shown() == ["shown"])
        try back()
        #expect(try shown() == ["home false - []"])
        // A link to a view works on a path too, though the path can't hold it.
        try press("Link")
        #expect(try shown() == ["linked"])
        try back()
        #expect(try stack().descriptor.properties.navigationDepth == 0)
    }

    @Test("Pages go with the values of the path that they were on")
    func pagesOnValues() throws {
        struct Root: View {
            @State var path = [1]
            @State var isShown = true
            var body: some View {
                Text(verbatim: "\(path) \(isShown)")
                Button("Reset") { path = [] }
                NavigationStack(path: $path) {
                    Text(verbatim: "home")
                        .navigationDestination(isPresented: $isShown) { Text(verbatim: "shown") }
                        .navigationDestination(for: Int.self) { Text(verbatim: "number \($0)") }
                }
            }
        }
        let (backend, reconciler) = mounted(Root())
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .navigationStack)?.descriptor.properties.navigationDepth == 2)
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .navigationStack)?.descriptor.properties.navigationDepth == 0)
        #expect(texts(backend).contains("[] false"))
    }

    @Test("A ShareLink with a label of its own is named by it, also in a menu")
    func shareLinkLabel() throws {
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(Menu("Export") {
            ShareLink(item: "a") { Label("PDF", systemImage: "doc") }
            ShareLink(item: "b")
        })
        let names = backend.widgets.values.compactMap { $0.descriptor.properties.title ?? $0.descriptor.properties.text }
        #expect(Set(names).subtracting([""]) == ["Export", "PDF", "Share", "Copy", "Email"], "\(names)")
    }

    @Test("Several items are shared, after the message")
    func share() throws {
        final class Handler: ShareHandler {
            var shared: [String] = []
            func share(_ items: [String]) { shared = items }
        }
        let handler = Handler()
        let (backend, reconciler) = mounted(
            ShareLink("Send", items: ["a", "b"], message: Text(verbatim: "look")).environment(\.shareHandler, handler))
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        reconciler.flushIfNeeded()
        #expect(handler.shared == ["look", "a", "b"])
    }

    #if !canImport(Darwin)
    private struct Report: Transferable {
        var name: String?
        var fails = false
        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .html) { report in
                if report.fails { throw CocoaError(.fileWriteUnknown) }
                return Data("<p>Rose</p>".utf8)
            }
            .suggestedFileName { $0.name }
        }
    }

    private struct Named: Transferable {
        static var transferRepresentation: some TransferRepresentation { ProxyRepresentation { (_: Named) in "Rose" } }
    }

    private final class Sheet: ShareHandler {
        let takesFiles: Bool
        var shared: [String]?
        init(takesFiles: Bool) { self.takesFiles = takesFiles }
        func share(_ items: [String]) { shared = items }
    }

    /// What a share handler gets from a button, or nil if it gets nothing.
    private func shared(_ link: some View, takesFiles: Bool = true) async throws -> [String]? {
        let handler = Sheet(takesFiles: takesFiles)
        let (backend, reconciler) = mounted(link.environment(\.shareHandler, handler))
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        reconciler.flushIfNeeded()
        for _ in 0..<100 where handler.shared == nil { try await Task.sleep(for: .milliseconds(5)) }
        return handler.shared
    }

    @Test("An item of the app's own is exported when it is shared, as a file with its name")
    func shareExported() async throws {
        let items = try #require(await shared(ShareLink("Send", item: Report(name: "Roses: 1/2"), message: Text(verbatim: "look"))))
        try #require(items.count == 2 && items[0] == "look")
        let file = try #require(URL(string: items[1]))
        #expect(file.isFileURL && file.lastPathComponent == "Roses- 1-2.html", "\(file)")
        #expect(try String(contentsOf: file, encoding: .utf8) == "<p>Rose</p>")
        let two = try #require(await shared(ShareLink("Send", items: [Report(name: "One"), Report(name: "Two")])))
        #expect(two.compactMap { URL(string: $0)?.lastPathComponent } == ["One.html", "Two.html"])
        // One that stands for a text is shared as that, also where files can't be.
        #expect(try await shared(ShareLink("Send", item: Named()), takesFiles: false) == ["Rose"])
    }

    @Test("What can't be exported, or not as a file, isn't shared")
    func shareNothing() async throws {
        #expect(try await shared(ShareLink("Send", items: [Report(), Report(fails: true)])) == nil)
        #expect(try await shared(ShareLink("Send", item: Report()), takesFiles: false) == nil)
    }

    private struct Drawing: Transferable {
        static var transferRepresentation: some TransferRepresentation { DataRepresentation(exportedContentType: .png) { _ in Data([1, 2]) } }
    }

    @Test("Without a share sheet, what an item exports can be saved, and a picture copied")
    func shareFilesWithoutSheet() async throws {
        final class Board: TepClipboard {
            var image: Data?
            func setString(_ value: String) {}
            func getString() -> String? { nil }
            func setImage(_ data: Data, text: String?) { image = data }
        }
        final class Dialogs: FileDialogHandler {
            var saved: [String: Data] = [:]
            func save(_ data: Data, _ request: FileDialogRequest, completion: @escaping @MainActor (Result<URL, any Error>) -> Void) {
                saved[request.defaultFilename ?? ""] = data
            }
        }
        let board = Board(), dialogs = Dialogs()
        func ways(_ link: some View, press: [String]) throws -> [String] {
            let (backend, reconciler) = mounted(link.environment(\.clipboard, board).environment(\.fileDialogHandler, dialogs))
            let buttons = backend.widgets.filter { ["Copy", "Email", "Save As…"].contains($0.value.descriptor.properties.title ?? "") }
            for button in buttons where press.contains(button.value.descriptor.properties.title ?? "") {
                backend.tap(button.key)
                reconciler.flushIfNeeded()
            }
            return buttons.compactMap(\.value.descriptor.properties.title).sorted()
        }
        #expect(try ways(ShareLink("Send", item: Drawing()), press: ["Copy"]) == ["Copy", "Save As…"])
        #expect(try ways(ShareLink("Send", item: Report(name: "Rose")), press: ["Save As…"]) == ["Save As…"])
        #expect(try ways(ShareLink("Send", item: Named()), press: []) == ["Copy", "Email"])
        for _ in 0..<100 where board.image == nil || dialogs.saved.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(board.image == Data([1, 2]))
        #expect(dialogs.saved == ["Rose.html": Data("<p>Rose</p>".utf8)])
    }

    @Test("A shared file has a name that every system takes, with its type's ending", arguments: [
        ("Rose", "Rose.png"), ("Rose.PNG", "Rose.PNG"), ("12.2026 recap", "12.2026 recap.png"), ("a.html", "a.html.png"),
        ("a\\b\n. ", "a-b-.png"), (nil, "item.png"), ("", "item.png"),
    ] as [(String?, String)])
    func sharedNames(name: String?, file: String) { #expect(_SharedFiles.fileName(name, for: .png) == file) }

    @Test("A shared plain text keeps the ending that the app gives it", arguments: [
        ("moves.log", "moves.log"), ("Rose", "Rose.txt"), ("Rose vs. Lily", "Rose vs. Lily.txt"), ("12.2026", "12.2026.txt"),
    ])
    func sharedTextNames(name: String, file: String) { #expect(_SharedFiles.fileName(name, for: .plainText) == file) }

    @Test("A share deletes the files of earlier ones that are an hour old")
    func sharedFilesGo() throws {
        let old = try _SharedFiles.write(Data(), named: "old", type: .png), recent = try _SharedFiles.write(Data(), named: "recent", type: .png)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -4_000)], ofItemAtPath: old.deletingLastPathComponent().path)
        _ = try _SharedFiles.write(Data(), named: nil, type: .png)
        #expect(!FileManager.default.fileExists(atPath: old.path) && FileManager.default.fileExists(atPath: recent.path))
    }
    #endif

    @Test("Without a share sheet, a ShareLink offers to copy and to send an email")
    func shareWithoutSheet() throws {
        final class Board: TepClipboard {
            var text: String?
            func setString(_ value: String) { text = value }
            func getString() -> String? { text }
        }
        final class Opened { var urls: [URL] = [] }
        let board = Board(), opened = Opened()
        let (backend, reconciler) = mounted(
            ShareLink("Send", items: ["a b", "c&d"]).environment(\.clipboard, board)
                .environment(\.openURL, OpenURLAction { opened.urls.append($0); return .handled }))
        for title in ["Copy", "Email"] {
            backend.tap(try #require(backend.widgets.first { $0.value.descriptor.properties.title == title }?.key))
            reconciler.flushIfNeeded()
        }
        #expect(board.text == "a b\nc&d")
        #expect(opened.urls.map(\.absoluteString) == ["mailto:?body=a%20b%0Ac%26d"])
    }

    @Test("Values with a format, and labels of the asset catalog's images")
    func labels() {
        let (backend, _) = mounted(VStack {
            LabeledContent("Share", value: 0.5, format: .percent.locale(Locale(identifier: "en_US")))
            Button("Add", image: ImageResource(name: "plus", bundle: .main)) {}
            GroupBox(label: Text(verbatim: "box")) { Text(verbatim: "inside") }
            Section(footer: Text(verbatim: "foot")) { Text(verbatim: "row") }
        })
        #expect(Set(texts(backend)).isSuperset(of: ["Share", "50%", "Add", "box", "inside", "foot", "row"]), "\(texts(backend))")
    }
}
