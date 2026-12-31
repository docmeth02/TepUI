import Foundation
import Testing
@testable import TepCore

private struct PlainTextDoc: FileDocument {
    static let readableContentTypes: [UTType] = [.plainText]
    let text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

@MainActor
private final class MockFileDialogHandler: FileDialogHandler {
    var lastRequest: FileDialogRequest?
    var nextResult: Result<URL, any Error>

    init(nextResult: Result<URL, any Error>) {
        self.nextResult = nextResult
    }

    func present(_ request: FileDialogRequest) -> Result<URL, any Error> {
        lastRequest = request
        return nextResult
    }
}

@Suite("Desktop Surface: @AppStorage, @FocusState, File Dialogs & Virtualized Table")
@MainActor
struct DesktopSurfaceTests {

    @Test("@AppStorage persists across FilePreferencesStore reloads and triggers live re-renders")
    func appStoragePersistenceAndReactivity() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("strata-prefs-\(UUID().uuidString)", isDirectory: true)
        let prefsURL = tempDir.appendingPathComponent("prefs.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        enum ThemeMode: String {
            case system, light, dark
        }

        struct PrefsView: View {
            @AppStorage("launchCount") private var launchCount: Int = 1
            @AppStorage("theme") private var theme: ThemeMode = .system

            var body: some View {
                VStack {
                    Text("\(launchCount):\(theme.rawValue)")
                    Button("Bump") {
                        launchCount += 1
                        theme = .dark
                    }
                }
            }
        }

        let store1 = FilePreferencesStore(fileURL: prefsURL)
        let backend1 = MockBackend()
        let reconciler1 = Reconciler(backend: backend1)
        reconciler1.mount(PrefsView().environment(\.preferencesStore, store1))

        let label1 = backend1.findFirst(kind: .text)!
        #expect(label1.descriptor.properties.text == "1:system")

        let btn = backend1.findFirst(kind: .button)!
        backend1.tap(btn.handle)
        #expect(backend1.widgets[label1.handle]?.descriptor.properties.text == "2:dark")

        // Reload a brand-new FilePreferencesStore from disk -> persisted values survive!
        let store2 = FilePreferencesStore(fileURL: prefsURL)
        let backend2 = MockBackend()
        let reconciler2 = Reconciler(backend: backend2)
        reconciler2.mount(PrefsView().environment(\.preferencesStore, store2))

        let label2 = backend2.findFirst(kind: .text)!
        #expect(label2.descriptor.properties.text == "2:dark")
    }

    @Test("A file of preferences is written a moment after changes, and at once when a window closes")
    func preferencesFileIsWrittenLater() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tepui-\(UUID().uuidString)", isDirectory: true)
        let url = folder.appendingPathComponent("prefs.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FilePreferencesStore(fileURL: url)
        func written() -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }

        for number in 0..<100 { store.set("draft \(number)", forKey: "text") }
        #expect(store.string(forKey: "text") == "draft 99")
        let end = ContinuousClock.now + .seconds(20)
        while !written().contains("draft 99"), .now < end { try await Task.sleep(for: .milliseconds(20)) }
        #expect(written().contains("draft 99"))

        try FileManager.default.removeItem(at: url)
        store.set("draft 99", forKey: "text")
        FilePreferencesStore.saveAll()
        #expect(written().isEmpty, "The same value isn't written again.")

