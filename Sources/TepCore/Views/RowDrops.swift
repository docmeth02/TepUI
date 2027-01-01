// Dropping between the rows of a `ForEach`, on the rows of a table and on buttons, and moving a window by a view in it.

import Foundation
#if (os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

// MARK: Between rows

/// What `onInsert` and `dropDestination` of a `ForEach` do.
@MainActor
final class _RowInsert: Equatable {
    var perform: (Int, _Dropped, @escaping @MainActor () -> Void) -> Bool = { _, _, _ in false }

    nonisolated init() {}
    nonisolated static func == (a: _RowInsert, b: _RowInsert) -> Bool { a === b }
}

/// A row that takes drops: before or after itself, or, in a table, on itself.
public final class _RowDrop: Hashable, @unchecked Sendable {
    @MainActor var insert: _RowInsert?
    @MainActor var index = 0
    @MainActor var size = CGSize.zero
    /// What the row itself takes comes first.
    @MainActor var own: _DropActions?
    @MainActor private let state = _DropState()

    @MainActor init() {}

    /// Whether what is dropped goes beside the row, and not on it: hosts can show the place.
    @MainActor public var isBetween: Bool { insert != nil && own == nil }

    public static func == (a: _RowDrop, b: _RowDrop) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    @MainActor
    func receive(_ texts: [String], at location: CGPoint) -> Bool {
        let own = own, insert = insert
        let place = location.y > size.height / 2 && size.height > 0 ? index + 1 : index
        state.actions = _DropActions { dropped, session, finished in
            if let own, own.perform(dropped, session, finished) { return true }
            return insert?.perform(place, dropped, finished) ?? false
        }
        return state.receive(texts, at: location)
    }
}

/// The rows of one `ForEach`.
@MainActor
final class _RowDrops {
    private var rows: [AnyHashable: _RowDrop] = [:]

    func row(for id: AnyHashable, at index: Int, _ insert: _RowInsert) -> _RowDrop {
        let row = rows[id] ?? _RowDrop()
        rows[id] = row
        (row.index, row.insert) = (index, insert)
        return row
    }

    func keep(_ ids: Set<AnyHashable>) {
        if rows.count > ids.count { rows = rows.filter { ids.contains($0.key) } }
    }
}

/// What is dropped on a view that holds a `ForEach` without rows: that has nothing of its own to drop on.
@MainActor
final class _EmptyDrops {
    typealias Taker = @MainActor ([String], CGPoint) -> Bool
    private static let slot = 121, takerSlot = 122
    private final class Entry {
        weak var holder: ViewNode?
        var take: Taker
        init(_ holder: ViewNode?, _ take: @escaping Taker) { (self.holder, self.take) = (holder, take) }
    }
    private struct Weak { weak var entry: Entry? }
    private var entries: [Weak] = []

    static func on(_ node: ViewNode) -> _EmptyDrops? {
        guard let drops = node.stateBackings[slot] as? _EmptyDrops else { return nil }
        drops.entries.removeAll { $0.entry == nil }
        return drops.entries.isEmpty ? nil : drops
    }

    func receive(_ items: [String], at point: CGPoint) -> Bool {
        entries.contains { $0.entry?.take(items, point) ?? false }
    }

    /// `take` is nil once the `ForEach` of the node has rows, or takes nothing.
    @inline(never)
    static func set(_ take: Taker?, for node: ViewNode, on table: ViewNode? = nil) {
        let old = node.stateBackings[takerSlot] as? Entry
        guard let take else {
            if let old {
                node.stateBackings[takerSlot] = nil
                if old.holder !== node { old.holder?.markDirty() }
            }
            return
        }
        if let old, old.holder != nil { return old.take = take }
        var holder = table
        if table == nil {
            for view in sequence(first: node, next: \.parent).dropFirst() where view.widgetHandle != nil {
                // A stack without views has no size, but there can be a frame around it.
                guard holder == nil || view.lastDescriptor?.kind == .group else { break }
                holder = view
            }
        }
        let entry = Entry(holder, take)
        node.stateBackings[takerSlot] = entry
        guard let holder else { return }
        let drops = holder.stateBackings[slot] as? _EmptyDrops ?? _EmptyDrops()
        holder.stateBackings[slot] = drops
        drops.entries.append(Weak(entry: entry))
        if table == nil { holder.markDirty() }
    }
}

private struct _RowInsertKey: EnvironmentKey { static var defaultValue: _RowInsert? { nil } }

extension EnvironmentValues {
    /// For the `ForEach` in it.
    var rowInsert: _RowInsert? {
        get { self[_RowInsertKey.self] }
        set { self[_RowInsertKey.self] = newValue }
    }
}

/// A `ForEach` that things can be dropped into.
public struct _InsertingRows<Content: DynamicViewContent>: View, DynamicViewContent {
    let content: Content
    let perform: @MainActor (Int, _Dropped, @escaping @MainActor () -> Void) -> Bool
    @State private var insert = _RowInsert()

    init(content: Content, perform: @escaping @MainActor (Int, _Dropped, @escaping @MainActor () -> Void) -> Bool) {
        self.content = content
        self.perform = perform
    }

