#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

@MainActor
private final class ExportsHeard { var entries: [String] = [] }

extension GTK4LiveBackendTests {
    @Test("Exported files are where the person says in the system's dialog, and one that is there stays")
    func exportsInADialog() async throws {
        try #require(FileManager.default.isExecutableFile(atPath: "/usr/bin/xdotool"), "install xdotool")
        let folder = FileManager.default.temporaryDirectory.appending(path: "tepui-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try "old".write(to: folder.appending(path: "a.txt"), atomically: true, encoding: .utf8)

        struct Note: FileDocument {
            static var readableContentTypes: [UTType] { [.plainText] }
            let name: String
            init(_ name: String) { self.name = name }
            init(configuration: ReadConfiguration) throws { name = "" }
            func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
                let file = FileWrapper(regularFileWithContents: Data("new \(name)".utf8))
                file.preferredFilename = name
                return file
            }
        }
        struct Exports: View {
            let heard: ExportsHeard, folder: URL
            @State private var one = false
            @State private var several = false
            var body: some View {
                Button("One") { one = true }
                    .fileExporter(isPresented: $one, document: Note("one.txt"), contentType: .plainText, defaultFilename: "mine.txt") {
                        heard.entries.append("one " + ((try? $0.get().lastPathComponent) ?? "failed"))
                    }
                    .fileDialogDefaultDirectory(folder)
                Button("Several") { several = true }
                    .fileExporter(isPresented: $several, documents: [Note("a.txt"), Note("b.txt")], contentType: .plainText) {
                        heard.entries.append("several \((try? $0.get().count) ?? -1)")
                    }
                    .fileDialogDefaultDirectory(folder)
            }
        }
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        var environment = EnvironmentValues()
        environment.fileDialogHandler = GTK4FileDialogHandler()
        let heard = ExportsHeard(), reconciler = Reconciler(backend: backend, environment: environment)
        reconciler.mount(Exports(heard: heard, folder: folder))
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 400, height: 300) {
            @MainActor func wait(until isDone: () -> Bool, rounds: Int = 300) async {
                for _ in 0..<rounds where !isDone() {
                    // The dialog can always have something waiting.
                    for _ in 0..<50 { g_main_context_iteration(nil, 0) }
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(10))
                }
            }
            for title in ["One", "Several"] {
                guard let button = backend.liveWidgets.first(where: { $0.value.properties.title == title })?.key else { return }
                let before = heard.entries.count
                backend.emitNativeClick(for: button)
                await wait(until: { false }, rounds: 100)
                let enter = Process()
                enter.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                enter.arguments = ["key", "Return"]
                try? enter.run()
                await wait(until: { heard.entries.count > before })
            }
        }
        #expect(heard.entries == ["one mine.txt", "several 2"])
        func text(_ name: String) -> String? { try? String(contentsOf: folder.appending(path: name), encoding: .utf8) }
        #expect(text("mine.txt") == "new one.txt" && text("a.txt") == "old" && text("b.txt") == "new b.txt")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 4)
    }
}
#endif