        let reconciler = Reconciler(backend: MockBackend())
        reconciler.mount(Text("a"))
        store.set("last", forKey: "text")
        reconciler.unmount()
        #expect(written().contains("last"))
    }

    @Test("@FocusState syncs programmatically and via backend focus events")
    func focusStateTwoWayBinding() {
        enum Field: Hashable {
            case user
            case pass
        }

        struct LoginView: View {
            @State private var user = ""
            @State private var pass = ""
            @FocusState private var focused: Field?

            var body: some View {
                VStack {
                    TextField("User", text: $user)
                        .focused($focused, equals: .user)
                    SecureField("Pass", text: $pass)
                        .focused($focused, equals: .pass)
                    Button("Focus Pass") {
                        focused = .pass
                    }
                    Text("Focused: \(focused == .user ? "user" : focused == .pass ? "pass" : "none")")
                }
            }
        }

        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(LoginView())

        let userField = backend.findFirst(kind: .textField)!
        let passField = backend.findFirst(kind: .secureField)!
        let focusBtn = backend.findFirst(kind: .button)!
        let statusText = backend.findFirst(kind: .text)!

        #expect(statusText.descriptor.properties.text == "Focused: none")

        // Backend reports user focused the TextField -> @FocusState updates to .user
        backend.setFocused(userField.handle, isFocused: true)
        #expect(backend.widgets[statusText.handle]?.descriptor.properties.text == "Focused: user")
        #expect(backend.widgets[userField.handle]?.descriptor.properties.isFocused == true)
        #expect(backend.widgets[passField.handle]?.descriptor.properties.isFocused == false)

        // Programmatic focus switch via button -> SecureField becomes focused
        backend.tap(focusBtn.handle)
        #expect(backend.widgets[statusText.handle]?.descriptor.properties.text == "Focused: pass")
        #expect(backend.widgets[passField.handle]?.descriptor.properties.isFocused == true)
        #expect(backend.widgets[userField.handle]?.descriptor.properties.isFocused == false)
    }

    @Test(".fileImporter and .fileExporter invoke FileDialogHandler and write FileDocument data")
    func fileImporterAndExporterRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("strata-files-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let exportURL = tempDir.appendingPathComponent("report.txt")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        var importedURL: URL?
        var exportedURL: URL?

        struct FileWorkflowView: View {
            @State private var showImport = false
            @State private var showExport = false
            let onImport: @MainActor (URL) -> Void
            let onExport: @MainActor (URL) -> Void

            var body: some View {
                HStack {
                    Button("Import") { showImport = true }
                    Button("Export") { showExport = true }
                }
                .fileImporter(isPresented: $showImport, allowedContentTypes: [.plainText]) { result in
                    if case .success(let url) = result { onImport(url) }
                }
                .fileExporter(
                    isPresented: $showExport,
                    document: PlainTextDoc(text: "Hello TepUI"),
                    contentType: .plainText,
                    defaultFilename: "report.txt"
                ) { result in
                    if case .success(let url) = result { onExport(url) }
                }
            }
        }

        let handler = MockFileDialogHandler(nextResult: .success(exportURL))
        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(
            FileWorkflowView(
                onImport: { importedURL = $0 },
                onExport: { exportedURL = $0 }
            ).environment(\.fileDialogHandler, handler)
        )

        let exportBtn = backend.findWidgets { $0.descriptor.properties.title == "Export" }.first!
        backend.tap(exportBtn.handle)

        #expect(handler.lastRequest?.mode == .save)
        #expect(handler.lastRequest?.defaultFilename == "report.txt")
        #expect(exportedURL == exportURL)
        #expect(try String(contentsOf: exportURL, encoding: .utf8) == "Hello TepUI")

        let importBtn = backend.findWidgets { $0.descriptor.properties.title == "Import" }.first!
        backend.tap(importBtn.handle)

        #expect(handler.lastRequest?.mode == .open)
        #expect(importedURL == exportURL)
    }

    @Test("Virtualized Table materializes only visible window of 10,000 rows and handles selection")
    func virtualizedTableWindowingAndSelection() {
        struct Record: Identifiable {
            let id: Int
            let name: String
        }

        let allRows = (0..<10_000).map { Record(id: $0, name: "Row-\($0)") }

        struct BigTableView: View {
            let rows: [Record]
            @State private var selectedID: Int?

            var body: some View {
                VStack {
                    Text("Selected: \(selectedID.map(String.init) ?? "none")")
                    Table(rows, selection: $selectedID) {
                        TableColumn("ID") { row in Text("#\(row.id)") }
                        TableColumn("Name", value: \.name)
                    }
                }
            }
        }

        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(BigTableView(rows: allRows))

        let table = backend.findFirst(kind: .table)!
        #expect(table.descriptor.properties.totalRowCount == 10_000)
        #expect(table.descriptor.properties.columnTitles == ["ID", "Name"])
        // Only 50 rows materialized instead of 10,000!
        #expect(table.children.count == 50)
        #expect(backend.findWidgets { $0.descriptor.kind == .tableRow }.count == 50)

        // Select row index 3 -> updates @State selectedID == 3
        backend.selectOption(table.handle, index: 3)
        let status = backend.findWidgets { $0.descriptor.properties.text?.hasPrefix("Selected:") ?? false }.first!
        #expect(backend.widgets[status.handle]?.descriptor.properties.text == "Selected: 3")

        // Scroll to row 500: the rows before are destroyed, new ones mounted!
        backend.resetStats()
        backend.enterText(table.handle, text: "window:500")
        reconciler.flushIfNeeded()
        let updatedTable = backend.findFirst(kind: .table)!
        #expect(updatedTable.descriptor.properties.visibleRowStart == 500)
        #expect(updatedTable.descriptor.properties.visibleRowEnd == 550)
        #expect(updatedTable.children.count == 50)
        #expect(backend.findWidgets { $0.descriptor.properties.text == "Row-500" }.count == 1)
        #expect(backend.findWidgets { $0.descriptor.properties.text == "Row-0" }.isEmpty)
    }
}
