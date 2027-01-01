import Foundation

// Virtualized desktop-first `Table` and `TableColumn` views with SwiftUI-compatible syntax,
// single & multi-selection (`Set<ID>`), and column sorting (`KeyPathComparator`).
//
// Only rows inside the active viewport window are reconciled into live native widgets, preventing O(N) widget
// allocation overhead on large datasets (10k+ rows).



/// Which columns of a `Table(…, columnCustomization:)` the user has shown or hidden, keyed by each
/// column's `.customizationID`. Store it in `@State` (or `@SceneStorage`) to keep the choice.
public struct TableColumnCustomization<RowValue>: Equatable, Sendable, Codable {
    /// Whether the columns are shown that people chose for.
    private var shown: [String: Bool] = [:]

    nonisolated public init() {}

    /// The column's visibility as customized; `.automatic` means the column's default.
    public subscript(visibility id: String) -> Visibility {
        get { shown[id].map { $0 ? .visible : .hidden } ?? .automatic }
        set { shown[id] = newValue == .automatic ? nil : newValue == .visible }
    }

    public mutating func resetVisibility() { shown = [:] }
    /// Columns stay in the order that the app gives them.
    public mutating func resetOrder() {}
}

/// What people can do with the columns of a table.
public struct TableColumnCustomizationBehavior: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    nonisolated public init(rawValue: Int) { self.rawValue = rawValue }
    nonisolated public static let reorder = TableColumnCustomizationBehavior(rawValue: 1)
    nonisolated public static let resize = TableColumnCustomizationBehavior(rawValue: 2)
    nonisolated public static let visibility = TableColumnCustomizationBehavior(rawValue: 4)
    nonisolated public static let all: TableColumnCustomizationBehavior = [.reorder, .resize, .visibility]
}

/// A column the user can show or hide (sent to backends for their column menu).
package struct TableColumnState: Hashable, Sendable {
    public let id: String
    public let title: String
    public let isVisible: Bool
}

/// Key paths never change, so they can be shared, which `KeyPath`'s type doesn't say.
private func sendable<Root, Value>(_ keyPath: KeyPath<Root, Value>) -> any KeyPath<Root, Value> & Sendable {
    unsafeBitCast(keyPath, to: (any KeyPath<Root, Value> & Sendable).self)
}

@MainActor
public struct TableColumn<RowValue> {
    public let title: String
    let cellView: @MainActor (RowValue) -> AnyView
    /// For a table whose `sortOrder` is made of these, as in SwiftUI.
    nonisolated(unsafe) var keyPathComparator: KeyPathComparator<RowValue>?
    /// `.customizationID(_:)`: lets `TableColumnCustomization` show or hide the column.
    public var customizationID: String?
    /// `.defaultVisibility(_:)`: shown unless customized otherwise.
    public var defaultVisibility: Visibility = .automatic
    /// `.width(_:)` / `.width(min:ideal:max:)`: the column's width (nil shares the free width).
    public var width: Double?
    public var minWidth: Double?
    public var maxWidth: Double?

    var alignment: TableColumnAlignment = .automatic

    /// Of the cells in the column. Its title stays where the host puts titles.
    nonisolated public func alignment(_ alignment: TableColumnAlignment) -> TableColumn {
        var column = self
        column.alignment = alignment
        return column
    }

    func cell(for row: RowValue) -> AnyView {
        guard let side = alignment.horizontal else { return cellView(row) }
        return AnyView(cellView(row).frame(maxWidth: .infinity, alignment: Alignment(horizontal: side, vertical: .center)))
    }

    nonisolated public func customizationID(_ id: String) -> TableColumn {
        var column = self
        column.customizationID = id
        return column
    }

    var disabledCustomization: TableColumnCustomizationBehavior = []

    /// Columns can't be moved. Without `.visibility` this one isn't in the menu that shows and hides columns.
    nonisolated public func disabledCustomizationBehavior(_ behavior: TableColumnCustomizationBehavior) -> TableColumn {
        var column = self
        column.disabledCustomization = behavior
        return column
    }

