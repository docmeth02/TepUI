// The rows of a `Table(…) { columns } rows: { … }`, as in SwiftUI: `TableRow`s, on their own or in a
// `ForEach` or `Section`.
import Foundation
#if (os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

public protocol TableRowContent<TableRowValue> {
    associatedtype TableRowValue: Identifiable
    @MainActor var _tableRows: [_TableRowEntry<TableRowValue>] { get }
    /// What takes a drop on the table while there are no rows.
    @MainActor var _firstDrop: _FirstTableDrop? { get }
}

/// A row for one value. It is a view only so that `ForEach` and `Section` can hold it.
public struct TableRow<Value: Identifiable>: View, TableRowContent {
    nonisolated(unsafe) let value: Value
    nonisolated(unsafe) var extras = _TableRowExtras()

    nonisolated public init(_ value: Value) {
        self.value = value
    }

    public var body: some View { EmptyView() }
    public var _tableRows: [_TableRowEntry<Value>] { [_TableRowEntry(value: value, extras: extras)] }

    public func itemProvider(_ action: (() -> NSItemProvider?)?) -> Self {
        var row = self
        if let action { row.extras.item = { action() } }
        return row
    }

    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> Self {
        var row = self
        row.extras.item = { payload() }
        return row
    }

    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> Self {
        let menu = menuItems()
        var row = self
        row.extras.menu = { cell in AnyView(cell.contextMenu { menu }) }
        return row
    }
}

extension ForEach: TableRowContent where Content: TableRowContent {
    public var _tableRows: [_TableRowEntry<Content.TableRowValue>] { data.flatMap { content($0)._tableRows } }
}

/// The rows are shown; a table has no place for the header and footer yet.
extension Section: TableRowContent where Content: TableRowContent {
    public var _tableRows: [_TableRowEntry<Content.TableRowValue>] { content._tableRows }
    public var _firstDrop: _FirstTableDrop? { content._firstDrop }
}

public struct _FirstTableDrop { let insert: _RowInsert }

extension TableRowContent {
    public var _firstDrop: _FirstTableDrop? { nil }
}

/// What a `TableRowBuilder` makes of several rows.
public struct _TableRows<TableRowValue: Identifiable>: TableRowContent {
    let rows: @MainActor () -> [_TableRowEntry<TableRowValue>]
    var firstDrop: @MainActor () -> _FirstTableDrop? = { nil }
    public var _tableRows: [_TableRowEntry<TableRowValue>] { rows() }
    public var _firstDrop: _FirstTableDrop? { firstDrop() }
}

extension _TableRows {
    nonisolated init<Data: RandomAccessCollection>(_ data: Data) where Data.Element == TableRowValue {
        nonisolated(unsafe) let rows = Array(data)
        self.init { rows.map { _TableRowEntry(value: $0) } }
    }
}

@resultBuilder
public enum TableRowBuilder<Value: Identifiable> {
    public static func buildExpression<Rows: TableRowContent>(_ rows: Rows) -> _TableRows<Value> where Rows.TableRowValue == Value {
        nonisolated(unsafe) let rows = rows
        return _TableRows { rows._tableRows } firstDrop: { rows._firstDrop }
    }

    public static func buildBlock(_ parts: _TableRows<Value>...) -> _TableRows<Value> { joined(parts) }
    public static func buildArray(_ parts: [_TableRows<Value>]) -> _TableRows<Value> { joined(parts) }
    public static func buildOptional(_ part: _TableRows<Value>?) -> _TableRows<Value> { part ?? joined([]) }
    public static func buildEither(first part: _TableRows<Value>) -> _TableRows<Value> { part }
    public static func buildEither(second part: _TableRows<Value>) -> _TableRows<Value> { part }
    public static func buildLimitedAvailability(_ part: _TableRows<Value>) -> _TableRows<Value> { part }

    private static func joined(_ parts: [_TableRows<Value>]) -> _TableRows<Value> {
        nonisolated(unsafe) let parts = parts
        return _TableRows { parts.flatMap { $0.rows() } } firstDrop: { parts.lazy.compactMap { $0.firstDrop() }.first }
    }
}

public extension Table {
    nonisolated init<Rows: TableRowContent>(
        of valueType: RowValue.Type = RowValue.self,
        selection: Binding<RowValue.ID?>? = nil,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>],
        @TableRowBuilder<RowValue> rows: () -> Rows
    ) where Rows.TableRowValue == RowValue {
        self.init(
            content: rows(), selection: selection.map { .single($0) } ?? .none, sortOrder: nil,
            customization: columnCustomization, columns: columns())
    }

    nonisolated init<Rows: TableRowContent>(
        of valueType: RowValue.Type = RowValue.self,
        selection: Binding<Set<RowValue.ID>>,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>],
        @TableRowBuilder<RowValue> rows: () -> Rows
    ) where Rows.TableRowValue == RowValue {
        self.init(
            content: rows(), selection: .multiple(selection), sortOrder: nil,
            customization: columnCustomization, columns: columns())
    }

    nonisolated init<Rows: TableRowContent>(
        of valueType: RowValue.Type = RowValue.self,
        selection: Binding<RowValue.ID?>? = nil,
        sortOrder: Binding<[KeyPathComparator<RowValue>]>,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>],
        @TableRowBuilder<RowValue> rows: () -> Rows
    ) where Rows.TableRowValue == RowValue {
        self.init(
            content: rows(), selection: selection.map { .single($0) } ?? .none, sortOrder: sortOrder,
            customization: columnCustomization, columns: columns())
    }

    nonisolated init<Rows: TableRowContent>(
        of valueType: RowValue.Type = RowValue.self,
        selection: Binding<Set<RowValue.ID>>,
        sortOrder: Binding<[KeyPathComparator<RowValue>]>,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>],
        @TableRowBuilder<RowValue> rows: () -> Rows
    ) where Rows.TableRowValue == RowValue {
        self.init(
            content: rows(), selection: .multiple(selection), sortOrder: sortOrder,
            customization: columnCustomization, columns: columns())
    }

    /// The rows are shown in the order given: as in SwiftUI, the app sorts them by `sortOrder`.
    nonisolated init<Data: RandomAccessCollection>(
        _ data: Data,
        selection: Binding<RowValue.ID?>? = nil,
        sortOrder: Binding<[KeyPathComparator<RowValue>]>,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>]
    ) where Data.Element == RowValue {
        self.init(
            content: _TableRows(data), selection: selection.map { .single($0) } ?? .none,
            sortOrder: sortOrder, customization: columnCustomization, columns: columns())
    }

    nonisolated init<Data: RandomAccessCollection>(
        _ data: Data,
        selection: Binding<Set<RowValue.ID>>,
        sortOrder: Binding<[KeyPathComparator<RowValue>]>,
        columnCustomization: Binding<TableColumnCustomization<RowValue>>? = nil,
        @TableColumnBuilder<RowValue> columns: () -> [TableColumn<RowValue>]
    ) where Data.Element == RowValue {
        self.init(
            content: _TableRows(data), selection: .multiple(selection),
            sortOrder: sortOrder, customization: columnCustomization, columns: columns())
    }
}

public struct EmptyTableRowContent<Value: Identifiable>: TableRowContent {
    nonisolated public init() {}
    public var _tableRows: [_TableRowEntry<Value>] { [] }
}
