import Foundation
import Observation

// Forms of the view modifiers that existing apps call, besides those that are declared with what they do.

// MARK: - Backgrounds and overlays

/// `.background(_:)` with a style. A color is one of the host's own backgrounds, clipped to a shape
/// that hosts know; a gradient or another shape is a view behind the content.
public struct _StyledBackground<Content: View, S: Shape, Style: ShapeStyle>: _BuiltinView {
    public typealias Body = Never
    public var body: Never { fatalError() }

    nonisolated(unsafe) let content: Content
    /// Nil for all of the view.
    nonisolated(unsafe) let shape: S?
    let style: Style
    var fillStyle = FillStyle()

    private var isColor: Bool {
        guard style.gradientPaint == nil, (style as? AnyShapeStyle)?.blend == nil else { return false }
        guard let shape else { return true }
        return !fillStyle.isEOFilled && (shape._shapeCornerRadius != nil || shape._shapeKind == "rectangle")
    }

    private var plain: _ModifierView<Content> {
        _ModifierView(content: content) {
            $0.backgroundColor = style._resolvedColorValue
            if let radius = shape?._shapeCornerRadius { $0.cornerRadius = radius }
        }
    }

    func _reconcile(
        into node: ViewNode, reconciler: Reconciler, environment: EnvironmentValues, modifiers: ModifierContext
    ) {
        if isColor {
            plain._reconcile(into: node, reconciler: reconciler, environment: environment, modifiers: modifiers)
            return
        }
        let id = node.identity.appending(.slot(92))
        func show(_ view: some View) {
            let child = reconciler.reconcile(
                view: view, existing: node.childrenByIdentity[id], identity: id,
                environment: environment, modifiers: modifiers, parent: node
            )
            reconciler.replaceChildren(of: node, with: [child])
        }
        if let shape {
            show(content.background { shape.fill(style, style: fillStyle) })
        } else {
            show(content.background { Rectangle().fill(style) })
        }
    }
}

extension _StyledBackground: _LabelDescriptorProvider {
    nonisolated func _extractLabel() -> _ExtractedLabel {
        (content as? any _LabelDescriptorProvider)?._extractLabel() ?? _ExtractedLabel(title: "", systemImage: nil)
    }
}

extension _StyledBackground: _RowsWrapper {
    var _holdsRows: Bool { isColor && plain._holdsRows }
    func _rowModifiers() -> ModifierContext { plain._rowModifiers() }
}

extension _StyledBackground: _SelectionEntryProvider {
    func _collectSelectionEntries() -> [_SelectionEntry] { plain._collectSelectionEntries() }
}

extension _StyledBackground: _DrawnTextProvider {
    nonisolated var _drawnText: [_DrawnText] { TepCore._drawnText(in: content) }
}

