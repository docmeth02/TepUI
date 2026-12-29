import Foundation
import Observation
import Testing
@testable import TepCore

@Observable
private final class SelectionMenuModel {
    var many: Set<String> = []
    var one: String?
    var log: [String] = []
}

@Suite("contextMenu(forSelectionType:)")
@MainActor
struct SelectionMenuTests {
    private let backend = MockBackend(autoFlush: true)

    /// The title of the button in each row's menu.
    private func titles() -> [String?] {
        backend.findWidgets { $0.descriptor.kind == .contextMenu }.sorted { $0.handle.rawValue < $1.handle.rawValue }.map { menu in
            menu.children.dropFirst().first.flatMap { backend.widgets[$0]?.descriptor.properties.title }
        }
    }

    private struct Many: View {
        @TepCore.Bindable var model: SelectionMenuModel
        var tagged = false

        var body: some TepCore.View {
            List(selection: $model.many) {
                if tagged {
                    Text("a").tag("a")
                    Text("b").tag("b")
                } else {
                    ForEach(["a", "b", "c"], id: \.self) { Text($0).listRowBackground(Color.red).badge(3) }
                }
            }
            .contextMenu(forSelectionType: String.self) { items in
                Button("Delete " + items.sorted().joined()) { model.log.append("delete") }
            } primaryAction: { model.log.append("open " + $0.sorted().joined()) }
        }
    }

    @Test("A selected row's menu is for all that is selected, another's for itself")
    func items() {
        let model = SelectionMenuModel()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Many(model: model))
        #expect(titles() == ["Delete a", "Delete b", "Delete c"])
        model.many = ["a", "c"]
        reconciler.flushIfNeeded()
        #expect(titles() == ["Delete ac", "Delete b", "Delete ac"])
    }

    private struct Given: View {
        let model: SelectionMenuModel
        let selection: Set<String>

        var body: some TepCore.View {
            List(selection: Binding(get: { selection }, set: { model.many = $0 })) {
                ForEach(["a", "b", "c"], id: \.self) { Text($0) }
            }
        }
    }

    @Test("A click replaces the selection also if the binding still gives the old one")
    func staleBinding() throws {
        let model = SelectionMenuModel()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Given(model: model, selection: ["a"]))
        let list = try #require(backend.findFirst(kind: .list)).handle
        backend.selectOption(list, index: -1)
        backend.selectOption(list, index: 1)
        #expect(model.many == ["b"])
        backend.selectOption(list, index: 2)
        #expect(model.many == ["b", "c"])
    }

    @Test("What a binding refuses is not part of the next click")
    func refusingBinding() async throws {
        struct OneAtMost: View {
            let model: SelectionMenuModel
            var body: some View {
                List(selection: Binding(get: { model.many }, set: { if $0.count < 2 { model.many = $0 } })) {
                    ForEach(["a", "b", "c"], id: \.self) { Text($0).tag($0) }
                }
            }
        }
        let model = SelectionMenuModel()
        model.many = ["a"]
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(OneAtMost(model: model))
        let list = try #require(backend.findFirst(kind: .list)).handle
        backend.selectOption(list, index: 1)
        #expect(model.many == ["a"])
        for _ in 0..<5 { await Task.yield() }
        backend.selectOption(list, index: 0)
        #expect(model.many == [])
    }

    @Test("The row keeps its place in the selection, its color and its badge")
    func look() throws {
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Many(model: SelectionMenuModel()))
        let row = try #require(backend.findFirst(kind: .contextMenu)).descriptor.properties
        #expect(row.listRowIndex != nil && row.listRowBackground != nil && row.badgeText == "3")
    }

    @Test("Tagged rows have the menu too")
    func tags() {
        let model = SelectionMenuModel()
        model.many = ["b"]
        Reconciler(backend: backend).mount(Many(model: model, tagged: true))
        #expect(titles() == ["Delete a", "Delete b"])
    }

    @Test("The primary action takes two clicks, or one tap where a tap opens rows", arguments: [false, true])
    func primary(onTap: Bool) throws {
        backend.opensRowsOnTap = onTap
        let model = SelectionMenuModel()
        model.many = ["a", "b"]
        Reconciler(backend: backend).mount(Many(model: model))
        let row = try #require(backend.findFirst(kind: .contextMenu))
        #expect(row.descriptor.properties.gestureKind == "tap" && row.descriptor.properties.doubleValue == (onTap ? 1 : 2))
        backend.tap(row.handle)
        #expect(model.log == ["open ab"])
    }

    private struct Person: Identifiable { let id: String; let age: Int }

    @Test("The rows of a table have it in each cell, where a row's own menu goes first")
    func table() throws {
        let model = SelectionMenuModel()
        model.many = ["a", "b"]
        @Bindable var bound = model
        let people = [Person(id: "a", age: 1), Person(id: "b", age: 2), Person(id: "c", age: 3)]
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Table(of: Person.self, selection: $bound.many) {
            TableColumn("Name") { Text($0.id) }
            TableColumn("Age") { Text("\($0.age)") }
        } rows: {
            ForEach(people.prefix(2)) { TableRow($0) }
            TableRow(people[2]).contextMenu { Button("Own") {} }
        }
        .contextMenu(forSelectionType: String.self) { items in
            Button("Delete " + items.sorted().joined()) {}
        } primaryAction: { model.log.append("open " + $0.sorted().joined()) })
        #expect(titles().compactMap { $0 }.sorted() == ["Delete ab", "Delete ab", "Delete ab", "Delete ab", "Own", "Own"])
        backend.tap(try #require(backend.findFirst(kind: .contextMenu)).handle)
        #expect(model.log == ["open ab"])
        model.many = ["b"]
        reconciler.flushIfNeeded()
        #expect(titles().compactMap { $0 }.sorted() == ["Delete a", "Delete a", "Delete b", "Delete b", "Own", "Own"])
    }

    @Test("Values of another type have no menu")
    func otherType() {
        let model = SelectionMenuModel()
        Reconciler(backend: backend).mount(
            List(selection: Binding(get: { model.one }, set: { model.one = $0 })) { ForEach(["a"], id: \.self) { Text($0) } }
                .contextMenu(forSelectionType: Int.self) { _ in Button("No") {} })
        #expect(titles().isEmpty)
    }
}