    nonisolated public func defaultVisibility(_ visibility: Visibility) -> TableColumn {
        var column = self
        column.defaultVisibility = visibility
        return column
    }

    nonisolated public func width(_ width: CGFloat) -> TableColumn {
        var column = self
        column.width = Double(width)
        return column
    }

    nonisolated public func width(min: CGFloat? = nil, ideal: CGFloat? = nil, max: CGFloat? = nil) -> TableColumn {
        var column = self
        column.minWidth = min.map(Double.init)
        column.width = ideal.map(Double.init)
        column.maxWidth = max.map(Double.init)
        return column
    }

    /// Shown, given the table's customization (only a column with a customizationID can be customized).
    func isVisible(in customization: TableColumnCustomization<RowValue>?) -> Bool {
        if let customizationID, let customization, customization[visibility: customizationID] != .automatic {
            return customization[visibility: customizationID] != .hidden
        }
        return defaultVisibility != .hidden
    }

    @_disfavoredOverload
    nonisolated public init<Content: View>(
        _ title: String,
        @ViewBuilder content: @escaping @MainActor (RowValue) -> Content
    ) {
        self.title = title
        self.cellView = { row in AnyView(content(row)) }
    }

    @_disfavoredOverload
    nonisolated public init<Value: Comparable, Content: View>(
        _ title: String,
        value keyPath: KeyPath<RowValue, Value>,
        @ViewBuilder content: @escaping @MainActor (RowValue) -> Content
    ) {
        self.title = title
        self.cellView = { row in AnyView(content(row)) }
        self.keyPathComparator = if let text = keyPath as? KeyPath<RowValue, String> {
            KeyPathComparator(sendable(text), comparator: .localizedStandard)
        } else {
            KeyPathComparator(sendable(keyPath))
        }
    }

    /// A column sorted by a comparator of its own, for values that aren't `Comparable`.
    @_disfavoredOverload
    nonisolated public init<Value, Comparator: SortComparator, Content: View>(
        _ title: String,
        value keyPath: KeyPath<RowValue, Value>,
        comparator: Comparator,
        @ViewBuilder content: @escaping @MainActor (RowValue) -> Content
    ) where Comparator.Compared == Value {
        self.title = title
        self.cellView = { row in AnyView(content(row)) }
        self.keyPathComparator = KeyPathComparator(sendable(keyPath), comparator: comparator)
    }

    /// A column that the comparator sorts, whatever its cells show.
    nonisolated public init<Content: View>(
        _ text: Text, sortUsing comparator: KeyPathComparator<RowValue>, @ViewBuilder content: @escaping @MainActor (RowValue) -> Content
    ) {
        self.title = text.content
        self.cellView = { row in AnyView(content(row)) }
        self.keyPathComparator = comparator
    }

    nonisolated public init<Content: View>(
        _ titleKey: LocalizedStringKey, sortUsing comparator: KeyPathComparator<RowValue>,
        @ViewBuilder content: @escaping @MainActor (RowValue) -> Content
    ) {
        self.init(Text(titleKey), sortUsing: comparator, content: content)
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, Content: View>(
        _ title: S, sortUsing comparator: KeyPathComparator<RowValue>, @ViewBuilder content: @escaping @MainActor (RowValue) -> Content
    ) {
        self.init(Text(title), sortUsing: comparator, content: content)
    }

    @_disfavoredOverload
    nonisolated public init(_ title: String, value keyPath: KeyPath<RowValue, String>) {
        // KeyPaths are immutable; this one is shared by the main-actor cell closure and the
        // nonisolated comparator.
        nonisolated(unsafe) let keyPath = keyPath
        self.title = title
        self.cellView = { row in AnyView(Text(row[keyPath: keyPath])) }
        self.keyPathComparator = KeyPathComparator(sendable(keyPath), comparator: .localizedStandard)
    }
}

// Only assembles an array, so (like SwiftUI's builders) it needs no actor isolation.
@resultBuilder
public enum TableColumnBuilder<RowValue> {
    public static func buildExpression(_ expression: TableColumn<RowValue>) -> [TableColumn<RowValue>] { [expression] }
    public static func buildExpression<Data: RandomAccessCollection, ID: Hashable>(
        _ expression: TableColumnForEach<Data, ID, RowValue>
    ) -> [TableColumn<RowValue>] { expression.columns }

