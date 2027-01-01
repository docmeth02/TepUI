// The looks of bars, sheets, lists and buttons, and what a row allows.

import Foundation

/// Which edits a row of a `ForEach` allows: its content says so, its buttons show it.
@MainActor
final class _RowEditing: ObservableObject {
    @Published var isDeleteDisabled = false
    @Published var isMoveDisabled = false
}

private struct RowEditingKey: EnvironmentKey {
    static var defaultValue: _RowEditing? { nil }
}

extension EnvironmentValues {
    var rowEditing: _RowEditing? {
        get { self[RowEditingKey.self] }
        set { self[RowEditingKey.self] = newValue }
    }
}

private struct RowEditingView<Content: View>: View {
    let content: Content
    let part: ReferenceWritableKeyPath<_RowEditing, Bool>
    let isDisabled: Bool
    @Environment(\.rowEditing) private var row

    var body: some View {
        if let row, row[keyPath: part] != isDisabled { row[keyPath: part] = isDisabled }
        return content
    }
}

/// What a `ForEach` that is being edited makes of an item, with the buttons at the end of its first row.
struct _RowsBeingEdited<Content: View>: View {
    let content: Content
    let buttons: _RowEditButtons
    let movable: _MovableRow?
    @ObservedObject var editing: _RowEditing

    var body: some View {
        if holdsSeveral {
            Group(sections: content) { sections in
                ForEach(sections) { section in
                    let isFirst = section.id == sections.first?.id
                    if section.isOnlyRows {
                        rows(section.content, isFirst)
                    } else {
                        Section { rows(section.content, isFirst) } header: { section.header } footer: { section.footer }
                    }
                }
            }
        } else {
            row(content)
        }
    }

    private var holdsSeveral: Bool {
        var result = false
        _SubviewOwner.asking(forSections: true) { result = _SubviewOwner.holdsSeveral(content) }
        return result
    }

    @ViewBuilder
    private func rows(_ rows: SubviewsCollection, _ hasButtons: Bool) -> some View {
        if hasButtons, let first = rows.first {
            row(first)
            ForEach(rows.dropFirst(), id: \.rowID) { $0 }
        } else {
            ForEach(rows, id: \.rowID) { $0 }
        }
    }

    private func row(_ content: some View) -> some View {
        // The item is moved by its first row. That others are dropped on it doesn't depend on whether it can be moved.
        let payload = editing.isMoveDisabled ? nil : movable?.payload
        return _ModifierView(content: HStack(spacing: 8) {
            content
            Spacer()
            buttons
        }) {
            $0.movableRow = movable
            $0.dragPayload = payload
        }
    }
}

/// The buttons at the end of a row that is being edited.
struct _RowEditButtons: View {
    @ObservedObject var row: _RowEditing
    let index: Int
    let count: Int
    let onDelete: (@MainActor (IndexSet) -> Void)?
    let onMove: (@MainActor (IndexSet, Int) -> Void)?

