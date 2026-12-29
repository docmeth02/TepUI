#if !canImport(AppKit)

/// AppKit's cursors, for code that sets one in `.onHover`, `.onContinuousHover` or a gesture: the view shows it, as with
/// `.pointerStyle`. Set anywhere else, a cursor has no view to be shown on and does nothing.
@MainActor
public final class NSCursor {
    let style: PointerStyle

    private init(_ style: PointerStyle) { self.style = style }

    public static let arrow = NSCursor(.default)
    public static let iBeam = NSCursor(.horizontalText)
    public static let iBeamCursorForVerticalLayout = NSCursor(.verticalText)
    public static let pointingHand = NSCursor(.link)
    public static let openHand = NSCursor(.grabIdle)
    public static let closedHand = NSCursor(.grabActive)
    public static let crosshair = NSCursor(.rectSelection)
    public static let resizeLeft = NSCursor(.columnResize)
    public static let resizeRight = NSCursor(.columnResize)
    public static let resizeLeftRight = NSCursor(.columnResize)
    public static let resizeUp = NSCursor(.rowResize)
    public static let resizeDown = NSCursor(.rowResize)
    public static let resizeUpDown = NSCursor(.rowResize)
    public static let zoomIn = NSCursor(.zoomIn)
    public static let zoomOut = NSCursor(.zoomOut)

    private struct Pushed {
        let cursor: NSCursor
        weak var node: ViewNode?
    }

    private static var pushed: [Pushed] = []

    public static var current: NSCursor { pushed.last?.cursor ?? arrow }

    public func set() {
        #if os(Windows)
        TepDiagnostics.report("NSCursor has no effect on Windows yet")
        #endif
        Reconciler.pointedNode?.show(style)
    }

    public func push() {
        Self.pushed.append(Pushed(cursor: self, node: Reconciler.pointedNode))
        set()
    }

    public func pop() { Self.pop() }

    /// Takes back the last cursor that this view pushed: the next view can hear of the pointer before this one does.
    public static func pop() {
        pushed.removeAll { $0.node == nil }
        let node = Reconciler.pointedNode
        guard let index = pushed.lastIndex(where: { $0.node === node }) ?? pushed.indices.last else { return }
        let last = pushed.remove(at: index).node
        last?.show(pushed.last { $0.node === last }?.cursor.style)
    }
}

private extension ViewNode {
    func show(_ style: PointerStyle?) {
        guard cursor != style else { return }
        cursor = style
        markDirty()
    }
}
#endif
