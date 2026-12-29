import Foundation

// `UIActivityViewController`, which shares what `ShareLink` shares, but from code.

#if !((os(iOS) || os(tvOS) || os(visionOS) || os(watchOS) || targetEnvironment(macCatalyst)) && canImport(UIKit))
/// Only there so that code compiles which passes some: a system's own share sheet has no place for them.
@MainActor @preconcurrency
open class UIActivity {
    public struct ActivityType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
    }

    public init() {}
}

/// Shares texts and links when it is presented, or shown by a representable. Where the system has no share sheet,
/// as on Linux, it offers to copy or mail them.
@MainActor @preconcurrency
open class UIActivityViewController: UIViewController {
    public typealias CompletionWithItemsHandler = (UIActivity.ActivityType?, Bool, [Any]?, (any Error)?) -> Void

    /// Other systems don't tell what became of it: true means that they were handed the items.
    open var completionWithItemsHandler: CompletionWithItemsHandler?
    open var excludedActivityTypes: [UIActivity.ActivityType]?
    private let items: [String]
    private var shownID: Int?

    public init(activityItems: [Any], applicationActivities: [UIActivity]?) {
        items = activityItems.compactMap { ($0 as? String) ?? ($0 as? URL)?.absoluteString }
        if items.count < activityItems.count {
            TepDiagnostics.report("UIActivityViewController shares texts and URLs only. For other things, write a file and share its URL.")
        }
        super.init()
    }

    open override func loadView() {
        view = TepHostingUIView(AnyView(_ActivityView(items: items) { [weak self] in self?.completionWithItemsHandler?(nil, true, nil, nil) }))
    }

    override func wasPresented() {
        if let handler = _AppAlerts.shared.shareHandler {
            if !items.isEmpty { handler.share(items) }
            return finish(!items.isEmpty)
        }
        let ways = ShareWay.allCases
        shownID = _AppAlerts.shared.show(_AppAlert(
            title: items.joined(separator: "\n"), buttons: ways.map { .init(title: $0.title) } + [.init(title: "Cancel", role: .cancel)]
        ) { chosen in
            self.shownID = nil
            let way = chosen.flatMap { ways.indices.contains($0) ? ways[$0] : nil }
            switch way {
            case .copy: UIPasteboard.general.string = self.items.joined(separator: "\n")
            case .email: if let mail = ShareWay.mail(self.items) { TepPlatformURLOpener.open(mail) }
            case nil: break
            }
            self.finish(way != nil)
        })
    }

    override func wasDismissed() {
        guard let id = shownID else { return }
        shownID = nil
        _AppAlerts.shared.withdraw(id)
    }

    private func finish(_ completed: Bool) {
        if let presenter = presentingViewController, presenter.presentedViewController === self { presenter.dismiss(animated: true) }
        completionWithItemsHandler?(nil, completed, nil, nil)
    }
}

/// What a representable shows of it, mostly in a sheet, which makes way for the system's.
private struct _ActivityView: View {
    let items: [String]
    let shared: () -> Void
    @Environment(\.shareHandler) private var handler
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let handler {
            Color.clear.onAppear {
                handler.share(items)
                done()
            }
        } else {
            VStack { ShareWays(items: items.map { .text($0) }, done: done) }.padding()
        }
    }

    private func done() {
        dismiss()
        shared()
    }
}

/// Nil from `popoverPresentationController`, as on an iPhone: nothing here is shown in a popover.
@MainActor @preconcurrency
public final class UIPopoverPresentationController {
    public var sourceView: UIView?
    public var sourceRect: CGRect = .zero
    public var permittedArrowDirections: UIPopoverArrowDirection = .any
    private init() {}
}

public struct UIPopoverArrowDirection: OptionSet, Sendable {
    public let rawValue: UInt
    nonisolated public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let up = Self(rawValue: 1)
    public static let down = Self(rawValue: 2)
    public static let left = Self(rawValue: 4)
    public static let right = Self(rawValue: 8)
    public static let any = Self(rawValue: 15)
}

extension UIViewController {
    public var popoverPresentationController: UIPopoverPresentationController? { nil }
}

// MARK: - Background tasks

public struct UIBackgroundTaskIdentifier: RawRepresentable, Hashable, Sendable {
    public let rawValue: Int
    nonisolated public init(rawValue: Int) { self.rawValue = rawValue }
    public static let invalid = Self(rawValue: 0)
}

/// Desktop programs go on running in the background, so there is nothing to ask for. Android decides by itself how
/// long an app goes on: work that has to be finished belongs in a `WorkManager` job there.
extension UIApplication {
    private static var lastBackgroundTask = 0

    public var backgroundTimeRemaining: TimeInterval { .greatestFiniteMagnitude }

    /// The handler is never called.
    public func beginBackgroundTask(
        withName taskName: String? = nil, expirationHandler handler: (@MainActor @Sendable () -> Void)? = nil
    ) -> UIBackgroundTaskIdentifier {
        Self.lastBackgroundTask += 1
        return UIBackgroundTaskIdentifier(rawValue: Self.lastBackgroundTask)
    }

    public func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier) {}
}
#endif
