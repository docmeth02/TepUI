/// What the views of one window or sheet ask for with `.preferredColorScheme`. It belongs to all of that window or sheet, not
/// only to the views under the modifier.
@MainActor
final class _ColorSchemeWishes {
    private var wishes: [(view: UInt64, scheme: ColorScheme)] = []
    private let changed: @MainActor () -> Void

    init(changed: @escaping @MainActor () -> Void) { self.changed = changed }

    /// The outermost one, as it is updated first.
    var scheme: ColorScheme? { wishes.first?.scheme }

    func set(_ scheme: ColorScheme?, for view: UInt64) {
        let old = self.scheme, index = wishes.firstIndex { $0.view == view }
        switch (index, scheme) {
        case let (index?, scheme?): wishes[index].scheme = scheme
        case let (index?, nil): wishes.remove(at: index)
        case let (nil, scheme?): wishes.append((view, scheme))
        case (nil, nil): return
        }
        if self.scheme != old { changed() }
    }
}

/// What `.preferredColorScheme` sets.
public struct PreferredColorSchemeKey: PreferenceKey {
    public static var defaultValue: ColorScheme? { nil }
    public static func reduce(value: inout ColorScheme?, nextValue: () -> ColorScheme?) { value = value ?? nextValue() }
}

/// The scheme that the app asks for in all its windows, with `NSApp.appearance`. A view's `.preferredColorScheme` goes first.
@MainActor
final class _AppColorScheme {
    static let shared = _AppColorScheme()

    private struct Window { weak var reconciler: Reconciler? }
    private var windows: [Window] = []

    var asked: ColorScheme? {
        didSet {
            guard asked != oldValue else { return }
            for window in windows {
                window.reconciler?.tellPreferredColorScheme()
                window.reconciler?.applyColorScheme()
            }
        }
    }

    /// What it asks for, or the system's.
    var shown: ColorScheme { asked ?? windows.last { $0.reconciler != nil }?.reconciler?.systemColorScheme ?? .light }

    func add(_ reconciler: Reconciler) {
        windows.removeAll { $0.reconciler == nil || $0.reconciler === reconciler }
        windows.append(Window(reconciler: reconciler))
        if asked != nil { reconciler.tellPreferredColorScheme() }
    }
}

private struct ColorSchemeWishesKey: EnvironmentKey {
    static let defaultValue: _ColorSchemeWishes? = nil
}

extension EnvironmentValues {
    var colorSchemeWishes: _ColorSchemeWishes? {
        get { self[ColorSchemeWishesKey.self] }
        set { self[ColorSchemeWishesKey.self] = newValue }
    }
}

extension ViewNode {
    private static let wishesSlot = 115, wisherSlot = 116

    /// For a view with `.preferredColorScheme`: tells the window or sheet it is in.
    func prefer(_ scheme: ColorScheme?, in environment: EnvironmentValues) {
        guard let wishes = environment.colorSchemeWishes else { return }
        if stateBackings[Self.wisherSlot] == nil {
            stateBackings[Self.wisherSlot] = wishes
            cleanupActions.append { [nodeID] in wishes.set(nil, for: nodeID) }
        }
        wishes.set(scheme, for: nodeID)
    }

    /// For a sheet: what its content asks for, which `environment`, its content's, then has.
    func presentedColorScheme(_ environment: inout EnvironmentValues) -> ColorScheme? {
        let wishes = stateBackings[Self.wishesSlot] as? _ColorSchemeWishes ?? _ColorSchemeWishes { [weak self] in
            guard let self else { return }
            reconciler?.schemeChanged(ofPresentation: self)
        }
        stateBackings[Self.wishesSlot] = wishes
        environment.colorSchemeWishes = wishes
        if environment._documentCommands != nil { environment._documentCommands = nil }
        guard let scheme = wishes.scheme else { return environment.ownColorScheme }
        environment.follow(scheme)
        return scheme
    }

    /// The widget that this is in. A sheet, which also holds the view it is on, only knows of its own scheme.
    var widgetAround: ViewNode? {
        sequence(first: self, next: \.parent).dropFirst().first { $0.widgetHandle != nil && $0.lastDescriptor?.kind != .sheet }
    }

    fileprivate var schemeWishedInside: ColorScheme? { (stateBackings[Self.wishesSlot] as? _ColorSchemeWishes)?.scheme }
}

extension Reconciler {
    fileprivate func schemeChanged(ofPresentation node: ViewNode) {
        presentedSchemes.removeAll { $0.node == node.nodeID }
        if let scheme = node.schemeWishedInside { presentedSchemes.append((node.nodeID, scheme)) }
        tellPreferredColorScheme()
        // One that is closing keeps its look until it is gone.
        if node.previousObservedValue as? Bool == true { node.markDirty() }
    }

    func tellPreferredColorScheme() {
        let window = windowSchemeWishes?.scheme ?? _AppColorScheme.shared.asked
        backend.setPreferredColorScheme(window, inFront: presentedSchemes.last?.scheme ?? window)
    }

    /// The window's own, or what a view in it asks for.
    func applyColorScheme() {
        let scheme = windowSchemeWishes?.scheme ?? _AppColorScheme.shared.asked ?? systemColorScheme
        // Setting the same one would make it another environment, in which every view is evaluated.
        if rootEnvironment.colorScheme != scheme { rootEnvironment.follow(scheme) }
        guard let rootNode, rootNode.environment.colorScheme != scheme else { return }
        rootNode.environment = rootEnvironment
        rootNode.markDirty()
        flushIfNeeded()
    }
}
