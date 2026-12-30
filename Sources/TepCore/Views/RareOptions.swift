import Foundation

/// What only a few apps say about a sheet or the window, so that the modifiers of all views have no room for it.
struct _RareOptions<Content: View>: _BuiltinView {
    typealias Body = Never
    var body: Never { fatalError() }

    nonisolated(unsafe) let content: Content
    var hidesHandle = false
    var hiddenBars: HiddenBars = []
    var detents: Set<PresentationDetent>?
    var selection: Binding<PresentationDetent>?

    nonisolated init(
        content: Content, hidesHandle: Bool = false, hiddenBars: HiddenBars = [], detents: Set<PresentationDetent>? = nil,
        selection: Binding<PresentationDetent>? = nil
    ) {
        self.content = content
        (self.hidesHandle, self.hiddenBars, self.detents, self.selection) = (hidesHandle, hiddenBars, detents, selection)
    }

    func _reconcile(into node: ViewNode, reconciler: Reconciler, environment: EnvironmentValues, modifiers: ModifierContext) {
        var props = WidgetProperties()
        modifiers.applying(to: &props, environment: environment)
        if hidesHandle { props.hidesSheetHandle = true }
        if !hiddenBars.isEmpty { props.hiddenSystemBars = hiddenBars.rawValue }
        var heights: [Double: PresentationDetent] = [:]
        if let detents, let selection {
            for detent in detents { if let height = detent.resolved(in: environment)?.sheetHeight { heights[height] = detent } }
            props.presentationDetents = Set(detents.compactMap { $0.resolved(in: environment) })
            props.sheetDetent = reconciler.tracked(node) { selection.wrappedValue }.resolved(in: environment)?.sheetHeight
        }
        var changed: (@MainActor (Double) -> Void)?
        if let selection {
            changed = { [heights] height in
                let nearest = heights.min { abs($0.key - height) < abs($1.key - height) }
                if let detent = nearest?.value, selection.wrappedValue != detent { selection.wrappedValue = detent }
            }
        }
        _ = reconciler.upsertWidget(
            on: node, descriptor: WidgetDescriptor(kind: .group, properties: props), doubleChanged: changed)
        let childID = node.identity.appending(.slot(0))
        let childNode = reconciler.reconcile(
            view: content, existing: node.childrenByIdentity[childID], identity: childID, environment: environment,
            modifiers: ModifierContext(), parent: node
        )
        reconciler.attachChildren([childNode], to: node)
    }
}

/// The system's bars, which only a phone or a tablet has.
struct HiddenBars: OptionSet {
    let rawValue: Int
    static let status = HiddenBars(rawValue: 1), navigation = HiddenBars(rawValue: 2)
}

public extension View {
    nonisolated func statusBarHidden(_ hidden: Bool = true) -> some View { hidingBars(.status, hidden) }

    nonisolated func persistentSystemOverlays(_ visibility: Visibility) -> some View { hidingBars(.navigation, visibility == .hidden) }

    private nonisolated func hidingBars(_ bars: HiddenBars, _ isHidden: Bool) -> some View {
        #if os(Linux) || os(Windows)
        self
        #else
        _RareOptions(content: self, hiddenBars: isHidden ? bars : [])
        #endif
    }
}

extension PresentationDetent {
    /// A part of the screen if at most 1, or points.
    var sheetHeight: Double? { screenFraction ?? fixedHeight }
}