    public var data: Content.Data { content.data }

    public var body: some View {
        insert.perform = perform
        return content.transformEnvironment(\.rowInsert) { [insert] in $0 = insert }
    }
}

extension _InsertingRows: TableRowContent where Content: TableRowContent {
    public var _tableRows: [_TableRowEntry<Content.TableRowValue>] {
        let insert = _RowInsert()
        insert.perform = perform
        return content._tableRows.enumerated().map { index, row in
            var row = row
            row.extras.insert = (index, insert)
            return row
        }
    }

    public var _firstDrop: _FirstTableDrop? {
        let insert = _RowInsert()
        insert.perform = perform
        return _FirstTableDrop(insert: insert)
    }
}

extension DynamicViewContent {
    /// What is dropped between the rows, and at which place. While there are none, on the view that the `ForEach` is in.
    public func onInsert(
        of supportedContentTypes: [UTType], perform action: @escaping (Int, [NSItemProvider]) -> Void
    ) -> _InsertingRows<Self> {
        _InsertingRows(content: self) { place, dropped, finished in
            let providers = dropped.providers(of: supportedContentTypes).filter { provider in
                supportedContentTypes.contains { provider.hasItemConformingToTypeIdentifier($0.identifier) }
            }
            guard !providers.isEmpty else { return false }
            action(place, providers)
            finished()
            return true
        }
    }

    @_disfavoredOverload
    public func onInsert(
        of acceptedTypeIdentifiers: [String], perform action: @escaping (Int, [NSItemProvider]) -> Void
    ) -> _InsertingRows<Self> {
        onInsert(of: acceptedTypeIdentifiers.compactMap { UTType($0) }, perform: action)
    }

    /// Takes items of this type that are dropped between the rows, and tells at which place. While there
    /// are none, on the view that the `ForEach` is in.
    public func dropDestination<T: Transferable>(
        for payloadType: T.Type = T.self, action: @escaping ([T], Int) -> Void
    ) -> _InsertingRows<Self> {
        _InsertingRows(content: self) { place, dropped, finished in dropped.give(T.self, finished) { action($0, place) } }
    }
}

extension DynamicViewContent where Self: TableRowContent {
    /// Takes items of this type that are dropped between the rows of a table.
    public func dropDestination<T: Transferable>(
        for payloadType: T.Type = T.self, action: @escaping (Int, [T]) -> Void
    ) -> _InsertingRows<Self> {
        _InsertingRows(content: self) { place, dropped, finished in dropped.give(T.self, finished) { action(place, $0) } }
    }
}

extension _Dropped {
    /// The items, at once or when they are read. False if there are none of the type.
    @MainActor
    func give<T: Transferable>(_ type: T.Type, _ finished: @escaping @MainActor () -> Void, to action: @escaping @MainActor ([T]) -> Void) -> Bool {
        if let items = ready(T.self) {
            guard !items.isEmpty else { return false }
            action(items)
            Task { finished() }
            return true
        }
        Task {
            let items = await read(T.self)
            if !items.isEmpty { action(items) }
            finished()
        }
        return true
    }
}

// MARK: Rows of tables

/// What the modifiers of a `TableRow` say.
struct _TableRowExtras {
    var item: (@MainActor () -> Any?)?
    /// Puts the menu around a cell.
    var menu: (@MainActor (AnyView) -> AnyView)?
    var drop: _DropActions?
    var insert: (index: Int, insert: _RowInsert)?
    var isSelectionDisabled = false
    var hover: (@MainActor (Bool) -> Void)?

    @MainActor
    func apply(to modifiers: inout ModifierContext, node: ViewNode, environment: EnvironmentValues) {
        if let item {
            let source = node.stateBackings[110] as? _DragSource ?? _DragSource()
            node.stateBackings[110] = source
            source.item = item
            source.dragContext = environment.dragContext
            modifiers.dragPayload = source.token()
        }
        guard drop != nil || insert != nil else { return }
        let row = node.stateBackings[111] as? _RowDrop ?? _RowDrop()
        node.stateBackings[111] = row
        (row.own, row.insert, row.index) = (drop, insert?.insert, insert?.index ?? 0)
        modifiers.rowDrop = row
    }
}

/// Whether the pointer is over a row. The cells tell, one by one.
@MainActor
final class _TableRowHover {
    var action: (@MainActor (Bool) -> Void)?
    private var cells = 0

    func tell(_ isOver: Bool) {
        let was = cells > 0
        cells = max(0, cells + (isOver ? 1 : -1))
        if was != (cells > 0) { action?(cells > 0) }
    }
}

/// Rows with something said of all of them.
public struct _ModifiedTableRows<Content: TableRowContent>: View, TableRowContent {
    nonisolated(unsafe) let content: Content
    let change: @MainActor (inout _TableRowExtras) -> Void

    /// It is a view only so that `ForEach` can hold it.
    public var body: some View { EmptyView() }
    public var _tableRows: [_TableRowEntry<Content.TableRowValue>] {
        content._tableRows.map { row in
            var row = row
            change(&row.extras)
            return row
        }
    }
    public var _firstDrop: _FirstTableDrop? { content._firstDrop }
}

