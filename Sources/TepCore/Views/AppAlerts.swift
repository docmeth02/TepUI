import Foundation

// Alerts that code shows without a view: `NSAlert` and `UIAlertController`. The app's main window
// shows them like an `AlertScene`, one after the other.

struct _AppAlert {
    struct Button {
        var title: String
        var role: ButtonRole?
    }

    var title: String
    var message: String?
    var isCritical = false
    var buttons: [Button]
    /// Called once it is gone, with the button that was chosen. Nil if it went away without one.
    var finished: @MainActor (Int?) -> Void
}

@MainActor
final class _AppAlerts: ObservableObject {
    static let shared = _AppAlerts()

    @Published private(set) var current: (id: Int, alert: _AppAlert)?
    private var waiting: [(id: Int, alert: _AppAlert)] = []
    private var lastID = 0
    /// Whether a main window of an `App` is there, which shows them.
    var hasWindow = false
    /// That window's, for `NSOpenPanel` and `NSSavePanel`.
    weak var fileDialogs: (any FileDialogHandler)?
    /// That window's too, for `UIActivityViewController`. Nil where the system has no share sheet.
    weak var shareHandler: (any ShareHandler)?

    /// Returns what `withdraw(_:)` takes.
    @discardableResult
    func show(_ alert: _AppAlert) -> Int {
        lastID += 1
        guard hasWindow else {
            TepDiagnostics.report("NSAlert and UIAlertController need an App, whose main window shows them. Here, use .alert in a view.")
            let id = lastID
            Task { @MainActor in alert.finished(nil) }
            return id
        }
        waiting.append((lastID, alert))
        showNext()
        return lastID
    }

    /// Takes an alert away that nobody has answered.
    func withdraw(_ id: Int) {
        waiting.removeAll { $0.id == id }
        guard current?.id == id else { return }
        current = nil
        Task { @MainActor in self.showNext() }
    }

    func finish(_ id: Int, choosing button: Int?) {
        guard let current, current.id == id else { return }
        self.current = nil
        // After the update that takes this one away, or a host would only see that its text has changed.
        Task { @MainActor in
            current.alert.finished(button)
            self.showNext()
        }
    }

    private func showNext() {
        guard current == nil, !waiting.isEmpty else { return }
        current = waiting.removeFirst()
    }
}

struct _AppAlertHost: View {
    let content: AnyView
    @ObservedObject private var alerts = _AppAlerts.shared

    init(content: AnyView) { self.content = content }

    var body: some View {
        let shown = alerts.current, alert = shown?.alert
        _AlertPresentationView(
            content: content, title: alert?.title ?? "", messageText: alert?.message,
            isPresented: Binding(get: { shown != nil }, set: { if !$0, let shown { alerts.finish(shown.id, choosing: nil) } }),
            actions: {
                ForEach(Array((alert?.buttons ?? []).enumerated()), id: \.offset) { index, button in
                    Button(button.title, role: button.role) { if let shown { alerts.finish(shown.id, choosing: index) } }
                }
            },
            message: { EmptyView() }, isCritical: alert?.isCritical == true
        )
    }
}

// MARK: - UIAlertController

#if !((os(iOS) || os(tvOS) || os(visionOS) || os(watchOS) || targetEnvironment(macCatalyst)) && canImport(UIKit))
@MainActor @preconcurrency
public final class UIAlertAction {
    public enum Style: Int, Sendable {
        case `default` = 0
        case cancel = 1
        case destructive = 2
    }

    public let title: String?
    public let style: Style
    fileprivate let handler: (@MainActor (UIAlertAction) -> Void)?

    public init(title: String?, style: Style, handler: (@MainActor (UIAlertAction) -> Void)? = nil) {
        (self.title, self.style, self.handler) = (title, style, handler)
    }
}

/// Shown by `present(_:animated:completion:)` of any view controller. An action sheet looks like an alert.
@MainActor @preconcurrency
public final class UIAlertController: UIViewController {
    public enum Style: Int, Sendable {
        case actionSheet = 0
        case alert = 1
    }

    public var message: String?
    public let preferredStyle: Style
    public private(set) var actions: [UIAlertAction] = []
    private var shownID: Int?

    public init(title: String?, message: String?, preferredStyle: Style) {
        (self.message, self.preferredStyle) = (message, preferredStyle)
        super.init()
        self.title = title
    }

    public func addAction(_ action: UIAlertAction) { actions.append(action) }

