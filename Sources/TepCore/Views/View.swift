@_exported import Foundation
#if os(Linux) && canImport(FoundationNetworking)
@_exported import FoundationNetworking
#endif
#if (os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(CoreGraphics)
@_exported import CoreGraphics
#elseif !(os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS))
@_exported import TepCoreGraphics
#endif
#if canImport(Observation)
@_exported import Observation
#endif

// Core SwiftUI-compatible `View` protocol, `@ViewBuilder`, structural combinators,
// and `ForEach` keyed collection view.

@MainActor @preconcurrency
public protocol View {
    associatedtype Body: View
    @ViewBuilder var body: Self.Body { get }
}

/// Internal protocol conformed to by primitive, container, and structural views
/// handled directly by `Reconciler`.
@MainActor
protocol _BuiltinView: View {
    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    )
}

extension Never: View {
    public var body: Never {
        fatalError("Never.body should never be evaluated")
    }
}

extension Optional: View, _BuiltinView where Wrapped: View {
    public var body: OptionalView<Wrapped> {
        OptionalView(self)
    }

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        if let wrapped = self {
            let childIdentity = node.identity.appending(.branch(true))
            let existing = node.childrenByIdentity[childIdentity]
            let childNode = reconciler.reconcile(
                view: wrapped,
                existing: existing,
                identity: childIdentity,
                environment: environment,
                modifiers: modifiers,
                parent: node,
                storedIn: Self.self
            )
            reconciler.replaceChildren(of: node, with: [childNode])
        } else {
            reconciler.replaceChildren(of: node, with: [])
        }
    }
}

// MARK: - @ViewBuilder

@resultBuilder
public enum ViewBuilder {
    public static func buildBlock() -> EmptyView {
        EmptyView()
    }

    public static func buildBlock<Content: View>(_ content: Content) -> Content {
        content
    }

    public static func buildBlock<each Content: View>(_ content: repeat each Content) -> TupleView<repeat each Content> {
        TupleView(repeat each content)
    }

    public static func buildOptional<Content: View>(_ content: Content?) -> OptionalView<Content> {
        OptionalView(content)
    }

    public static func buildEither<TrueContent: View, FalseContent: View>(
        first content: TrueContent
    ) -> ConditionalView<TrueContent, FalseContent> {
        .first(content)
    }

    public static func buildEither<TrueContent: View, FalseContent: View>(
        second content: FalseContent
    ) -> ConditionalView<TrueContent, FalseContent> {
        .second(content)
    }

    public static func buildLimitedAvailability<Content: View>(_ content: Content) -> Content {
        content
    }
}

// MARK: - Structural Views

public struct EmptyView: _BuiltinView {
    public typealias Body = Never
    public var body: Never { fatalError() }

    nonisolated public init() {}

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        reconciler.replaceChildren(of: node, with: [])
    }
}

/// The views that were listed in a view builder.
@MainActor
protocol _ListedViews {
    var listedViews: [AnyView] { get }
}

extension TupleView: _ListedViews {
    var listedViews: [AnyView] {
        var views: [AnyView] = []
        for view in repeat each value { views.append(AnyView(view)) }
        return views
    }
}

public struct TupleView<each Content: View>: _BuiltinView {
    public typealias Body = Never
    public var body: Never { fatalError() }

    /// Shared, not held by value: every view on the way down has several copies of what is in it on
    /// the stack, and a screen would be thousands of bytes in each.
    private final class Storage: @unchecked Sendable {
        let value: (repeat each Content)
        init(_ value: (repeat each Content)) { self.value = value }
    }

    nonisolated(unsafe) private let storage: Storage
    nonisolated public var value: (repeat each Content) { storage.value }

