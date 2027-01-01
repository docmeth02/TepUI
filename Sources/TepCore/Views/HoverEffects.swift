/// How a view stands out under a mouse's pointer, made of the system's effects.
@MainActor
public protocol CustomHoverEffect {
    associatedtype Body: CustomHoverEffect
    typealias Content = EmptyHoverEffect
    func body(content: Content) -> Body
}

/// What an effect looks like in the end.
struct _HoverLook: OptionSet {
    let rawValue: Int
    static let highlights = _HoverLook(rawValue: 1), lifts = _HoverLook(rawValue: 2)
    /// The default for what it is on.
    static let automatic = _HoverLook(rawValue: 4)
}

@MainActor
private protocol _SystemHoverEffect { var look: _HoverLook { get } }

extension CustomHoverEffect {
    var resolvedLook: _HoverLook {
        if let system = self as? any _SystemHoverEffect { return system.look }
        return Self.self == EmptyHoverEffect.self ? [] : body(content: EmptyHoverEffect()).resolvedLook
    }

    /// Both effects.
    public func hoverEffect(_ effect: some CustomHoverEffect, isEnabled: Bool = true) -> some CustomHoverEffect {
        _FixedHoverEffect(look: isEnabled ? resolvedLook.union(effect.resolvedLook) : resolvedLook)
    }

    public func hoverEffectDisabled(_ isDisabled: Bool = true) -> some CustomHoverEffect {
        _FixedHoverEffect(look: isDisabled ? [] : resolvedLook)
    }
}

/// No effect, which the system's have as their body.
public struct EmptyHoverEffect: CustomHoverEffect {
    nonisolated init() {}
    /// Is no effect itself.
    public func body(content: Content) -> EmptyHoverEffect { self }
}

extension CustomHoverEffect where Body == EmptyHoverEffect {
    public func body(content: Content) -> EmptyHoverEffect { content }
}

struct _FixedHoverEffect: CustomHoverEffect, _SystemHoverEffect {
    typealias Body = EmptyHoverEffect
    let look: _HoverLook
}

public struct AutomaticHoverEffect: CustomHoverEffect, _SystemHoverEffect {
    public typealias Body = EmptyHoverEffect
    nonisolated public init() {}
    var look: _HoverLook { .automatic }
}

/// Shades the view.
public struct HighlightHoverEffect: CustomHoverEffect, _SystemHoverEffect {
    public typealias Body = EmptyHoverEffect
    nonisolated public init() {}
    var look: _HoverLook { .highlights }
}

/// Makes the view a little larger.
public struct LiftHoverEffect: CustomHoverEffect, _SystemHoverEffect {
    public typealias Body = EmptyHoverEffect
    nonisolated public init() {}
    var look: _HoverLook { .lifts }
}

extension CustomHoverEffect where Self == AutomaticHoverEffect {
    nonisolated public static var automatic: AutomaticHoverEffect { AutomaticHoverEffect() }
}
extension CustomHoverEffect where Self == HighlightHoverEffect {
    nonisolated public static var highlight: HighlightHoverEffect { HighlightHoverEffect() }
}
extension CustomHoverEffect where Self == LiftHoverEffect {
    nonisolated public static var lift: LiftHoverEffect { LiftHoverEffect() }
}

public struct HoverEffect: Sendable {
    let look: _HoverLook

    @MainActor public init(_ effect: some CustomHoverEffect) { look = effect.resolvedLook }
    nonisolated private init(look: _HoverLook) { self.look = look }

    public static let automatic = HoverEffect(look: .automatic)
    public static let highlight = HoverEffect(look: .highlights)
    public static let lift = HoverEffect(look: .lifts)
}

private struct HoverEffectEnabledKey: EnvironmentKey { static let defaultValue = true }
private struct DefaultHoverLookKey: EnvironmentKey { static let defaultValue: _HoverLook? = nil }

extension EnvironmentValues {
    public var isHoverEffectEnabled: Bool {
        get { self[HoverEffectEnabledKey.self] }
        set { self[HoverEffectEnabledKey.self] = newValue }
    }

    var defaultHoverLook: _HoverLook? {
        get { self[DefaultHoverLookKey.self] }
        set { self[DefaultHoverLookKey.self] = newValue }
    }
}

/// The system's controls show by themselves that the pointer is on them.
private protocol _ShowsPointer {}
extension Button: _ShowsPointer {}
extension Menu: _ShowsPointer {}
extension Link: _ShowsPointer {}

struct _HoverEffectView<Content: View>: View {
    nonisolated(unsafe) let content: Content
    let look: _HoverLook
    @State private var isHovering = false
    @Environment(\.isHoverEffectEnabled) private var isEnabled
    @Environment(\.defaultHoverLook) private var defaultLook

    nonisolated init(content: Content, look: _HoverLook) {
        (self.content, self.look) = (content, look)
        _isHovering = State(initialValue: false)
        _isEnabled = Environment(\.isHoverEffectEnabled)
        _defaultLook = Environment(\.defaultHoverLook)
    }

    var body: some View {
        let own = look.contains(.automatic) ? defaultLook ?? (content is any _ShowsPointer ? [] : .highlights) : look
        let shown = isEnabled && isHovering ? own : []
        content
            .background { if shown.contains(.highlights) { RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.08)) } }
            .scaleEffect(shown.contains(.lifts) ? 1.05 : 1)
            .animation(.easeOut(duration: 0.15), value: shown.rawValue)
            .onHover { isHovering = $0 }
    }
}

extension View {
    public func hoverEffect(_ effect: some CustomHoverEffect = .automatic, isEnabled: Bool = true) -> some View {
        _HoverEffectView(content: self, look: isEnabled ? effect.resolvedLook : [])
    }

    @_disfavoredOverload
    nonisolated public func hoverEffect(_ effect: HoverEffect = .automatic, isEnabled: Bool = true) -> some View {
        _HoverEffectView(content: self, look: isEnabled ? effect.look : [])
    }

    /// The effect of the views inside that have the automatic one.
    public func defaultHoverEffect(_ effect: some CustomHoverEffect) -> some View { defaultHoverEffect(HoverEffect(effect)) }

    nonisolated public func defaultHoverEffect(_ effect: HoverEffect?) -> some View {
        environment(\.defaultHoverLook, effect.flatMap { $0.look == .automatic ? nil : $0.look })
    }

    nonisolated public func hoverEffectDisabled(_ disabled: Bool = true) -> some View {
        transformEnvironment(\.isHoverEffectEnabled) { if disabled { $0 = false } }
    }
}