extension View {
    public nonisolated func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        background(BackgroundStyle(), ignoresSafeAreaEdges: edges)
    }

    public nonisolated func background<S: Shape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        background(BackgroundStyle(), in: shape, fillStyle: fillStyle)
    }

    public func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        overlay { Rectangle().fill(style) }
    }

    public func overlay<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View {
        overlay { shape.fill(style, style: fillStyle) }
    }

    /// The styles for `.secondary` and `.tertiary` have no effect yet.
    public nonisolated func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>(
        _ primary: S1, _ secondary: S2, _ tertiary: S3
    ) -> some View {
        foregroundStyle(levels: primary, [secondary._resolvedColorValue, tertiary._resolvedColorValue])
    }

    /// The colors of the view, each part times that of `color`.
    public nonisolated func colorMultiply(_ color: Color) -> some View {
        let color = color.resolve(in: EnvironmentValues())
        let factors = [color.red, color.green, color.blue, color.opacity].map(Double.init)
        return colorLayer(_ColorEffect(kind: .multiply, factors: factors))
    }

    /// Black becomes clear, and white opaque.
    public nonisolated func luminanceToAlpha() -> some View { colorLayer(_ColorEffect(kind: .luminanceToAlpha)) }

    private nonisolated func colorLayer(_ effect: _ColorEffect) -> some View {
        #if os(Linux)
        // GTK can do this to what is in a widget, not to its background.
        return _ModifierView(content: ZStack { self }) { $0.colorEffects = [effect] }
        #else
        return _ModifierView(content: self) { $0.colorEffects = [effect] }
        #endif
    }

    /// For all the texts in the view that have none of their own.
    nonisolated public func baselineOffset(_ offset: CGFloat) -> some View {
        _ModifierView(content: self) { $0.baselineOffset = Double(offset) }
    }

    /// Hosts move a view with all that is in it already.
    nonisolated public func geometryGroup() -> some View { self }

    /// Behind the content of a sheet or popover.
    public func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        let color = (content() as? Color) ?? .clear
        return background(alignment: alignment, content: content).presentationBackground(color)
    }

    public func contextMenu<M: View, P: View>(
        @ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P
    ) -> some View {
        // Only iOS shows the preview.
        contextMenu(menuItems: menuItems)
    }

    public func overlayPreferenceValue<K: PreferenceKey, V: View>(
        _ key: K.Type, alignment: Alignment, @ViewBuilder _ transform: @escaping @MainActor (K.Value) -> V
    ) -> some View {
        var view = _OverlayPreferenceValueModifierView<Self, K, V>(content: self, transform: transform)
        view.alignment = alignment
        return view
    }

    public func backgroundPreferenceValue<K: PreferenceKey, V: View>(
        _ key: K.Type, alignment: Alignment, @ViewBuilder _ transform: @escaping @MainActor (K.Value) -> V
    ) -> some View {
        var view = _BackgroundPreferenceValueModifierView<Self, K, V>(content: self, transform: transform)
        view.alignment = alignment
        return view
    }

    nonisolated public func scrollTransition(
        topLeading: ScrollTransitionConfiguration, bottomTrailing: ScrollTransitionConfiguration, axis: Axis? = nil,
        transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect
    ) -> _VisualEffectModifierView<Self> {
        let effect: @Sendable (ScrollTransitionPhase) -> any VisualEffect = { transition(EmptyVisualEffect(), $0) }
        return _VisualEffectModifierView(
            content: self, evaluate: { _ in effect(.identity) },
            scrollEffect: _ScrollEffect(effect: effect, topLeading: topLeading, bottomTrailing: bottomTrailing, axis: axis)
        )
    }
}

// MARK: - Gestures, focus, tasks and transactions