    public static func buildBlock(_ columns: [TableColumn<RowValue>]...) -> [TableColumn<RowValue>] { columns.flatMap { $0 } }
    public static func buildArray(_ components: [[TableColumn<RowValue>]]) -> [TableColumn<RowValue>] { components.flatMap { $0 } }
    public static func buildOptional(_ component: [TableColumn<RowValue>]?) -> [TableColumn<RowValue>] { component ?? [] }
    public static func buildEither(first component: [TableColumn<RowValue>]) -> [TableColumn<RowValue>] { component }
    public static func buildEither(second component: [TableColumn<RowValue>]) -> [TableColumn<RowValue>] { component }
    public static func buildLimitedAvailability(_ component: [TableColumn<RowValue>]) -> [TableColumn<RowValue>] { component }
}

/// Columns made from data.
public struct TableColumnForEach<Data: RandomAccessCollection, ID: Hashable, RowValue> {
    let columns: [TableColumn<RowValue>]

    nonisolated public init(
        _ data: Data, id: KeyPath<Data.Element, ID>, @TableColumnBuilder<RowValue> content: (Data.Element) -> [TableColumn<RowValue>]
    ) {
        columns = data.flatMap { content($0) }
    }

    nonisolated public init(
        _ data: Data, @TableColumnBuilder<RowValue> content: (Data.Element) -> [TableColumn<RowValue>]
    ) where Data.Element: Identifiable, ID == Data.Element.ID {
        columns = data.flatMap { content($0) }
    }
}

public struct TableColumnAlignment: Hashable, Sendable {
    private let name: String
    public static let automatic = TableColumnAlignment(name: "automatic")
    public static let leading = TableColumnAlignment(name: "leading")
    public static let center = TableColumnAlignment(name: "center")
    public static let trailing = TableColumnAlignment(name: "trailing")
    public static let numeric = TableColumnAlignment(name: "numeric")
    public static func numeric(_ numberingSystem: Locale.NumberingSystem) -> TableColumnAlignment { .numeric }

    var horizontal: HorizontalAlignment? {
        switch name {
        case "leading": .leading
        case "center": .center
        case "trailing", "numeric": .trailing
        default: nil
        }
    }
}

public struct Table<RowValue: Identifiable>: _BuiltinView {
    public typealias Body = Never
    public var body: Never { fatalError() }

    enum SelectionMode {
        case none
        case single(Binding<RowValue.ID?>)
        case multiple(Binding<Set<RowValue.ID>>)
    }

    /// Without those below rows that only the table itself opens.
    public var rows: [RowValue] { _TableRowEntry.shown(makeRows(), open: nil).map(\.value) }
    private let makeRows: @MainActor () -> [_TableRowEntry<RowValue>]
    private var firstDrop: @MainActor () -> _FirstTableDrop? = { nil }
    public let columns: [TableColumn<RowValue>]
    private let selectionMode: SelectionMode
    /// The app sorts the rows, as in SwiftUI.
    private let sortOrder: Binding<[KeyPathComparator<RowValue>]>?
    private let columnCustomization: Binding<TableColumnCustomization<RowValue>>?
    /// How many rows there are before the backend says how many it needs.
    var defaultWindowSize = 50

    nonisolated public init<Data: RandomAccessCollection>(
        _ data: Data,
        selection: Binding<RowValue.ID?>? = nil,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>]
    ) where Data.Element == RowValue {
        self.init(
            content: _TableRows(data), selection: selection.map { .single($0) } ?? .none, sortOrder: nil,
            customization: columnCustomization, columns: columns())
    }

