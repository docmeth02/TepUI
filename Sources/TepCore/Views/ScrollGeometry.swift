// onScrollGeometryChange, from the sizes and positions that hosts report for any view.

import Foundation

private struct ScrollGeometrySinksKey: EnvironmentKey {
    static var defaultValue: [@MainActor (ScrollGeometry) -> Void] { [] }
}

extension EnvironmentValues {
    /// Who wants to know where the next `ScrollView` inside is scrolled to.
    var scrollGeometrySinks: [@MainActor (ScrollGeometry) -> Void] {
        get { self[ScrollGeometrySinksKey.self] }
        set { self[ScrollGeometrySinksKey.self] = newValue }
    }
}

private struct ScrollPhasesKey: EnvironmentKey {
    static var defaultValue: [_ScrollPhases] { [] }
}

extension EnvironmentValues {
    /// Who wants to know what the next `ScrollView` inside is doing.
    var scrollPhases: [_ScrollPhases] {
        get { self[ScrollPhasesKey.self] }
        set { self[ScrollPhasesKey.self] = newValue }
    }
}

/// The place and size of a `ScrollView`, for the views in it. Its host reports them once one asks.
@MainActor
final class _ScrollContainer {
    /// The nearest scroll view, among the coordinate spaces.
    nonisolated static let space = "tepui.scrollView"

    let source = PositionSource()
    let isHorizontal: Bool
    /// Those around the content.
    var margins = EdgeInsets()
    private(set) var isUsed = false
    var onFirstUse: (@MainActor () -> Void)?
    var size: CGSize? {
        didSet {
            source.size = size
            guard size != oldValue else { return }
            source.notifyReaders()
            followers = followers.filter { $0.value.node != nil }
            for follower in followers.values { follower.node?.markDirty() }
        }
    }

    init(isHorizontal: Bool) {
        self.isHorizontal = isHorizontal
        source.onSizeUse = { [weak self] in self?.use() }
    }

    private struct Follower { weak var node: ViewNode? }
    private var followers: [ObjectIdentifier: Follower] = [:]

    /// The size, for a view that is evaluated again when it changes. Nil until the host has reported it.
    func size(for node: ViewNode) -> CGSize? {
        followers[ObjectIdentifier(node)] = Follower(node: node)
        use()
        return size
    }

    /// Takes the size of a page once somebody asks for it.
    var sizeChanged: (@MainActor (CGSize) -> Void)? {
        guard isUsed else { return nil }
        return { [weak self] in self?.size = $0 }
    }

    func use() {
        guard !isUsed else { return }
        isUsed = true
        onFirstUse?()
    }

    /// How much of a view with this frame is hidden before (-1...0) or after (0...1) the visible part.
    nonisolated static func hiddenPart(of frame: CGRect, in size: CGSize, isHorizontal: Bool) -> Double {
        let (start, length, room) = isHorizontal ? (frame.minX, frame.width, size.width) : (frame.minY, frame.height, size.height)
        guard length > 0 else { return 0 }
        if start < 0 { return max(-1, Double(start / length)) }
        return min(1, max(0, Double((start + length - room) / length)))
    }
}

private struct ScrollContainerKey: EnvironmentKey {
    static var defaultValue: _ScrollContainer? { nil }
}

extension EnvironmentValues {
    var scrollContainer: _ScrollContainer? {
        get { self[ScrollContainerKey.self] }
        set { self[ScrollContainerKey.self] = newValue }
    }

    /// For the next scroll view, on hosts that ask where it should stop.
    var scrollSettling: _ScrollSettling? {
        get { self[ScrollSettlingKey.self] }
        set { self[ScrollSettlingKey.self] = newValue }
    }
}

private struct ScrollSettlingKey: EnvironmentKey {
    static var defaultValue: _ScrollSettling? { nil }
}

private struct PageContainerKey: EnvironmentKey {
    static var defaultValue: _ScrollContainer? { nil }
}