extension View {
    /// The name is for UIKit's gesture recognizers.
    public nonisolated func gesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        self.gesture(gesture, isEnabled: isEnabled)
    }

    /// The name is for UIKit's gesture recognizers.
    public nonisolated func simultaneousGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        simultaneousGesture(gesture, isEnabled: isEnabled)
    }

    /// The name is for UIKit's gesture recognizers.
    public nonisolated func highPriorityGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        highPriorityGesture(gesture, isEnabled: isEnabled)
    }

    @_disfavoredOverload
    public func focusable(_ isFocusable: Bool = true, onFocusChange: @escaping @MainActor (Bool) -> Void) -> some View {
        _FocusableView(content: self, isFocusable: isFocusable, changed: onFocusChange)
    }

    /// The name is for debuggers.
    @_disfavoredOverload
    public func task(
        name: String?, priority: TaskPriority = .userInitiated, _ action: @escaping @MainActor () async -> Void
    ) -> some View {
        task(priority: priority, action)
    }

    public func task<T: Equatable>(
        id: T, name: String?, priority: TaskPriority = .userInitiated, _ action: @escaping @MainActor () async -> Void
    ) -> some View {
        task(id: id, priority: priority, action)
    }

    /// For the updates in which `value` changes.
    public func transaction(value: some Equatable, _ transform: @escaping (inout Transaction) -> Void) -> some View {
        _TransactionView(content: self, transform: transform, value: value)
    }

    /// For the modifiers of `body`.
    public func transaction<V: View>(
        _ transform: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V
    ) -> some View {
        _TransactionView(content: body(PlaceholderContentView(self)), transform: transform)
    }

    /// Without `includeOptional`, SwiftUI's own lists don't look for the tag in a selection of optionals. Here they do.
    public nonisolated func tag<V: Hashable>(_ tag: V, includeOptional: Bool) -> _TaggedView<Self, V> { self.tag(tag) }

    /// The person can't arrange the toolbar.
    public func toolbar<Content: View>(id: String, @ViewBuilder content: () -> Content) -> some View { toolbar(content: content) }

    /// Offers an observable object to `@FocusedValue(Model.self)`.
    public nonisolated func focusedValue<T: AnyObject & Observable>(_ object: T?) -> some View {
        focusedValue(\FocusedValues[object: _FocusedObjectKey<T>()], object)
    }

    /// The same as `focusedValue`: what a window's views offer counts while it is in front.
    public nonisolated func focusedSceneValue<T: AnyObject & Observable>(_ object: T?) -> some View { focusedValue(object) }

    /// Shortcuts are the same in every language.
    public nonisolated func keyboardShortcut(
        _ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: KeyboardShortcut.Localization
    ) -> some View {
        keyboardShortcut(key, modifiers: modifiers)
    }
}

/// One modifier, then another.
public struct _JoinedModifiers<First: ViewModifier, Second: ViewModifier>: ViewModifier {
    nonisolated(unsafe) let first: First
    nonisolated(unsafe) let second: Second
    public func body(content: Content) -> some View { content.modifier(first).modifier(second) }
}

private struct ModifierInTransaction<Base: ViewModifier>: ViewModifier {
    let base: Base
    let transform: (inout Transaction) -> Void
    func body(content: Content) -> some View { content.transaction(transform) { $0.modifier(base) } }
}

extension ViewModifier {
    nonisolated public func concat<T: ViewModifier>(_ modifier: T) -> _JoinedModifiers<Self, T> { _JoinedModifiers(first: self, second: modifier) }

    /// For what the modifier changes, not for its content.
    public func animation(_ animation: Animation?) -> some ViewModifier { transaction { if !$0.disablesAnimations { $0.animation = animation } } }
    public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some ViewModifier {
        ModifierInTransaction(base: self, transform: transform)
    }
}

extension View {
    /// Moves a view away from what is in the corners of its container, such as the buttons of a window on iPadOS. Nothing
    /// is over an app's views there on the other systems.
    nonisolated public func containerCornerOffset(_ edges: Edge.Set, sizeToFit: Bool = false) -> some View { self }
}

extension FocusedValue where Value: AnyObject & Observable {
    nonisolated public init(_ objectType: Value.Type) {
        self.init(\FocusedValues[object: _FocusedObjectKey<Value>()])
    }
}

extension KeyboardShortcut {
    public struct Localization: Hashable, Sendable {
        let name: String
        nonisolated public static let automatic = Localization(name: "automatic")
        nonisolated public static let withoutMirroring = Localization(name: "withoutMirroring")
        nonisolated public static let custom = Localization(name: "custom")
    }
}

extension ToolbarItem {
    /// The person can't arrange the toolbar, so every item shows.
    nonisolated public init(
        id: String, placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content
    ) {
        self.init(placement: placement, content: content)
    }
}

extension MenuStyle where Self == _MenuStyleDescriptor {
    nonisolated public static var borderedButton: _MenuStyleDescriptor { _MenuStyleDescriptor(name: "button") }
}

private struct IsLuminanceReducedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// For a display that is always on. No host tells of one.
    public var isLuminanceReduced: Bool {
        get { self[IsLuminanceReducedKey.self] }
        set { self[IsLuminanceReducedKey.self] = newValue }
    }
}