    nonisolated public init(_ value: repeat each Content) {
        storage = Storage((repeat each value))
    }

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        var newChildren: [ViewNode] = []
        var slot = 0
        for childView in repeat each value {
            let childIdentity = node.identity.appending(.slot(slot))
            let existing = node.childrenByIdentity[childIdentity]
            let childNode = reconciler.reconcile(
                view: childView,
                existing: existing,
                identity: childIdentity,
                environment: environment,
                modifiers: modifiers,
                parent: node,
                storedIn: Self.self
            )
            newChildren.append(childNode)
            slot += 1
        }
        reconciler.replaceChildren(of: node, with: newChildren)
    }
}

public struct OptionalView<Content: View>: _BuiltinView {
    public typealias Body = Never
    public var body: Never { fatalError() }

    nonisolated(unsafe) public let content: Content?

    nonisolated public init(_ content: Content?) {
        self.content = content
    }

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        if let content {
            let childIdentity = node.identity.appending(.branch(true))
            let existing = node.childrenByIdentity[childIdentity]
            let childNode = reconciler.reconcile(
                view: content,
                existing: existing,
                identity: childIdentity,
                environment: environment,
                modifiers: modifiers,
                parent: node,
                storedIn: Self.self
            )
            reconciler.replaceChildren(of: node, with: [childNode])
        } else {
            reconciler.replaceChildren(of: node, with: [])
        }
    }
}

public enum ConditionalView<TrueContent: View, FalseContent: View>: _BuiltinView {
    public typealias Body = Never
    public var body: Never { fatalError() }

    case first(TrueContent)
    case second(FalseContent)

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        switch self {
        case .first(let content):
            let childIdentity = node.identity.appending(.branch(true))
            let existing = node.childrenByIdentity[childIdentity]
            let childNode = reconciler.reconcile(
                view: content,
                existing: existing,
                identity: childIdentity,
                environment: environment,
                modifiers: modifiers,
                parent: node,
                storedIn: Self.self
            )
            reconciler.replaceChildren(of: node, with: [childNode])
        case .second(let content):
            let childIdentity = node.identity.appending(.branch(false))
            let existing = node.childrenByIdentity[childIdentity]
            let childNode = reconciler.reconcile(
                view: content,
                existing: existing,
                identity: childIdentity,
                environment: environment,
                modifiers: modifiers,
                parent: node,
                storedIn: Self.self
            )
            reconciler.replaceChildren(of: node, with: [childNode])
        }
    }
}

// MARK: - ForEach (Keyed Identity Reconciliation)

public struct _IndexedBindingElement<Index, ID: Hashable> {
    public let index: Index
    public let id: ID
}

/// What a `ForEach` was last evaluated with.
final class _KeptRows<Rows>: _AnyKeptRows {
    let view: Rows
    let hasUniqueIDs: Bool
    init(_ view: Rows, hasUniqueIDs: Bool) { (self.view, self.hasUniqueIDs) = (view, hasUniqueIDs) }
}