extension EnvironmentValues {
    /// The navigation stack, or the detail column of a split view, that a view is in. For `containerRelativeFrame`.
    var pageContainer: _ScrollContainer? {
        get { self[PageContainerKey.self] }
        set { self[PageContainerKey.self] = newValue }
    }

    /// For what is in the stack or column of `node`. Its widget has to report the size once that is used.
    @MainActor mutating func enterPage(of node: ViewNode) -> _ScrollContainer {
        let page = node.scrollContainer ?? _ScrollContainer(isHorizontal: false)
        node.scrollContainer = page
        page.onFirstUse = { [weak node] in node?.markDirty() }
        if pageContainer !== page { pageContainer = page }
        if scrollContainer != nil { scrollContainer = nil }
        return page
    }
}

private struct ScrollVisibilityView<Content: View>: View {
    let content: Content
    let threshold: Double
    let action: @MainActor (Bool) -> Void
    @Environment(\.scrollContainer) private var container

    @MainActor
    private final class Last { var isVisible = false }

    @State private var last = Last()

    var body: some View {
        let container = container, threshold = threshold, last = last, action = action
        container?.use()
        return content.onGeometryChange(for: Bool.self, of: { proxy in
            let frame = proxy.frame(in: .named(_ScrollContainer.space))
            return MainActor.assumeIsolated {
                guard let container, let size = container.size else { return false }
                return 1 - abs(_ScrollContainer.hiddenPart(of: frame, in: size, isHorizontal: container.isHorizontal)) >= max(threshold, 1e-6)
            }
        }) { isVisible in
            guard last.isVisible != isVisible else { return }
            last.isVisible = isVisible
            action(isVisible)
        }
    }
}

public extension View {
    /// Calls `action` as at least `threshold` of this view scrolls into the `ScrollView` around it, and out.
    func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping @MainActor (Bool) -> Void) -> some View {
        ScrollVisibilityView(content: self, threshold: threshold, action: action)
    }
}

/// A `ScrollView` that tells `sinks` about its geometry.
struct _TrackedScrollView<Content: View>: View {
    let scrollView: ScrollView<Content>
    let sinks: [@MainActor (ScrollGeometry) -> Void]

    @MainActor
    private final class Tracker {
        let space = UUID()
        var content: CGRect?
        var container: CGSize?
    }

    @State private var tracker = Tracker()

    var body: some View {
        let tracker = tracker, space = tracker.space
        ScrollView<_GeometryChangeModifierView<Content, CGRect>>(scrollView.axes, showsIndicators: scrollView.showsIndicators) {
            _GeometryChangeModifierView(content: scrollView.content, transform: { $0.frame(in: .named(space)) }) { _, frame in
                tracker.content = frame
                report()
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
            tracker.container = size
            report()
        }
        .coordinateSpace(name: space)
    }

    private func report() {
        guard let content = tracker.content, let container = tracker.container else { return }
        let geometry = ScrollGeometry(
            contentOffset: CGPoint(x: -content.minX, y: -content.minY), contentSize: content.size, containerSize: container
        )
        for sink in sinks { sink(geometry) }
    }
}

/// What a scroll view is doing.
public enum ScrollPhase: String, Hashable, Sendable, CustomDebugStringConvertible {
    case idle, tracking, interacting, decelerating, animating

    public var isScrolling: Bool { self != .idle }
    public var debugDescription: String { rawValue }
}

public struct ScrollPhaseChangeContext {
    public let geometry: ScrollGeometry
    /// In points per second. Nil when the scroll view stands still.
    public let velocity: CGVector?
}

@MainActor
final class _ScrollPhases {
    /// Of a scroll view's node, among the `stateBackings`.
    final class Observers {
        let all: [_ScrollPhases]
        init(_ all: [_ScrollPhases]) { self.all = all }
    }

    fileprivate var geometry: ScrollGeometry?
    fileprivate var time = Date.distantPast
    fileprivate var phase = ScrollPhase.idle
    fileprivate var stop: Task<Void, Never>?
    /// The app scrolls. Forgotten if nothing moves until `limit`; once it moves, as it stands still.
    fileprivate var own: (isAnimated: Bool, limit: Date)?