extension TableRowContent {
    /// The row can't be chosen by a click or a key. What the app itself selects stays selected.
    public func selectionDisabled(_ isDisabled: Bool = true) -> _ModifiedTableRows<Self> {
        _ModifiedTableRows(content: self) { $0.isSelectionDisabled = $0.isSelectionDisabled || isDisabled }
    }

    public func onHover(perform action: @escaping (Bool) -> Void) -> _ModifiedTableRows<Self> {
        nonisolated(unsafe) let action = action
        return _ModifiedTableRows(content: self) { $0.hover = { action($0) } }
    }

    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> _ModifiedTableRows<Self> {
        nonisolated(unsafe) let menu = menuItems()
        return _ModifiedTableRows(content: self) { $0.menu = { cell in AnyView(cell.contextMenu { menu }) } }
    }

    public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> _ModifiedTableRows<Self> {
        nonisolated(unsafe) let menu = menuItems(), preview = preview()
        return _ModifiedTableRows(content: self) { $0.menu = { cell in AnyView(cell.contextMenu { menu } preview: { preview }) } }
    }

    /// The row can be dragged as the item.
    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> _ModifiedTableRows<Self> {
        nonisolated(unsafe) let payload = payload
        return _ModifiedTableRows(content: self) { $0.item = { payload() } }
    }

    public func itemProvider(_ action: (() -> NSItemProvider?)?) -> _ModifiedTableRows<Self> {
        nonisolated(unsafe) let action = action
        return _ModifiedTableRows(content: self) { if let action { $0.item = { action() } } }
    }

    /// Takes items of this type that are dropped on the row.
    public func dropDestination<T: Transferable>(
        for payloadType: T.Type = T.self, action: @escaping (_ items: [T]) -> Void
    ) -> _ModifiedTableRows<Self> {
        nonisolated(unsafe) let action = action
        return _ModifiedTableRows(content: self) {
            $0.drop = _DropActions { dropped, _, finished in dropped.give(T.self, finished) { action($0) } }
        }
    }
}

// MARK: Spring loading

/// Presses a button, opens a group or shows a tab when something has been held over it for a while.
@MainActor
final class _SpringLoading {
    static let delay = 0.7
    var action: (@MainActor () -> Void)?
    private var waiting: Task<Void, Never>?

    deinit { waiting?.cancel() }

    func hover(_ isOver: Bool) {
        waiting?.cancel()
        waiting = nil
        _DragCenter.isRefused = isOver // it isn't for the button
        guard isOver else { return }
        waiting = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.delay * 1_000_000_000))
            if !Task.isCancelled { self?.action?() }
        }
    }
}

extension EnvironmentValues {
    /// What a view needs so that it does its action when something is held over it, if it should.
    @MainActor @inline(never)
    func springLoading(
        on node: ViewNode, _ props: inout WidgetProperties, _ action: (@MainActor () -> Void)?
    ) -> (heldOver: @MainActor (Bool) -> Void, dropped: @MainActor ([String]) -> Bool)? {
        let old = node.stateBackings[112] as? _SpringLoading
        guard springLoadingBehavior == .enabled, let action else {
            // As a group that has just opened: what is in it can be dropped on.
            if old?.action != nil { old?.hover(false) }
            old?.action = nil
            return nil
        }
        let spring = old ?? _SpringLoading()
        node.stateBackings[112] = spring
        spring.action = action
        props.acceptsDrop = true
        return ({ spring.hover($0) }, { _ in
            _DragCenter.current?.operation = .cancel
            return false
        })
    }
}

// MARK: Windows

/// How the running backend lets the person move the window with the drag that is going on. Nil if windows can't be moved.
@MainActor
public enum _WindowDragging {
    public static var begin: (() -> Void)?
}

/// Moves the window by the view. Only where windows can be moved by their app: on Linux and Windows.
public struct WindowDragGesture: Gesture {
    public typealias Body = Never
    public struct Value: Equatable {}

    nonisolated public init() {}
}

extension WindowDragGesture: _Recognizer {
    /// As far as the mouse goes before it is no click.
    private static let least = 4.0
    var leaves: [_GestureLeaf] { [_GestureLeaf(kind: .drag, amount: Self.least, movesWindow: true)] }

    func update(_ input: _GestureInput, _ memory: _GestureMemory) -> _GesturePhase<Value>? {
        switch input.kind {
        case .down, .move:
            let isNew = input.kind == .down || memory.state == .idle
            if isNew { (memory.state, memory.count) = (.undecided, 0) }
            guard memory.count == 0, input.distance >= Self.least else { return isNew ? .possible : nil }
            memory.count = 1
            _WindowDragging.begin?()
            return .changed(Value())
        case .up, .cancel:
            let hadBegun = memory.state == .undecided && memory.count == 1
            memory.state = .idle
            // The window system takes the mouse, which ends the gesture for the app.
            return hadBegun ? .ended(Value()) : .failed
        default: return nil
        }
    }
}