    nonisolated public init<Data: RandomAccessCollection>(
        _ data: Data,
        selection: Binding<Set<RowValue.ID>>,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>]
    ) where Data.Element == RowValue {
        self.init(
            content: _TableRows(data), selection: .multiple(selection), sortOrder: nil,
            customization: columnCustomization, columns: columns())
    }

    nonisolated init<Rows: TableRowContent>(
        content: Rows, selection: SelectionMode, sortOrder: Binding<[KeyPathComparator<RowValue>]>?,
        customization: Binding<TableColumnCustomization<RowValue>>?, columns: [TableColumn<RowValue>]
    ) where Rows.TableRowValue == RowValue {
        nonisolated(unsafe) let content = content
        self.makeRows = { content._tableRows }
        self.firstDrop = { content._firstDrop }
        self.selectionMode = selection
        self.sortOrder = sortOrder
        self.columnCustomization = customization
        self.columns = columns
    }

    /// The slice to materialize: `defaultWindowSize` rows from
    /// `windowStart`, which the backend moves as the table scrolls ("window:<start>"), or more if it
    /// needs them to fill the view ("window:<start>+<count>").
    func materializedRange(windowStart: Int, windowSize: Int = 0, total: Int) -> Range<Int> {
        guard total > 0 else { return 0..<0 }
        let size = min(total, max(defaultWindowSize, windowSize))
        let start = min(max(0, windowStart), total - size)
        return start..<(start + size)
    }

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        let window = (node.stateBackings[tableWindowSlot] as? TableWindowState) ?? {
            let state = TableWindowState()
            node.stateBackings[tableWindowSlot] = state
            return state
        }()
        let entries = makeRows()
        // Then all rows have room for an arrow.
        let isOutline = entries.contains { $0.children != nil }
        let shownRows = _TableRowEntry.shown(entries, open: window.open) { [weak node] in node?.markDirty() }
        let orderedRows = shownRows.map(\.value)
        let range = materializedRange(windowStart: window.start, windowSize: window.size, total: orderedRows.count)
        window.start = range.lowerBound
        let customization = columnCustomization?.wrappedValue
        let shownColumns = columns.filter { $0.isVisible(in: customization) }
        var props = WidgetProperties()
        props.columnTitles = shownColumns.map(\.title)
        if environment.hidesColumnHeaders { props.hidesColumnHeaders = true }
        props.tableColumnWidths = shownColumns.map { $0.width ?? 0 }
        props.tableColumnMinWidths = shownColumns.map { $0.minWidth ?? 0 }
        if columnCustomization != nil {
            props.tableColumnStates = columns.filter { !$0.disabledCustomization.contains(.visibility) }.compactMap { column in
                column.customizationID.map {
                    TableColumnState(id: $0, title: column.title, isVisible: column.isVisible(in: customization))
                }
            }
        }
        props.totalRowCount = orderedRows.count
        props.visibleRowStart = range.lowerBound
        props.visibleRowEnd = range.upperBound
        switch selectionMode {
        case .none: break
        case .single: props.tableSelectionMode = "single"
        case .multiple: props.tableSelectionMode = "multiple"
        }

        if let primary = sortOrder?.wrappedValue.first {
            props.sortColumnIndex = shownColumns.firstIndex { $0.keyPathComparator?.keyPath == primary.keyPath }
            props.sortAscending = primary.order == .forward
        }
        modifiers.applying(to: &props, environment: environment)

        let visibleRows = shownRows[range]

        // selectionChanged carries a row index into the whole (sorted) table: single selection
        // selects it, multiple selection toggles it.
        func canSelect(_ index: Int) -> Bool { shownRows.indices.contains(index) && !shownRows[index].extras.isSelectionDisabled }
        let tableSelectionHandler: (@MainActor (Int) -> Void)?
        switch selectionMode {
        case .none:
            tableSelectionHandler = nil
        case .single(let binding):
            tableSelectionHandler = { index in
                if canSelect(index) {
                    binding.wrappedValue = orderedRows[index].id
                }
            }
        case .multiple(let binding):
            tableSelectionHandler = { index in
                guard canSelect(index) else { return }
                let rowID = orderedRows[index].id
                var next = binding.wrappedValue
                if next.contains(rowID) {
                    next.remove(rowID)
                } else {
                    next.insert(rowID)
                }
                binding.wrappedValue = next
            }
        }

        // Backend commands (textChanged): "window:<first row>[+<rows>]" as the table scrolls,
        // "select:<row>" to select exactly that row (arrow keys), "column:<customizationID>"
        // to show or hide a column from the column menu.
        let selection = selectionMode
        let customizationBinding = columnCustomization
        let allColumns = columns
        let commandHandler: @MainActor (String) -> Void = { [weak node] command in
            let parts = command.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return }
            switch parts[0] {
            case "window":
                let numbers = parts[1].split(separator: "+").map { Int($0) }
                guard let start = numbers.first ?? nil, let node else { return }
                let size = numbers.count > 1 ? numbers[1] ?? 0 : window.size
                guard start != window.start || size != window.size else { return }
                window.start = start
                window.size = size
                node.markDirty()
            case "select":
                guard let index = Int(parts[1]), canSelect(index) else { return }
                switch selection {
                case .none: break
                case .single(let binding): binding.wrappedValue = orderedRows[index].id
                case .multiple(let binding): binding.wrappedValue = [orderedRows[index].id]
                }
            case "column":
                guard let customizationBinding,
                      let column = allColumns.first(where: { $0.customizationID == parts[1] }) else { return }
                var next = customizationBinding.wrappedValue
                next[visibility: parts[1]] = column.isVisible(in: next) ? .hidden : .visible
                customizationBinding.wrappedValue = next
            default:
                break
            }
        }

        // Column header sort action on table widget (doubleChanged carries column index to toggle sort)
        let cols = shownColumns
        let columnSortHandler: (@MainActor (Double) -> Void)? = sortOrder.map { binding in
            { @MainActor rawIdx in
                let index = Int(rawIdx.rounded())
                guard cols.indices.contains(index), var clicked = cols[index].keyPathComparator else { return }
                var order = binding.wrappedValue
                if let primary = order.first, primary.keyPath == clicked.keyPath {
                    clicked = primary
                    clicked.order = primary.order == .forward ? .reverse : .forward
                }
                // The columns clicked before decide between equal rows.
                order.removeAll { $0.keyPath == clicked.keyPath }
                binding.wrappedValue = [clicked] + order
            }
        }

        if orderedRows.isEmpty, let first = firstDrop() {
            let row = _RowDrop()
            row.insert = first.insert
            _EmptyDrops.set({ row.receive($0, at: $1) }, for: node, on: node)
        } else {
            _EmptyDrops.set(nil, for: node)
        }
        _ = reconciler.upsertWidget(
            on: node,
            descriptor: WidgetDescriptor(kind: .table, properties: props),
            textChanged: commandHandler,
            doubleChanged: columnSortHandler,
            selectionChanged: tableSelectionHandler
        )

        let menu = environment.selectionMenu
        let selected: Set<AnyHashable> = switch selectionMode {
        case .none: []
        case .single(let binding): Set(binding.wrappedValue.map { [AnyHashable($0)] } ?? [])
        case .multiple(let binding): menu == nil ? [] : Set(binding.wrappedValue.map { AnyHashable($0) })
        }
        var rowEnvironment = environment
        rowEnvironment.selectionMenu = nil

        var rowNodes: [ViewNode] = []
        rowNodes.reserveCapacity(visibleRows.count)

        for shown in visibleRows {
            let row = shown.value
            let rowID = node.identity.appending(.explicit(_AnyHashableSendable(row.id)))
            let isRowSelected: Bool
            let onSelect: (@MainActor () -> Void)?
            switch selectionMode {
            case .none:
                isRowSelected = false
                onSelect = nil
            case .single(let binding):
                isRowSelected = (binding.wrappedValue == row.id)
                onSelect = { binding.wrappedValue = row.id }
            case .multiple(let binding):
                isRowSelected = binding.wrappedValue.contains(row.id)
                onSelect = {
                    var next = binding.wrappedValue
                    if next.contains(row.id) {
                        next.remove(row.id)
                    } else {
                        next.insert(row.id)
                    }
                    binding.wrappedValue = next
                }
            }

            let rowView = _TableRowView(
                row: row,
                extras: shown.extras,
                outline: isOutline ? (shown.depth, shown.isOpen, shown.toggle) : nil,
                columns: shownColumns,
                isSelected: isRowSelected,
                onSelect: shown.extras.isSelectionDisabled ? nil : onSelect,
                menu: menu?.row(AnyHashable(row.id), selection: selected, isEditing: false)
            )
            let rowNode = reconciler.reconcile(
                view: rowView,
                existing: node.childrenByIdentity[rowID],
                identity: rowID,
                environment: rowEnvironment,
                modifiers: ModifierContext(),
                parent: node
            )
            rowNodes.append(rowNode)
        }

        reconciler.attachChildren(rowNodes, to: node)
    }
}