// MARK: - Accessibility

extension View {
    public func accessibilityLabel<V: View>(@ViewBuilder content: (PlaceholderContentView<Self>) -> V) -> some View {
        accessibilityLabel((content(PlaceholderContentView(self)) as? any _LabelDescriptorProvider)?._extractLabel().title ?? "")
    }

    public func accessibilityAction<Label: View>(
        action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label
    ) -> some View {
        accessibilityAction(named: (label() as? any _LabelDescriptorProvider)?._extractLabel().title ?? "", action)
    }

    public nonisolated func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool = true) -> some View {
        accessibilityInputLabels(isEnabled ? inputLabels.map(\.content) : [])
    }

    public nonisolated func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool = true) -> some View {
        accessibilityInputLabels(isEnabled ? inputLabelKeys.map(\.stringValue) : [])
    }

    @_disfavoredOverload
    public nonisolated func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> some View {
        accessibilityInputLabels(isEnabled ? inputLabels.map { String($0) } : [])
    }

    // The first names of these.
    public nonisolated func accessibility(addTraits traits: AccessibilityTraits) -> some View { accessibilityAddTraits(traits) }
    public nonisolated func accessibility(removeTraits traits: AccessibilityTraits) -> some View { accessibilityRemoveTraits(traits) }
    public nonisolated func accessibility(sortPriority: Double) -> some View { accessibilitySortPriority(sortPriority) }
    public nonisolated func accessibility(inputLabels: [Text]) -> some View { accessibilityInputLabels(inputLabels) }
    public nonisolated func accessibility(activationPoint: CGPoint) -> some View { accessibilityActivationPoint(activationPoint) }
    public nonisolated func accessibility(activationPoint: UnitPoint) -> some View { accessibilityActivationPoint(activationPoint) }
}

// MARK: - Alerts and dialogs

extension Binding {
    /// Whether there is a value. Setting it to false takes the value away.
    func isPresent<T>() -> Binding<Bool> where Value == T? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}

extension View {
    public func alert<A: View, T>(
        _ titleKey: LocalizedStringKey, item data: Binding<T?>, @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A
    ) -> some View {
        alert(titleKey, isPresented: data.isPresent(), presenting: data.wrappedValue, actions: actions)
    }