    /// Hosts don't tell who scrolls, so what moves next is taken for this.
    func willScroll(isAnimated: Bool) {
        own = (isAnimated, Date().addingTimeInterval(1))
    }

    deinit { stop?.cancel() }
}

private struct ScrollPhaseChangeView<Content: View>: View {
    let content: Content
    let action: @MainActor (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void

    @State private var last = _ScrollPhases()

    var body: some View {
        let last = last, action = action
        content.transformEnvironment(\.scrollPhases) { $0.append(last) }
            .transformEnvironment(\.scrollGeometrySinks) { sinks in
            sinks.append { geometry in
                let old = last.geometry, now = Date(), seconds = now.timeIntervalSince(last.time)
                last.geometry = geometry
                last.time = now
                // A size that changes can move the content too, but nobody scrolls then.
                guard let old, old.contentOffset != geometry.contentOffset, old.contentSize == geometry.contentSize,
                      old.containerSize == geometry.containerSize else { return }
                if let own = last.own { last.own = own.limit < now ? nil : (own.isAnimated, .distantFuture) }
                // A scrollTo without an animation has no phase.
                if last.phase == .idle, last.own?.isAnimated != false {
                    last.phase = last.own == nil ? .interacting : .animating
                    let isRecent = seconds > 0 && seconds < 0.1
                    let velocity = isRecent ? CGVector(
                        dx: (geometry.contentOffset.x - old.contentOffset.x) / seconds,
                        dy: (geometry.contentOffset.y - old.contentOffset.y) / seconds
                    ) : nil
                    action(.idle, last.phase, ScrollPhaseChangeContext(geometry: geometry, velocity: velocity))
                }
                last.stop?.cancel()
                last.stop = Task { @MainActor [weak waiting = last] in
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled, let last = waiting else { return }
                    if last.own?.limit == .distantFuture { last.own = nil }
                    guard last.phase != .idle, let geometry = last.geometry else { return }
                    let phase = last.phase
                    last.phase = .idle
                    action(phase, .idle, ScrollPhaseChangeContext(geometry: geometry, velocity: nil))
                }
            }
        }
    }
}

public extension View {
    /// Calls `action` as the first `ScrollView` in this view begins to scroll, and once it stands still.
    /// The phase is `.animating` for a `scrollTo` with an animation, and `.interacting` for everything a person does:
    /// hosts don't tell a finger from the way it goes on by itself. A `scrollTo` without an animation has none.
    func onScrollPhaseChange(_ action: @escaping @MainActor (_ oldPhase: ScrollPhase, _ newPhase: ScrollPhase) -> Void) -> some View {
        onScrollPhaseChange { old, new, _ in action(old, new) }
    }

    func onScrollPhaseChange(
        _ action: @escaping @MainActor (_ oldPhase: ScrollPhase, _ newPhase: ScrollPhase, _ context: ScrollPhaseChangeContext) -> Void
    ) -> some View {
        ScrollPhaseChangeView(content: self, action: action)
    }
}

@MainActor
private final class _LastValue<Value> { var value: Value? }

private struct ScrollGeometryChangeView<Content: View, Value: Equatable>: View {
    let content: Content
    let transform: (ScrollGeometry) -> Value
    let action: @MainActor (Value, Value) -> Void

    @State private var last = _LastValue<Value>()

    var body: some View {
        let last = last, transform = transform, action = action
        content.transformEnvironment(\.scrollGeometrySinks) { sinks in
            sinks.append { geometry in
                let value = transform(geometry), old = last.value
                guard old != value else { return }
                last.value = value
                action(old ?? value, value)
            }
        }
    }
}

public extension View {
    /// Follows the first `ScrollView` in this view. A `List` doesn't tell where it is scrolled to.
    func onScrollGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (ScrollGeometry) -> T,
        action: @escaping @MainActor (_ oldValue: T, _ newValue: T) -> Void
    ) -> some View {
        ScrollGeometryChangeView(content: self, transform: transform, action: action)
    }
}