/// The first row of a Table's materialized window, kept on its node across re-renders.
@MainActor
private final class TableWindowState {
    var start = 0
    /// How many rows the backend asked for; 0 if it has not.
    var size = 0
    let open = _OpenTableRows()
}

/// `ViewNode.stateBackings` key for a Table's window (outside the `@State` slot range).
private let tableWindowSlot = -0x7AB1E
private final class ShownCells {
    let views: [AnyView]
    init(_ views: [AnyView]) { self.views = views }
}

/// The same for a row: the views that its cells show.
private let tableCellsSlot = -0x7AB1F

private struct _TableRowView<RowValue>: _BuiltinView {
    typealias Body = Never
    var body: Never { fatalError() }

    let row: RowValue
    let extras: _TableRowExtras
    let outline: (depth: Int, isOpen: Bool?, toggle: (@MainActor () -> Void)?)?
    let columns: [TableColumn<RowValue>]
    let isSelected: Bool
    let onSelect: (@MainActor () -> Void)?
    /// What the table offers for the row. A menu of the row's own goes before it.
    let menu: _RowMenu?

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        var props = WidgetProperties()
        props.isSelected = isSelected
        var modifiers = modifiers
        extras.apply(to: &modifiers, node: node, environment: environment)
        modifiers.applying(to: &props, environment: environment)
        _ = reconciler.upsertWidget(
            on: node,
            descriptor: WidgetDescriptor(kind: .tableRow, properties: props),
            action: onSelect
        )

