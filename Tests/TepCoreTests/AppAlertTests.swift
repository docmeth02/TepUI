import Foundation
import Testing
@testable import TepCore

/// Alerts that code shows without a view, in an app's main window.
@MainActor
@Suite("Alerts without a view", .serialized)
struct AppAlertTests {
    private struct Notes: App {
        var body: some Scene { WindowGroup { Text("notes") } }
    }

    /// A class of the app's own has to link.
    private final class Presenter: UIViewController {}

    private let backend = MockBackend(autoFlush: true)
    private let reconciler: Reconciler

    init() {
        reconciler = Reconciler(backend: backend)
        reconciler.mount(app: Notes())
    }

    private var shown: WidgetProperties? {
        reconciler.flushIfNeeded()
        return backend.findWidgets { $0.descriptor.kind == .alert && $0.descriptor.properties.isPresented == true }.first?.descriptor.properties
    }

    private func button(_ title: String) throws -> MockBackend.WidgetRecord {
        reconciler.flushIfNeeded()
        return try #require(backend.findWidgets { $0.descriptor.kind == .button && $0.descriptor.properties.title == title }.first)
    }

    @Test("An alert of a view doesn't say that it is above sheets, as one that code shows does")
    func viewsAlert() {
        reconciler.unmount()
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Text("notes").alert("From a view", isPresented: .constant(true)) { Button("OK") {} })
        defer { reconciler.unmount() }
        let alert = backend.findWidgets { $0.descriptor.kind == .alert }.first?.descriptor.properties
        #expect(alert?.isPresented == true && alert?.isAboveSheets == nil)
    }

    /// What is done once an alert has gone comes a moment later.
    private func settle() async { for _ in 0..<20 { await Task.yield() }; reconciler.flushIfNeeded() }

    @Test("UIAlertController is shown with its actions, and the chosen one is called once it has gone")
    func alertController() async throws {
        defer { reconciler.unmount() }
        #expect(shown == nil)
        var log: [String] = []
        let presenter = Presenter()
        let alert = UIAlertController(title: "Delete it?", message: "It can't be undone.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Keep", style: .cancel) { log.append($0.title ?? "") })
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak presenter] in
            log.append("\($0.title ?? "") \(presenter?.presentedViewController == nil)")
        })
        presenter.present(alert, animated: true)
        #expect(shown?.alertTitle == "Delete it?" && shown?.alertMessage == "It can't be undone.")
        #expect(presenter.presentedViewController === alert)
        #expect(shown?.isAboveSheets == true)
        #expect(try button("Delete").descriptor.properties.buttonRole == "destructive")
        backend.tap(try button("Delete").handle)
        await settle()
        #expect(log == ["Delete true"] && shown == nil)

        // Without a title the message takes its place. Escape is the button that cancels.
        let second = UIAlertController(title: nil, message: "Really?", preferredStyle: .actionSheet)
        second.addAction(UIAlertAction(title: "Yes", style: .default) { _ in log.append("yes") })
        second.addAction(UIAlertAction(title: "No", style: .cancel) { _ in log.append("no") })
        presenter.present(second, animated: true)
        #expect(shown?.alertTitle == "Really?" && shown?.alertMessage == nil)
        backend.tap(try #require(backend.findFirst(kind: .alert)).handle)
        await settle()
        #expect(log == ["Delete true", "no"])

        // One that the app takes away calls nothing.
        presenter.present(second, animated: true)
        presenter.dismiss(animated: true)
        await settle()
        #expect(shown == nil && log.count == 2)
    }

    @Test("Alerts wait for each other, and leave the app's views as they are")
    func oneAfterTheOther() async throws {
        defer { reconciler.unmount() }
        let notes = try #require(backend.findWidgets { $0.descriptor.properties.text == "notes" }.first).handle
        let presenter = UIViewController()
        for title in ["One", "Two"] {
            let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            presenter.present(alert, animated: true)
        }
        #expect(shown?.alertTitle == "One")
        backend.tap(try button("OK").handle)
        #expect(shown == nil)
        await settle()
        #expect(shown?.alertTitle == "Two")
        backend.tap(try button("OK").handle)
        await settle()
        #expect(shown == nil && backend.widgets[notes] != nil)
    }

    #if !canImport(AppKit)
    private struct Failure: LocalizedError {
        var errorDescription: String? { "The disk is full." }
        var recoverySuggestion: String? { "Delete something." }
    }

    @Test("NSAlert tells which button was chosen, and never one that wasn't")
    func alert() async throws {
        defer { reconciler.unmount() }
        #expect(NSApp === NSApplication.shared)
        NSAlert(error: Failure()).runModal()
        #expect(shown?.alertTitle == "The disk is full." && shown?.alertMessage == "Delete something.")
        backend.tap(try button("OK").handle)
        await settle()
        #expect(shown == nil)

        let alert = NSAlert()
        alert.messageText = "Delete?"
        alert.alertStyle = .critical
        alert.addButton(withTitle: "Delete")
        alert.buttons.last?.hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        var answers: [NSApplication.ModalResponse] = []
        for press in ["Delete", "Cancel", nil] {
            alert.beginSheetModal(for: NSApp.keyWindow) { answers.append($0) }
            #expect(shown?.systemImage == "exclamationmark.triangle.fill")
            #expect(try button("Delete").descriptor.properties.buttonRole == "destructive")
            #expect(try button("Cancel").descriptor.properties.buttonRole == "cancel")
            if let press { backend.tap(try button(press).handle) } else { backend.tap(try #require(backend.findFirst(kind: .alert)).handle) }
            await settle()
        }
        #expect(answers == [.alertFirstButtonReturn, .alertSecondButtonReturn, .cancel])

        async let answer = alert.beginSheetModal(for: nil)
        // Without its button nobody would ever answer.
        while shown == nil { try await Task.sleep(for: .milliseconds(1)) }
        backend.tap(try button("Delete").handle)
        #expect(await answer == .alertFirstButtonReturn)
    }

    private final class Dialogs: FileDialogHandler {
        var movesIntoFolders = true
        var requests: [FileDialogRequest] = []
        var answer: Result<[URL], any Error> = .failure(FileDialogError.cancelled)
        func present(_ request: FileDialogRequest, completion: @escaping @MainActor (Result<[URL], any Error>) -> Void) {
            requests.append(request)
            completion(answer)
        }
    }

    @Test("NSOpenPanel and NSSavePanel ask with the platform's dialogs")
    func panels() async throws {
        defer { reconciler.unmount() }
        let dialogs = Dialogs()
        var environment = EnvironmentValues()
        environment.fileDialogHandler = dialogs
        let reconciler = Reconciler(backend: MockBackend(autoFlush: true), environment: environment)
        reconciler.mount(app: Notes())
        defer { reconciler.unmount() }

        let open = NSOpenPanel()
        (open.canChooseFiles, open.canChooseDirectories, open.prompt, open.title) = (false, true, "Export", "Where to?")
        #expect(await open.begin() == .cancel && open.url == nil)
        #expect(dialogs.requests.last?.asksForFolders == true && dialogs.requests.last?.confirmationLabel == "Export" && dialogs.requests.last?.message == "Where to?")
        let files = [URL(fileURLWithPath: "/a"), URL(fileURLWithPath: "/b")]
        dialogs.answer = .success(files)
        (open.canChooseFiles, open.allowsMultipleSelection, open.allowedContentTypes) = (true, true, [.png])
        #expect(await open.begin() == .OK && open.urls == files)
        #expect(dialogs.requests.last?.allowedContentTypes == [.png] && dialogs.requests.last?.allowsMultipleSelection == true)

        let save = NSSavePanel()
        save.nameFieldStringValue = "Notes.txt"
        #expect(await save.beginSheetModal(for: .primary) == .OK && save.url == files[0])
        #expect(dialogs.requests.last?.mode == .save && dialogs.requests.last?.defaultFilename == "Notes.txt")
        // Where an app can't write to the place by itself, it isn't told one.
        dialogs.movesIntoFolders = false
        #expect(await save.begin() == .cancel && save.url == nil && dialogs.requests.count == 3)
    }
    #endif

    // MARK: Sharing

    private final class Shares: ShareHandler {
        var items: [[String]] = []
        func share(_ items: [String]) { self.items.append(items) }
    }

    private struct ShareSheet: UIViewControllerRepresentable {
        let items: [Any]
        func makeUIViewController(context: Context) -> UIActivityViewController {
            UIActivityViewController(activityItems: items, applicationActivities: nil)
        }
        func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
    }

    @Test("UIActivityViewController hands texts and URLs to the system's share sheet")
    func activityController() async throws {
        defer { reconciler.unmount() }
        let shares = Shares(), presenter = Presenter()
        _AppAlerts.shared.shareHandler = shares
        defer { _AppAlerts.shared.shareHandler = nil }
        var log: [Bool] = []
        let activity = UIActivityViewController(activityItems: ["Rose", URL(string: "https://example.com")!, 3], applicationActivities: nil)
        activity.completionWithItemsHandler = { _, completed, _, _ in log.append(completed) }
        presenter.present(activity, animated: true)
        #expect(shares.items == [["Rose", "https://example.com"]] && log == [true])
        #expect(presenter.presentedViewController == nil && shown == nil)
    }

    @Test("Without a share sheet, UIActivityViewController offers to copy")
    func activityControllerWithoutShareSheet() async throws {
        defer { reconciler.unmount() }
        let presenter = Presenter()
        var log: [Bool] = [], copied: String?
        for title in ["Copy", "Cancel"] {
            let activity = UIActivityViewController(activityItems: ["Rose " + title], applicationActivities: nil)
            activity.completionWithItemsHandler = { _, completed, _, _ in
                log.append(completed)
                // At once, and not from UIPasteboard, as tests of other suites copy too and have a system's clipboard behind it.
                if completed { copied = InMemoryClipboard.shared.getString() }
            }
            presenter.present(activity, animated: true)
            #expect(shown?.alertTitle == "Rose " + title && presenter.presentedViewController === activity)
            backend.tap(try button(title).handle)
            await settle()
            #expect(shown == nil && presenter.presentedViewController == nil)
        }
        #expect(log == [true, false] && copied == "Rose Copy")

        presenter.present(UIActivityViewController(activityItems: ["Rose"], applicationActivities: nil), animated: true)
        #expect(shown != nil)
        presenter.dismiss(animated: true)
        await settle()
        #expect(shown == nil)
    }

    @Test("A UIActivityViewController in a sheet makes way for the system's", arguments: [true, false])
    func activityControllerInSheet(systemShares: Bool) async throws {
        reconciler.unmount()
        let shares = Shares(), backend = MockBackend(autoFlush: true), open = Box(true)
        var environment = EnvironmentValues()
        environment.shareHandler = systemShares ? shares : nil
        let reconciler = Reconciler(backend: backend, environment: environment)
        defer { reconciler.unmount() }
        reconciler.mount(
            Text("notes").sheet(isPresented: Binding(get: { open.value }, set: { open.value = $0 })) { ShareSheet(items: ["Rose"]) })
        reconciler.flushIfNeeded()
        if !systemShares {
            #expect(open.value)
            backend.tap(try #require(backend.findWidgets { $0.descriptor.kind == .button && $0.descriptor.properties.title == "Copy" }.first).handle)
        }
        #expect(shares.items == (systemShares ? [["Rose"]] : []) && !open.value)
    }

    private final class Box { var value: Bool; init(_ value: Bool) { self.value = value } }

    @Test("Each background task has an identifier of its own")
    func backgroundTasks() {
        defer { reconciler.unmount() }
        let first = UIApplication.shared.beginBackgroundTask(withName: "save") {}, second = UIApplication.shared.beginBackgroundTask()
        #expect(first != .invalid && second != .invalid && first != second)
        UIApplication.shared.endBackgroundTask(first)
    }
}