    var body: some View {
        #if os(Windows)
        if let onMove, !row.isMoveDisabled {
            Button("↑") { move(onMove, to: index - 1) }.disabled(index == 0)
            Button("↓") { move(onMove, to: index + 2) }.disabled(index + 1 >= count)
        }
        if let onDelete, !row.isDeleteDisabled {
            Button("Delete", role: .destructive) { onDelete(IndexSet(integer: index)) }
        }
        #else
        if let onDelete, !row.isDeleteDisabled {
            Button("Delete", systemImage: "trash", role: .destructive) { onDelete(IndexSet(integer: index)) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        if let onMove, !row.isMoveDisabled {
            _RowHandle(content: Menu("Move", systemImage: "equal") {
                Button("Move Up") { move(onMove, to: index - 1) }.disabled(index == 0)
                Button("Move Down") { move(onMove, to: index + 2) }.disabled(index + 1 >= count)
            }.labelStyle(.iconOnly).menuIndicator(.hidden).buttonStyle(.borderless).tint(.secondary))
        }
        #endif
    }

    /// In front of the row that is at `place` now.
    private func move(_ onMove: @MainActor (IndexSet, Int) -> Void, to place: Int) {
        if (0...count).contains(place) { onMove(IndexSet(integer: index), place) }
    }
}

/// What drags the row that it is in at once, where others are dragged after a long press. It is a menu too,
/// for keyboards and screen readers.
private struct _RowHandle<Content: View>: _BuiltinView {
    typealias Body = Never
    var body: Never { fatalError() }
    let content: Content

    func _reconcile(into node: ViewNode, reconciler: Reconciler, environment: EnvironmentValues, modifiers: ModifierContext) {
        var props = WidgetProperties()
        modifiers.applying(to: &props, environment: environment)
        props.gestureKind = "rowHandle"
        _ = reconciler.upsertWidget(on: node, descriptor: WidgetDescriptor(kind: .group, properties: props))
        let id = node.identity.appending(.slot(0))
        reconciler.attachChildren([reconciler.reconcile(
            view: content, existing: node.childrenByIdentity[id], identity: id,
            environment: environment, modifiers: ModifierContext(), parent: node
        )], to: node)
    }
}

public extension View {
    func deleteDisabled(_ isDisabled: Bool) -> some View {
        RowEditingView(content: self, part: \.isDeleteDisabled, isDisabled: isDisabled)
    }

    func moveDisabled(_ isDisabled: Bool) -> some View {
        RowEditingView(
            content: _ModifierView(content: self) { if isDisabled, $0.movableRow != nil { $0.dragPayload = nil } },
            part: \.isMoveDisabled, isDisabled: isDisabled
        )
    }

    /// The row can't be selected.
    nonisolated func selectionDisabled(_ isDisabled: Bool = true) -> _ModifierView<Self> {
        _ModifierView(content: self) { if isDisabled { $0.listRowIndex = nil } }
    }

    /// Moves the focus to `value` when the view appears, unless something in it has the focus.
    func defaultFocus<Value: Hashable>(
        _ binding: FocusState<Value>.Binding, _ value: Value, priority: DefaultFocusEvaluationPriority = .automatic
    ) -> some View {
        let content = self, binding = binding, value = value
        return _DeferredView { content.focusOnAppear(binding, value) }
    }

    private func focusOnAppear<Value: Hashable>(_ binding: FocusState<Value>.Binding, _ value: Value) -> some View {
        onAppear {
            let now = binding.wrappedValue
            let mirror = Mirror(reflecting: now)
            if now as? Bool == false || (mirror.displayStyle == .optional && mirror.children.isEmpty) { binding.wrappedValue = value }
        }
    }

    nonisolated func buttonBorderShape(_ shape: ButtonBorderShape) -> some View {
        return transformEnvironment(\.inheritedStyles.buttonBorderShape) { $0 = shape == .automatic ? nil : shape.name }
    }

    /// Whether a list, form or text editor has a background of its own.
    nonisolated func scrollContentBackground(_ visibility: Visibility) -> _ModifierView<Self> {
        _ModifierView(content: self) { $0.hidesScrollBackground = visibility == .hidden }
    }

    /// Colors the navigation bar. Of a gradient, its main color shows. With a material the bar looks as the platform has
    /// it, which is also what lets content through there, if anything does.
    nonisolated func toolbarBackground<S: ShapeStyle>(_ style: S, for bars: ToolbarPlacement...) -> _ModifierView<Self> {
        let color = style is Material ? nil : style._resolvedColorValue
        if color == nil, !(style is Material) { _hasNoEffectYet() }
        return _ModifierView(content: self) { $0.barBackground = color }
    }

    /// Bars have a background only if a color is set, so only hiding that has an effect.
    nonisolated func toolbarBackground(_ visibility: Visibility, for bars: ToolbarPlacement...) -> _ModifierView<Self> {
        _ModifierView(content: self) { if visibility == .hidden { $0.barBackground = nil } }
    }

    nonisolated func navigationSubtitle<S: StringProtocol>(_ subtitle: S) -> _ModifierView<Self> {
        let text = String(subtitle)
        return _ModifierView(content: self) { $0.navigationSubtitle = text }
    }

    nonisolated func navigationSubtitle(_ subtitle: Text) -> _ModifierView<Self> { navigationSubtitle(subtitle.content) }

    /// Colors the sheet this view is in.
    nonisolated func presentationBackground<S: ShapeStyle>(_ style: S) -> _ModifierView<Self> {
        return _ModifierView(content: self) { $0.sheetBackground = style._resolvedColorValue }
    }

    nonisolated func presentationCornerRadius(_ radius: CGFloat?) -> _ModifierView<Self> {
        return _ModifierView(content: self) { $0.sheetCornerRadius = radius.map(Double.init) }
    }

    /// Turns the view in space. Around one axis exactly; around several, one after the other.
    nonisolated func rotation3DEffect(
        _ angle: Angle,
        axis: (x: CGFloat, y: CGFloat, z: CGFloat),
        anchor: UnitPoint = .center,
        anchorZ: CGFloat = 0,
        perspective: CGFloat = 1
    ) -> _ModifierView<Self> {
        let length = (axis.x * axis.x + axis.y * axis.y + axis.z * axis.z).squareRoot()
        let degrees = length == 0 ? 0 : angle.degrees / Double(length)
        let x = degrees * Double(axis.x), y = degrees * Double(axis.y), z = degrees * Double(axis.z)
        return _ModifierView(content: self) {
            $0.rotationX = x
            $0.rotationY = y
            if z != 0 { $0.rotationDegrees = z }
            $0.transformAnchor = anchor
        }
    }
}