class _AnyKeptRows {
    /// Whether only the `ForEach` itself is another one now, so that rows whose element is the same can stay.
    var isAroundSame = false
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content: View>: _BuiltinView, _ComparedInput {
    public typealias Body = Never
    public var body: Never { fatalError() }

    // Immutable and set only by the (nonisolated, as in SwiftUI) initializers; read only while
    // reconciling on the main actor. Not Sendable, hence nonisolated(unsafe).
    nonisolated(unsafe) public let data: Data
    nonisolated(unsafe) let idProvider: (Data.Element) -> ID
    package let content: @MainActor (Data.Element) -> Content
    /// Where the id is, unless the type of the elements says so.
    nonisolated(unsafe) private var idPath: AnyKeyPath?

    func isSameInput(as other: Self) -> Bool {
        idPath == other.idPath && SameInputs.areSame(content, other.content) && SameInputs.areIdentical(data, other.data)
    }

    /// The rows that have to be made again, among the old ones and the new ones, when nothing else has changed.
    /// Nil if that isn't certain, or if a row shows more than its element.
    private func changedRows(since last: _KeptRows<Self>, on node: ViewNode, environment: EnvironmentValues) -> (old: Range<Int>, new: Range<Int>)? {
        guard last.isAroundSame, last.hasUniqueIDs, environment.listOfRows == nil, !_LazyRows.isWindowed(node),
              idPath == last.view.idPath, SameInputs.areSame(content, last.view.content),
              let old = last.view.data as? [Data.Element], let new = data as? [Data.Element], old.count == node.children.count,
              let part = SameInputs.changedPart(from: old, to: new) else { return nil }
        // An id that another row has as well is for the slow way to sort out.
        let replaced = Set(node.children[part.old].map(\.identity)), ids = new[part.new].map(idProvider)
        guard Set(ids).count == ids.count, ids.allSatisfy({
            let identity = node.identity.appending(.explicit(AnyHashableSendable($0)))
            return node.childrenByIdentity[identity] == nil || replaced.contains(identity)
        }) else { return nil }
        return part
    }

    nonisolated public init(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        @ViewBuilder content: @escaping @MainActor (Data.Element) -> Content
    ) {
        self.data = data
        self.idProvider = { $0[keyPath: id] }
        self.idPath = id
        self.content = content
    }

    nonisolated public init(
        _ data: Data,
        @ViewBuilder content: @escaping @MainActor (Data.Element) -> Content
    ) where Data.Element: Identifiable, Data.Element.ID == ID {
        self.data = data
        self.idProvider = { $0.id }
        self.content = content
    }

    nonisolated public init(
        _ data: Range<Int>,
        @ViewBuilder content: @escaping @MainActor (Int) -> Content
    ) where Data == Range<Int>, ID == Int {
        self.data = data
        self.idProvider = { $0 }
        self.content = content
    }

    nonisolated public init<C: MutableCollection & RandomAccessCollection>(
        _ data: Binding<C>,
        id: KeyPath<C.Element, ID>,
        @ViewBuilder content: @escaping (Binding<C.Element>) -> Content
    ) where Data == [_IndexedBindingElement<C.Index, ID>] {
        let snapshot = data.wrappedValue
        self.data = snapshot.indices.map { idx in
            _IndexedBindingElement(index: idx, id: snapshot[idx][keyPath: id])
        }
        self.idProvider = { $0.id }
        self.content = { entry in
            let itemID = entry.id
            let fallbackIndex = entry.index
            let elementBinding = Binding<C.Element>(
                get: {
                    let current = data.wrappedValue
                    if let matched = current.first(where: { $0[keyPath: id] == itemID }) {
                        return matched
                    }
                    return current[fallbackIndex]
                },
                set: { newValue in
                    var current = data.wrappedValue
                    if let matchedIdx = current.firstIndex(where: { $0[keyPath: id] == itemID }) {
                        current[matchedIdx] = newValue
                    } else if current.indices.contains(fallbackIndex) {
                        current[fallbackIndex] = newValue
                    }
                    data.wrappedValue = current
                }
            )
            return content(elementBinding)
        }
    }

    nonisolated public init<C: MutableCollection & RandomAccessCollection>(
        _ data: Binding<C>,
        @ViewBuilder content: @escaping (Binding<C.Element>) -> Content
    ) where Data == [_IndexedBindingElement<C.Index, ID>], C.Element: Identifiable, C.Element.ID == ID {
        self.init(data, id: \.id, content: content)
    }

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        let last = node.keptRows as? _KeptRows<Self>
        node.keptRows = nil
        let onDelete = environment.listOnDelete
        let onMove = environment.listOnMove
        let hasEditActions = onDelete != nil || onMove != nil
        let movable = movableRows(on: node, environment: environment)
        let drops = environment.rowInsert == nil ? nil : node.stateBackings[110] as? _RowDrops ?? _RowDrops()
        node.stateBackings[110] = drops
        let isEditing: Bool
        if hasEditActions {
            let nodeID = node.nodeID
            let storage = environment.defaultEditModeStorage
            storage.observe(nodeID: nodeID) { [weak node] in
                node?.markDirty()
            }
            isEditing = environment.editMode?.wrappedValue.isEditing == true
            node.reevaluateSelf = { [weak reconciler, weak node] in
                guard let reconciler, let node else { return }
                self._reconcile(
                    into: node,
                    reconciler: reconciler,
                    environment: node.environment,
                    modifiers: modifiers
                )
                reconciler.propagateChildAttachmentUpward(from: node)
            }
        } else {
            isEditing = false
        }

        var childEnv = environment
        childEnv.listOnDelete = nil
        childEnv.listOnMove = nil
        childEnv.reorderCollection = nil // for the items of this one
        childEnv.rowInsert = nil

        let total = data.count
        let built = _LazyRows.builtRows(of: total, in: node, reconciler: reconciler)
        node.revealRow = built.count == total ? nil : { [weak node, data, idProvider] id in
            guard let node, let row = data.firstIndex(where: { AnyHashableSendable(idProvider($0)) == id }) else { return false }
            _LazyRows.reveal(data.distance(from: data.startIndex, to: row), in: node)
            return true
        }
        node.revealAllRows = built.count == total || total > _LazyRows.threshold ? nil : { [weak node] in
            if let node { _LazyRows.reveal(0, in: node) }
        }
        // Rows that can be edited, moved or dropped on, or that aren't all there, depend on more than this.
        let isPlain = !hasEditActions && movable == nil && drops == nil && built.count == total
        let changed = isPlain ? last.flatMap { changedRows(since: $0, on: node, environment: environment) } : nil
        let made = changed?.new ?? built
        var newChildren: [ViewNode] = []
        newChildren.reserveCapacity(made.count)
        let rows = reconciler.tracked(node) {
            data.dropFirst(made.lowerBound).prefix(made.count).map { ($0, idProvider($0), content($0)) }
        }
        var timesSeen: [ID: Int] = [:]
        timesSeen.reserveCapacity(rows.count)
        for (offset, (_, id, rowContent)) in rows.enumerated() {
            let idx = made.lowerBound + offset
            var childIdentity = node.identity.appending(.explicit(AnyHashableSendable(id)))
            // Rows with the same id are an app bug, but each still needs a node of its own.
            if let repeats = timesSeen[id] {
                childIdentity = childIdentity.appending(.slot(repeats))
                timesSeen[id] = repeats + 1
            } else {
                timesSeen[id] = 1
            }
            let existing = node.childrenByIdentity[childIdentity]
            let childNode: ViewNode
            var modifiers = modifiers
            var childEnv = childEnv
            if let index = environment.listOfRows?.index(of: AnyHashable(id)) {
                modifiers.listRowIndex = index
                modifiers.listRowIsSelected = environment.listSelection?.isSelected(AnyHashable(id)) ?? false
                childEnv.listOfRows = nil // what is in the row isn't a row
            }
            if let targets = environment.scrollTargets.forRows {
                modifiers.positionSources = (modifiers.positionSources ?? []) + [targets.source(for: AnyHashableSendable(id))]
                childEnv.scrollTargets.forRows = nil
            }
            if let row = movable?.row(for: AnyHashable(id)) {
                modifiers.movableRow = row
                modifiers.dragPayload = row.payload
            }
            if let insert = environment.rowInsert { modifiers.rowDrop = drops?.row(for: AnyHashable(id), at: idx, insert) }
            let visibility = environment.scrollTargets.visibilityForRows
            if !visibility.isEmpty { childEnv.scrollTargets.visibilityForRows = [] }
            let menu = environment.rowMenu?(AnyHashable(id))
            if menu != nil { childEnv.rowMenu = nil }
            if isEditing && hasEditActions {
                let rowIdx = idx
                let editing = _RowEditing()
                childEnv.rowEditing = editing
                let editableRow = _RowsBeingEdited(
                    content: rowContent,
                    buttons: _RowEditButtons(row: editing, index: rowIdx, count: total, onDelete: onDelete, onMove: onMove),
                    movable: modifiers.movableRow, editing: editing
                )
                (modifiers.movableRow, modifiers.dragPayload) = (nil, nil)
                childNode = reconciler.reconcile(
                    view: editableRow,
                    existing: existing,
                    identity: childIdentity,
                    environment: childEnv,
                    modifiers: modifiers,
                    parent: node
                )
            } else if let menu {
                childNode = reconciler.reconcile(
                    view: menu.around(rowContent),
                    existing: existing,
                    identity: childIdentity,
                    environment: childEnv,
                    modifiers: modifiers,
                    parent: node
                )
            } else if !visibility.isEmpty {
                childNode = reconciler.reconcile(
                    view: _VisibilityTarget(content: rowContent, id: AnyHashableSendable(id), observers: visibility),
                    existing: existing,
                    identity: childIdentity,
                    environment: childEnv,
                    modifiers: modifiers,
                    parent: node
                )
            } else {
                childNode = reconciler.reconcile(
                    view: rowContent,
                    existing: existing,
                    identity: childIdentity,
                    environment: childEnv,
                    modifiers: modifiers,
                    parent: node
                )
            }
            newChildren.append(childNode)
        }
        node.keptRows = isPlain ? _KeptRows(self, hasUniqueIDs: timesSeen.count == rows.count) : nil
        if let changed { return reconciler.replaceChildren(of: node, in: changed.old, with: newChildren) }
        _LazyRows.unmountRows(
            notIn: newChildren,
            of: node,
            ids: { Set(data.map { AnyHashableSendable(idProvider($0)) }) },
            reconciler: reconciler
        )
        movable?.keep(Set(rows.map { AnyHashable($0.1) }))
        newChildren = _LazyRows.addingPlaceholders(to: newChildren, built: built, total: total, in: node, reconciler: reconciler)
        reconciler.replaceChildren(of: node, with: newChildren)
    }
}