    public func alert<A: View, M: View, T>(
        _ titleKey: LocalizedStringKey, item data: Binding<T?>,
        @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (T) -> M
    ) -> some View {
        alert(titleKey, isPresented: data.isPresent(), presenting: data.wrappedValue, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func alert<S: StringProtocol, A: View, T>(
        _ title: S, item data: Binding<T?>, @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A
    ) -> some View {
        alert(String(title), isPresented: data.isPresent(), presenting: data.wrappedValue, actions: actions)
    }

    @_disfavoredOverload
    public func alert<S: StringProtocol, A: View, M: View, T>(
        _ title: S, item data: Binding<T?>,
        @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (T) -> M
    ) -> some View {
        alert(String(title), isPresented: data.isPresent(), presenting: data.wrappedValue, actions: actions, message: message)
    }

    public func alert<A: View, T>(
        _ title: Text, item data: Binding<T?>, @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A
    ) -> some View {
        alert(title, isPresented: data.isPresent(), presenting: data.wrappedValue, actions: actions)
    }

    public func alert<A: View, M: View, T>(
        _ title: Text, item data: Binding<T?>,
        @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (T) -> M
    ) -> some View {
        alert(title, isPresented: data.isPresent(), presenting: data.wrappedValue, actions: actions, message: message)
    }

    public func confirmationDialog<A: View, T>(
        _ titleKey: LocalizedStringKey, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A
    ) -> some View {
        confirmationDialog(titleKey, isPresented: data.isPresent(), titleVisibility: titleVisibility, presenting: data.wrappedValue, actions: actions)
    }

    public func confirmationDialog<A: View, M: View, T>(
        _ titleKey: LocalizedStringKey, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (T) -> M
    ) -> some View {
        confirmationDialog(titleKey, isPresented: data.isPresent(), titleVisibility: titleVisibility, presenting: data.wrappedValue, actions: actions, message: message)
    }

    @_disfavoredOverload
    public func confirmationDialog<S: StringProtocol, A: View, T>(
        _ title: S, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A
    ) -> some View {
        confirmationDialog(String(title), isPresented: data.isPresent(), titleVisibility: titleVisibility, presenting: data.wrappedValue, actions: actions)
    }

    @_disfavoredOverload
    public func confirmationDialog<S: StringProtocol, A: View, M: View, T>(
        _ title: S, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (T) -> M
    ) -> some View {
        confirmationDialog(String(title), isPresented: data.isPresent(), titleVisibility: titleVisibility, presenting: data.wrappedValue, actions: actions, message: message)
    }

    public func confirmationDialog<A: View, T>(
        _ title: Text, item data: Binding<T?>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A
    ) -> some View {
        confirmationDialog(title, isPresented: data.isPresent(), titleVisibility: titleVisibility, presenting: data.wrappedValue, actions: actions)
    }

    public func confirmationDialog<A: View, M: View, T>(
        _ title: Text, item data: Binding<T?>, titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: @escaping @MainActor @Sendable (T) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (T) -> M
    ) -> some View {
        confirmationDialog(title, isPresented: data.isPresent(), titleVisibility: titleVisibility, presenting: data.wrappedValue, actions: actions, message: message)
    }

    /// The title is the error's description.
    public func alert<E: LocalizedError, A: View>(
        isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: @escaping @MainActor @Sendable () -> A
    ) -> some View {
        alert(error.map(_title) ?? "", isPresented: isPresented, presenting: error) { _ in actions() }
    }

    public func alert<E: LocalizedError, A: View, M: View>(
        isPresented: Binding<Bool>, error: E?,
        @ViewBuilder actions: @escaping @MainActor @Sendable (E) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (E) -> M
    ) -> some View {
        alert(error.map(_title) ?? "", isPresented: isPresented, presenting: error, actions: actions, message: message)
    }

    public func alert<E: Error, A: View>(error: Binding<E?>, @ViewBuilder actions: @escaping @MainActor @Sendable () -> A) -> some View {
        alert(error.wrappedValue.map(_title) ?? "", isPresented: error.isPresent(), presenting: error.wrappedValue) { _ in actions() }
    }

    public func alert<E: Error, A: View, M: View>(
        error: Binding<E?>,
        @ViewBuilder actions: @escaping @MainActor @Sendable (E) -> A, @ViewBuilder message: @escaping @MainActor @Sendable (E) -> M
    ) -> some View {
        alert(error.wrappedValue.map(_title) ?? "", isPresented: error.isPresent(), presenting: error.wrappedValue, actions: actions, message: message)
    }

    private nonisolated func _title(_ error: any Error) -> String {
        (error as? any LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

// MARK: - Exporting

extension View {
    /// Saves `item` in the first of its types that is one of `contentTypes`.
    public func fileExporter<T: Transferable>(
        isPresented: Binding<Bool>, item: T?, contentTypes: [UTType] = [], defaultFilename: String? = nil,
        onCompletion: @escaping @MainActor (Result<URL, any Error>) -> Void, onCancellation: @escaping @MainActor () -> Void = {}
    ) -> some View {
        _fileExporter(
            isPresented: isPresented, contentTypes: contentTypes, defaultFilename: defaultFilename,
            write: item.map { item in
                let item = item
                return { type, done in
                #if canImport(Darwin)
                done(.failure(CocoaError(.featureUnsupported))) // Apple's own Transferable, which SwiftUI exports
                #else
                Task {
                    do {
                        let parts = try await T._parts(of: item)
                        done(.success((parts.first { $0.type.conforms(to: type) } ?? parts.first)?.data))
                    } catch {
                        done(.failure(error))
                    }
                }
                #endif
                }
            },
            onCompletion: onCompletion, onCancellation: onCancellation)
    }
}

extension View {
    /// Saves each item in a file of its own. Asks for a folder; on Android, for the place of one file after the other.
    public func fileExporter<C: Collection, T: Transferable>(
        isPresented: Binding<Bool>, items: C, contentTypes: [UTType] = [],
        onCompletion: @escaping @MainActor (Result<[URL], any Error>) -> Void, onCancellation: @escaping @MainActor () -> Void = {}
    ) -> some View where C.Element == T {
        _filesExporter(
            isPresented: isPresented, contentTypes: contentTypes,
            files: items.map { item in
                let item = item
                return { type in
                    #if canImport(Darwin)
                    throw CocoaError(.featureUnsupported) // Apple's own Transferable, which SwiftUI exports
                    #else
                    let parts = try await T._parts(of: item)
                    return (nil, (parts.first { $0.type.conforms(to: type) } ?? parts.first)?.data)
                    #endif
                }
            },
            onCompletion: onCompletion, onCancellation: onCancellation)
    }
}

// MARK: - Searching

/// The tokens of a search, each with a button that removes it.
private struct _SearchTokens<C: RandomAccessCollection & RangeReplaceableCollection, T: View>: View where C.Element: Identifiable {
    let tokens: Binding<C>
    let token: @MainActor (C.Element) -> T

    var body: some View {
        if !tokens.wrappedValue.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tokens.wrappedValue) { element in
                        HStack(spacing: 4) {
                            token(element)
                            Button { tokens.wrappedValue.removeAll { $0.id == element.id } } label: { Image(systemName: "xmark") }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove")
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.2), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }
}

extension View {
    private nonisolated func _searchable(_ text: Binding<String>, _ prompt: String?, isPresented: Binding<Bool>? = nil) -> _SearchableModifierView<Self> {
        _SearchableModifierView(content: self, text: text, prompt: prompt ?? "Search", isPresented: isPresented)
    }

    private func _searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        _ text: Binding<String>, _ prompt: String?, tokens: Binding<C>, suggested: Binding<C>? = nil,
        isPresented: Binding<Bool>? = nil, token: @escaping @MainActor (C.Element) -> T
    ) -> _SearchableModifierView<Self> where C.Element: Identifiable {
        var view = _searchable(text, prompt, isPresented: isPresented)
        view.tokens = AnyView(_SearchTokens(tokens: tokens, token: token))
        if let suggested {
            // Those that the search has aren't offered again.
            let left = suggested.wrappedValue.filter { one in !tokens.wrappedValue.contains { $0.id == one.id } }
            view.suggestedTokens = _SearchSuggestions(views: AnyView(ForEach(Array(left)) { element in
                Button {
                    tokens.wrappedValue.append(element)
                    text.wrappedValue = ""
                } label: { token(element).frame(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(.plain)
            }), isEmpty: left.isEmpty)
        }
        return view
    }

    private func _editable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View>(
        _ tokens: Binding<C>, _ token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> @MainActor (C.Element) -> T where C.Element: Identifiable {
        { element in
            token(Binding(get: { tokens.wrappedValue.first { $0.id == element.id } ?? element }, set: { value in
                if let index = tokens.wrappedValue.firstIndex(where: { $0.id == element.id }) { tokens.wrappedValue[index] = value }
            }))
        }
    }

    public nonisolated func searchable(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey
    ) -> _SearchableModifierView<Self> {
        _searchable(text, prompt.stringValue)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt.stringValue, tokens: tokens, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt.stringValue, tokens: tokens, suggested: suggestedTokens, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View>(
        text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey, @ViewBuilder token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt.stringValue, tokens: editableTokens, token: _editable(editableTokens, token))
    }

    public nonisolated func searchable(
        text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey
    ) -> _SearchableModifierView<Self> {
        _searchable(text, prompt.stringValue, isPresented: isPresented)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt.stringValue, tokens: tokens, isPresented: isPresented, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt.stringValue, tokens: tokens, suggested: suggestedTokens, isPresented: isPresented, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View>(
        text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey, @ViewBuilder token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt.stringValue, tokens: editableTokens, isPresented: isPresented, token: _editable(editableTokens, token))
    }

    public func searchable<V: View>(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey, @ViewBuilder suggestions: () -> V
    ) -> some View {
        _searchable(text, prompt.stringValue).searchSuggestions(suggestions)
    }

    public nonisolated func searchable(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil
    ) -> _SearchableModifierView<Self> {
        _searchable(text, prompt?.content)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt?.content, tokens: tokens, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt?.content, tokens: tokens, suggested: suggestedTokens, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View>(
        text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt?.content, tokens: editableTokens, token: _editable(editableTokens, token))
    }

    public nonisolated func searchable(
        text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil
    ) -> _SearchableModifierView<Self> {
        _searchable(text, prompt?.content, isPresented: isPresented)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt?.content, tokens: tokens, isPresented: isPresented, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt?.content, tokens: tokens, suggested: suggestedTokens, isPresented: isPresented, token: token)
    }

    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View>(
        text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, prompt?.content, tokens: editableTokens, isPresented: isPresented, token: _editable(editableTokens, token))
    }

    public func searchable<V: View>(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil, @ViewBuilder suggestions: () -> V
    ) -> some View {
        _searchable(text, prompt?.content).searchSuggestions(suggestions)
    }

    @_disfavoredOverload
    public nonisolated func searchable<S: StringProtocol>(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S
    ) -> _SearchableModifierView<Self> {
        _searchable(text, String(prompt))
    }

    @_disfavoredOverload
    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(
        text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: S, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, String(prompt), tokens: tokens, token: token)
    }

    @_disfavoredOverload
    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: S, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, String(prompt), tokens: tokens, suggested: suggestedTokens, token: token)
    }

    @_disfavoredOverload
    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View, S: StringProtocol>(
        text: Binding<String>, editableTokens: Binding<C>, placement: SearchFieldPlacement = .automatic,
        prompt: S, @ViewBuilder token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, String(prompt), tokens: editableTokens, token: _editable(editableTokens, token))
    }

    @_disfavoredOverload
    public nonisolated func searchable<S: StringProtocol>(
        text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: S
    ) -> _SearchableModifierView<Self> {
        _searchable(text, String(prompt), isPresented: isPresented)
    }

    @_disfavoredOverload
    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(
        text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: S, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, String(prompt), tokens: tokens, isPresented: isPresented, token: token)
    }

    @_disfavoredOverload
    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection, T: View, S: StringProtocol>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: S, @ViewBuilder token: @escaping @MainActor (C.Element) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, String(prompt), tokens: tokens, suggested: suggestedTokens, isPresented: isPresented, token: token)
    }

    @_disfavoredOverload
    public func searchable<C: RandomAccessCollection & RangeReplaceableCollection & MutableCollection, T: View, S: StringProtocol>(
        text: Binding<String>, editableTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: S, @ViewBuilder token: @escaping @MainActor (Binding<C.Element>) -> T
    ) -> some View where C.Element: Identifiable {
        _searchable(text, String(prompt), tokens: editableTokens, isPresented: isPresented, token: _editable(editableTokens, token))
    }

    @_disfavoredOverload
    public func searchable<V: View, S: StringProtocol>(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S, @ViewBuilder suggestions: () -> V
    ) -> some View {
        _searchable(text, String(prompt)).searchSuggestions(suggestions)
    }
}
