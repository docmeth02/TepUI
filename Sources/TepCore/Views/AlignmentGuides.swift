// alignmentGuide, and what a screen reader reads instead of a view.

import Foundation

private struct StackAlignmentKey: EnvironmentKey {
    static var defaultValue: (horizontal: HorizontalAlignment?, vertical: VerticalAlignment?) { (nil, nil) }
}

extension EnvironmentValues {
    /// How the stack around a view aligns it; nil along the stack.
    var stackAlignment: (horizontal: HorizontalAlignment?, vertical: VerticalAlignment?) {
        get { self[StackAlignmentKey.self] }
        set { self[StackAlignmentKey.self] = newValue }
    }
}

/// Builds a view on the main actor, for modifiers that are called elsewhere.
struct _DeferredView<Content: View>: View {
    nonisolated(unsafe) let make: @MainActor () -> Content

    nonisolated init(@ViewBuilder _ make: @escaping @MainActor () -> Content) { self.make = make }

    var body: some View { make() }
}

extension AlignmentGuideView: _SeveralWrapping {
    func around(_ subview: Subview) -> some View { AlignmentGuideView<Subview>(content: subview, horizontal: horizontal, vertical: vertical) }
}

/// Moves a view by what its guide differs from the usual one. The stack keeps the size it has without.
private struct AlignmentGuideView<Content: View>: View {
    let content: Content
    var horizontal: (guide: HorizontalAlignment, value: (ViewDimensions) -> CGFloat)?
    var vertical: (guide: VerticalAlignment, value: (ViewDimensions) -> CGFloat)?
    @Environment(\.stackAlignment) private var stack
    @Environment(\.alignmentTargets) private var targets
    @State private var size: CGSize?

    var body: some View {
        if let horizontal, let targets = targets.horizontal[horizontal.guide] {
            _AlignmentReporter(content: content, targets: targets, isHorizontal: true) { [inner] in horizontal.value($0.with(inner)) }
        } else if let vertical, let targets = targets.vertical[vertical.guide] {
            _AlignmentReporter(content: content, targets: targets, isHorizontal: false) { [inner] in vertical.value($0.with(inner)) }
        } else {
            moved
        }
    }

    /// The guides that the view had before this one.
    private var inner: _ViewGuides? { _ViewGuides.of(content) }

    private var moved: some View {
        var x: CGFloat = 0, y: CGFloat = 0
        if let size {
            let dimensions = ViewDimensions(width: Double(size.width), height: Double(size.height))
            if let horizontal, horizontal.guide == stack.horizontal { x = dimensions[horizontal.guide] - horizontal.value(dimensions.with(inner)) }
            if let vertical, vertical.guide == stack.vertical { y = dimensions[vertical.guide] - vertical.value(dimensions.with(inner)) }
        }
        return content.onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }.offset(x: x, y: y)
    }
}

/// The guides that a view was given, by the outermost modifier and those inside of it.
final class _ViewGuides: @unchecked Sendable {
    private let inner: _ViewGuides?
    private let horizontal: (guide: HorizontalAlignment, value: (ViewDimensions) -> CGFloat)?
    private let vertical: (guide: VerticalAlignment, value: (ViewDimensions) -> CGFloat)?
    private let padding: EdgeInsets?

    init(
        inner: _ViewGuides?, horizontal: (guide: HorizontalAlignment, value: (ViewDimensions) -> CGFloat)? = nil,
        vertical: (guide: VerticalAlignment, value: (ViewDimensions) -> CGFloat)? = nil, padding: EdgeInsets? = nil
    ) {
        (self.inner, self.horizontal, self.vertical, self.padding) = (inner, horizontal, vertical, padding)
    }

    @MainActor
    static func of(_ view: any View) -> _ViewGuides? { (view as? any _GuideCarrying)?.viewGuides }

    private func inside(_ size: ViewDimensions) -> ViewDimensions {
        ViewDimensions(
            width: Double(size.width - (padding?.leading ?? 0) - (padding?.trailing ?? 0)),
            height: Double(size.height - (padding?.top ?? 0) - (padding?.bottom ?? 0)), guides: inner
        )
    }

    func value(of guide: HorizontalAlignment, in size: ViewDimensions) -> CGFloat? {
        if let horizontal, horizontal.guide == guide { return horizontal.value(inside(size)) }
        return inner?.value(of: guide, in: inside(size)).map { $0 + (padding?.leading ?? 0) }
    }

    func value(of guide: VerticalAlignment, in size: ViewDimensions) -> CGFloat? {
        if let vertical, vertical.guide == guide { return vertical.value(inside(size)) }
        return inner?.value(of: guide, in: inside(size)).map { $0 + (padding?.top ?? 0) }
    }
}

extension ViewDimensions {
    fileprivate func with(_ guides: _ViewGuides?) -> ViewDimensions {
        ViewDimensions(width: Double(width), height: Double(height), guides: guides)
    }
}

/// A view that can say which guides it was given without being shown.
@MainActor
private protocol _GuideCarrying { var viewGuides: _ViewGuides? { get } }

extension AlignmentGuideView: _GuideCarrying {
    var viewGuides: _ViewGuides? { _ViewGuides(inner: inner, horizontal: horizontal, vertical: vertical) }
}
extension _DeferredView: _GuideCarrying { fileprivate var viewGuides: _ViewGuides? { _ViewGuides.of(make()) } }
extension AnyView: _GuideCarrying { fileprivate var viewGuides: _ViewGuides? { _ViewGuides.of(content) } }
extension Subview: _GuideCarrying { fileprivate var viewGuides: _ViewGuides? { _ViewGuides.of(wrapped) } }
extension ModifierView: _GuideCarrying {
    fileprivate var viewGuides: _ViewGuides? {
        guard let inner = _ViewGuides.of(content) else { return nil }
        var own = ModifierContext()
        transform(&own)
        // Where a frame puts the view isn't known here.
        guard own.frame == nil else { return nil }
        return own.padding == nil ? inner : _ViewGuides(inner: inner, padding: own.padding)
    }
}

public extension View {
    /// Has an effect directly in a stack, overlay or background that is aligned by `g`, or anywhere inside of a stack
    /// if `g` is an alignment of the app's.
    nonisolated func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View {
        nonisolated(unsafe) let content = self, value = computeValue
        return _DeferredView { AlignmentGuideView(content: content, horizontal: (g, value)) }
    }

    /// Has an effect directly in a stack, overlay or background that is aligned by `g`, or anywhere inside of a stack
    /// if `g` is an alignment of the app's.
    nonisolated func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View {
        nonisolated(unsafe) let content = self, value = computeValue
        return _DeferredView { AlignmentGuideView(content: content, vertical: (g, value)) }
    }

    /// Screen readers read `representation`, which lies unseen behind this view.
    nonisolated func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View {
        nonisolated(unsafe) let representation = representation(), content = self
        // Not 0: hosts leave out what is fully transparent.
        return _DeferredView {
            ZStack(alignment: .center, sizedBy: "last") {
                ZStack { representation }.opacity(0.01)
                content.accessibilityHidden(true)
            }
        }
    }

    /// Screen readers find `children`, which lie unseen in front of this view, as they skip what is behind a view that can
    /// do something. Touches go through them.
    nonisolated func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View {
        nonisolated(unsafe) let children = children(), content = self
        return _DeferredView {
            ZStack(alignment: .center, sizedBy: "first") {
                content
                ZStack { children }.opacity(0.01).allowsHitTesting(false)
            }
        }
    }
}
