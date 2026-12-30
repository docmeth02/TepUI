import Foundation

// `NSOpenPanel` and `NSSavePanel` with the dialogs of `.fileImporter` and `.fileExporter`.

#if !(os(macOS) && !targetEnvironment(macCatalyst) && canImport(AppKit))
/// Shows the platform's dialog. No host can wait for the answer in the middle of a function, as a Mac does:
/// use `begin(completionHandler:)`, `beginSheetModal(for:)`, or `await` one of them.
@MainActor @preconcurrency
open class NSSavePanel {
    /// What the dialog is for, if there is no `message`.
    public var title: String? = nil
    public var message: String? = nil
    /// On the button that accepts.
    public var prompt: String? = nil
    public var directoryURL: URL?
    public var nameFieldStringValue = ""
    public var allowedContentTypes: [UTType] = []
    /// The platform's dialogs decide these for themselves.
    public var canCreateDirectories = true
    public var showsHiddenFiles = false
    public var showsResizeIndicator = true

    fileprivate(set) var chosen: [URL] = []
    public var url: URL? { chosen.first }

    public init() {}

    fileprivate var request: FileDialogRequest {
        FileDialogRequest(mode: .save, allowedContentTypes: allowedContentTypes, defaultFilename: nameFieldStringValue.isEmpty ? nil : nameFieldStringValue)
    }

    public func begin(completionHandler handler: @escaping @MainActor (NSApplication.ModalResponse) -> Void) {
        chosen = []
        var request = request
        (request.message, request.confirmationLabel, request.directory) = (message ?? title, prompt, directoryURL)
        guard let dialogs = _AppAlerts.shared.fileDialogs else {
            TepDiagnostics.report("NSOpenPanel and NSSavePanel need an App. Here, use .fileImporter and .fileExporter in a view.")
            return handler(.cancel)
        }
        guard request.mode == .open || dialogs.movesIntoFolders else {
            TepDiagnostics.report("NSSavePanel can't give a file URL to write to on this platform. Use .fileExporter, which saves the file itself.")
            return handler(.cancel)
        }
        dialogs.present(request) { result in
            self.chosen = (try? result.get()) ?? []
            handler(self.chosen.isEmpty ? .cancel : .OK)
        }
    }

    public func begin() async -> NSApplication.ModalResponse {
        await withCheckedContinuation { answer in begin { answer.resume(returning: $0) } }
    }

    public func beginSheetModal(for window: NSWindow, completionHandler handler: @escaping @MainActor (NSApplication.ModalResponse) -> Void) {
        begin(completionHandler: handler)
    }

    public func beginSheetModal(for window: NSWindow) async -> NSApplication.ModalResponse { await begin() }

    @available(*, unavailable, message: "TepUI can't wait here for the answer. Use begin(completionHandler:), or 'await' begin().")
    public func runModal() -> NSApplication.ModalResponse { fatalError() }
}

/// With files and folders both allowed, only a Mac offers both: others ask for files.
@MainActor @preconcurrency
open class NSOpenPanel: NSSavePanel {
    public var canChooseFiles = true
    public var canChooseDirectories = false
    public var allowsMultipleSelection = false

    public var urls: [URL] { chosen }

    override fileprivate var request: FileDialogRequest {
        FileDialogRequest(
            mode: .open, allowedContentTypes: canChooseFiles ? allowedContentTypes : canChooseDirectories ? [.folder] : [],
            allowsMultipleSelection: allowsMultipleSelection
        )
    }
}
#endif