        let hover = extras.hover == nil ? nil : node.stateBackings[124] as? _TableRowHover ?? _TableRowHover()
        node.stateBackings[124] = hover
        hover?.action = extras.hover

        var cellNodes: [ViewNode] = []
        cellNodes.reserveCapacity(columns.count)
        let last = (node.stateBackings[tableCellsSlot] as? ShownCells)?.views ?? []
        var cells: [AnyView] = []
        cells.reserveCapacity(columns.count)
        for (idx, col) in columns.enumerated() {
            let cellID = node.identity.appending(.slot(idx))
            let view = reconciler.tracked(node) {
                var cell = col.cell(for: row)
                if idx == 0, let outline {
                    cell = AnyView(_TableOutlineCell(depth: outline.depth, isOpen: outline.isOpen, toggle: outline.toggle, cell: cell))
                }
                guard extras.menu != nil || menu != nil || hover != nil else { return cell }
                // Also beside what the cell shows.
                cell = AnyView(cell.frame(maxWidth: .infinity, alignment: .leading))
                if let hover { cell = AnyView(cell.onHover { hover.tell($0) }) }
                return extras.menu?(cell) ?? menu.map { AnyView($0.around(cell)) } ?? cell
            }
            cells.append(view)
            let existing = node.childrenByIdentity[cellID]
            if let existing, last.indices.contains(idx), view.isSameInput(as: last[idx]),
               reconciler.isUnchanged(existing, in: environment, with: ModifierContext()) {
                cellNodes.append(existing)
                continue
            }
            let cellNode = reconciler.reconcile(
                view: view,
                existing: existing,
                identity: cellID,
                environment: environment,
                modifiers: ModifierContext(),
                parent: node
            )
            cellNodes.append(cellNode)
        }
        node.stateBackings[tableCellsSlot] = ShownCells(cells)
        reconciler.attachChildren(cellNodes, to: node)
    }
}