// MARK: - AnyView

public struct AnyView: _BuiltinView, _ComparedInput {
    public typealias Body = Never
    public var body: Never { fatalError() }

    private let wrappedTypeID: ObjectIdentifier
    nonisolated(unsafe) private let wrapped: any View
    var content: any View { wrapped }
    private let reconcileBody: @MainActor (ViewNode, Reconciler, EnvironmentValues, ModifierContext) -> ViewNode

    func isSameInput(as other: AnyView) -> Bool { SameInputs.areSame(anything: wrapped, other.wrapped) }

    nonisolated public init<V: View>(_ view: V) {
        self.wrappedTypeID = ObjectIdentifier(V.self)
        self.wrapped = view
        nonisolated(unsafe) let capturedView = view
        self.reconcileBody = { parentNode, reconciler, environment, modifiers in
            let childIdentity = parentNode.identity.appending(.slot(0))
            let existing = parentNode.childrenByIdentity[childIdentity]
            return reconciler.reconcile(
                view: capturedView,
                existing: existing,
                identity: childIdentity,
                environment: environment,
                modifiers: modifiers,
                parent: parentNode
            )
        }
    }

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        let childNode = reconcileBody(node, reconciler, environment, modifiers)
        reconciler.replaceChildren(of: node, with: [childNode])
    }

    var _holdsSeveral: Bool { _SubviewOwner.holdsSeveral(wrapped) }

    func _extractSubviews(into result: inout [Subview], nextID: inout _PlaceCounter, inheritedValues: ContainerValues) {
        // Another type is another view.
        var inner = nextID.inner(.explicit(AnyHashableSendable(wrappedTypeID)))
        _collectSubviews(from: wrapped, into: &result, nextID: &inner, inheritedValues: inheritedValues)
    }
}