    override func wasPresented() {
        let actions = actions
        shownID = _AppAlerts.shared.show(_AppAlert(
            title: title ?? message ?? "", message: title == nil ? nil : message,
            buttons: actions.map { action in
                .init(title: action.title ?? "", role: action.style == .cancel ? .cancel : action.style == .destructive ? .destructive : nil)
            }
        ) { chosen in
            self.shownID = nil
            // Another one may have been presented since.
            if let presenter = self.presentingViewController, presenter.presentedViewController === self { presenter.dismiss(animated: true) }
            // As with a tap beside an action sheet.
            guard let action = chosen.map({ actions[$0] }) ?? actions.first(where: { $0.style == .cancel }) else { return }
            action.handler?(action)
        })
    }

    override func wasDismissed() {
        guard let id = shownID else { return }
        shownID = nil
        _AppAlerts.shared.withdraw(id)
    }
}
#endif

// MARK: - NSAlert

#if !(os(macOS) && !targetEnvironment(macCatalyst) && canImport(AppKit))
extension NSApplication {
    public struct ModalResponse: RawRepresentable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public init(_ rawValue: Int) { self.rawValue = rawValue }

        public static let OK = ModalResponse(1)
        public static let cancel = ModalResponse(0)
        public static let stop = ModalResponse(-1000)
        public static let abort = ModalResponse(-1001)
        public static let `continue` = ModalResponse(-1002)
        public static let alertFirstButtonReturn = ModalResponse(1000)
        public static let alertSecondButtonReturn = ModalResponse(1001)
        public static let alertThirdButtonReturn = ModalResponse(1002)
    }
}

/// A button of an `NSAlert`. TepUI has no `NSButton` for other places: use a `Button` there.
@MainActor @preconcurrency
public final class NSButton {
    public var title: String
    /// Escape, `"\u{1b}"`, makes it the button that cancels.
    public var keyEquivalent: String
    public var hasDestructiveAction = false

    init(title: String) {
        self.title = title
        keyEquivalent = title == "Cancel" ? "\u{1b}" : ""
    }

    var role: ButtonRole? { hasDestructiveAction ? .destructive : keyEquivalent == "\u{1b}" ? .cancel : nil }
}

/// The app's main window shows it. No host can wait for the answer in the middle of a function, as a Mac does:
/// `runModal()` shows the alert and returns at once, so code that needs the answer uses `beginSheetModal(for:)`.
@MainActor @preconcurrency
public final class NSAlert {
    public enum Style: UInt, Sendable {
        case warning = 0
        case informational = 1
        case critical = 2
    }

    public var messageText = "Alert"
    public var informativeText = ""
    public var alertStyle = Style.warning
    public private(set) var buttons: [NSButton] = []

    public init() {}

    public convenience init(error: any Error) {
        self.init()
        messageText = error.localizedDescription
        informativeText = (error as? any LocalizedError)?.recoverySuggestion ?? (error as NSError).localizedRecoverySuggestion ?? ""
    }

    @discardableResult
    public func addButton(withTitle title: String) -> NSButton {
        let button = NSButton(title: title)
        buttons.append(button)
        return button
    }

    /// Shows the alert, and returns before it is answered.
    public func runModal() { beginSheetModal(for: nil) }

    @available(*, unavailable, message: "TepUI can't wait here for the answer. Use beginSheetModal(for:completionHandler:), or 'await' beginSheetModal(for:).")
    public func runModal() -> NSApplication.ModalResponse { fatalError() }

    /// Answers `.cancel` if the alert went away without a button.
    public func beginSheetModal(for sheetWindow: NSWindow?, completionHandler handler: (@MainActor (NSApplication.ModalResponse) -> Void)? = nil) {
        if buttons.isEmpty { addButton(withTitle: "OK") }
        _AppAlerts.shared.show(_AppAlert(
            title: messageText, message: informativeText.isEmpty ? nil : informativeText, isCritical: alertStyle == .critical,
            buttons: buttons.map { .init(title: $0.title, role: $0.role) }
        ) { chosen in handler?(chosen.map { .init(1000 + $0) } ?? .cancel) })
    }

    @discardableResult
    public func beginSheetModal(for sheetWindow: NSWindow?) async -> NSApplication.ModalResponse {
        await withCheckedContinuation { answer in beginSheetModal(for: sheetWindow) { answer.resume(returning: $0) } }
    }
}

@MainActor public var NSApp: NSApplication! { .shared }
#endif
