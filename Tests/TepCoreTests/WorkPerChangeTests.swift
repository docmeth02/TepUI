import Foundation
import Testing
@testable import TepCore

/// How much is done for one change on a large screen. Counts, not times: they are the same on every machine.
@Suite("Work for one change on a large screen", .serialized)
@MainActor
struct WorkPerChangeTests {
    @MainActor private static var bodies = 0

    private struct Item: Identifiable, Equatable {
        let id: Int
        var title: String
    }

    private struct Row: View {
        let item: Item
        var body: some View {
            bodies += 1
            return HStack {
                Text(verbatim: item.title)
                Spacer()
                Text(verbatim: "\(item.id)").foregroundStyle(.secondary)
            }
        }
    }

    private struct Screen: View {
        @State private var items = (0..<1000).map { Item(id: $0, title: "row \($0)") }
        @State private var text = ""
        @State private var last = 1000
        var body: some View {
            VStack {
                Button("Change one") { items[500].title += "!" }
                Button("Add one") { items.append(Item(id: last, title: "row \(last)")); last += 1 }
                Button("Remove the first") { items.removeFirst() }
                TextField("Name", text: $text)
                VStack { ForEach(items) { Row(item: $0) } }
            }
        }
    }

    private struct Work: CustomStringConvertible {
        var bodies: Int, made: Int, updated: Int, removed: Int, arranged: Int
        var description: String { "\(bodies) rows' bodies, \(made) made, \(updated) updated, \(removed) removed, \(arranged) arranged" }
    }

    @Test("Only what changed is made, updated or removed")
    func counts() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        Self.bodies = 0
        reconciler.mount(Screen())
        #expect(Self.bodies == 1000)

        func work(_ change: () throws -> Void) rethrows -> Work {
            let before = backend.stats
            Self.bodies = 0
            try change()
            reconciler.flushIfNeeded()
            let after = backend.stats
            return Work(
                bodies: Self.bodies, made: after.createCount - before.createCount, updated: after.updateCount - before.updateCount,
                removed: after.destroyCount - before.destroyCount, arranged: after.setChildrenCount - before.setChildrenCount)
        }
        func press(_ title: String) throws {
            backend.tap(try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first).handle)
        }
        let field = try #require(backend.findFirst(kind: .textField)).handle

        var evaluated = reconciler.evaluationCount
        func lookedThrough() -> UInt64 { defer { evaluated = reconciler.evaluationCount }; return reconciler.evaluationCount - evaluated }
        let changed = try work { try press("Change one") }
        #expect(changed.bodies == 1 && changed.made == 0 && changed.updated == 1 && changed.removed == 0, "\(changed)")
        #expect(lookedThrough() < 40, "The other rows aren't looked through.")
        let typed = work { backend.enterText(field, text: "a") }
        #expect(lookedThrough() < 20, "The rows aren't looked through.")
        #expect(typed.bodies == 0 && typed.made == 0 && typed.updated <= 1 && typed.arranged == 0, "\(typed)")
        let added = try work { try press("Add one") }
        #expect(added.bodies == 1 && added.made == 4 && added.updated == 0 && added.arranged <= 2, "\(added)")
        #expect(lookedThrough() < 40)
        let removed = try work { try press("Remove the first") }
        #expect(removed.bodies == 0 && removed.made == 0 && removed.updated == 0 && removed.removed == 4, "\(removed)")
        #expect(lookedThrough() < 20)
        withExtendedLifetime(reconciler) {}
    }

    private struct PickingScreen: View {
        @State private var items = (0..<1000).map { Item(id: $0, title: "row \($0)") }
        @State private var picked = 10
        @State private var isOn = false
        var body: some View {
            VStack {
                Button("Pick") { picked = picked == 10 ? 900 : 10 }
                Button("Remove") { items.remove(at: 500) }
                Toggle("On", isOn: $isOn)
                VStack { ForEach(items) { PickedRow(item: $0, isPicked: $0.id == picked) } }
            }
        }
    }

    private struct PickedRow: View {
        let item: Item
        let isPicked: Bool
        var body: some View {
            bodies += 1
            return Text(verbatim: isPicked ? "> \(item.title)" : item.title)
        }
    }

    @Test("Rows that use something around them are left alone while it says the same for them")
    func capturing() throws {
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(PickingScreen())
        func press(_ title: String) throws -> (bodies: Int, views: UInt64) {
            let before = reconciler.evaluationCount
            Self.bodies = 0
            backend.tap(try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first).handle)
            reconciler.flushIfNeeded()
            return (Self.bodies, reconciler.evaluationCount - before)
        }
        func marked() -> [String?] { backend.findWidgets { $0.descriptor.properties.text?.hasPrefix(">") == true }.map(\.descriptor.properties.text) }
        #expect(marked() == ["> row 10"])
        let picked = try press("Pick")
        #expect(marked() == ["> row 900"] && picked.bodies == 2 && picked.views < 40, "\(picked)")
        let removed = try press("Remove")
        #expect(removed.bodies == 0 && removed.views < 40, "\(removed)")
        #expect(try press("Pick").bodies == 2 && marked() == ["> row 10"])
        #expect(backend.findWidgets { $0.descriptor.properties.text == "row 500" }.isEmpty)
    }

    private struct CountingRow: View {
        let item: Item
        var mark = ""
        @State private var taps = 0
        var body: some View {
            Button(item.title + mark) { taps += 1 }
            Text(verbatim: "\(item.id): \(taps)")
        }
    }

    private struct Rows: View {
        @ObservedObject var model: Model
        let captures: Bool
        var body: some View {
            VStack {
                Text(verbatim: "top")
                if captures {
                    ForEach(model.items) { CountingRow(item: $0, mark: model.mark) }
                } else {
                    ForEach(model.items) { CountingRow(item: $0) }
                }
                Text(verbatim: "bottom")
            }
        }
    }

    private final class Model: TepCore.ObservableObject { @TepCore.Published var items: [Item] = []; @TepCore.Published var mark = ""; @TepCore.Published var picked: Set<Int> = []; var isSingle = false }

    /// What the stack shows, in order.
    private func shown(_ backend: MockBackend) throws -> [String] {
        let stack = try #require(backend.findFirst(kind: .vStack))
        #expect(Set(stack.children).count == stack.children.count, "No control is there twice.")
        return stack.children.compactMap { backend.widgets[$0]?.descriptor.properties }.map { $0.title ?? $0.text ?? "" }
    }

    @Test("After any change of the data the same is shown as if made anew, and rows keep their state", arguments: 1...20, [false, true])
    func randomChanges(seed: UInt64, captures: Bool) throws {
        var random = seed
        func pick(_ count: Int) -> Int {
            random = random &* 6364136223846793005 &+ 1442695040888963407
            return Int(random >> 33) % count
        }
        let model = Model(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        model.items = (0..<6).map { Item(id: $0, title: "row \($0)") }
        reconciler.mount(Rows(model: model, captures: captures))
        var next = 6, taps: [Int: Int] = [:], hadRepeats = false
        for step in 0..<60 {
            var items = model.items
            for _ in 0...pick(2) {
                let place = pick(items.count + 1)
                switch pick(7) {
                case 0, 1: items.insert(Item(id: next, title: "row \(next)"), at: place); next += 1
                case 2 where items.count > 1: taps[items.remove(at: place % items.count).id] = nil
                case 3 where items.count > 1: items.swapAt(place % items.count, pick(items.count))
                case 4 where !items.isEmpty: items[place % items.count].title += "!"
                case 5 where !items.isEmpty && seed > 15: items.insert(items[pick(items.count)], at: place); hadRepeats = true // an app's bug
                default: items.reverse()
                }
            }
            // One that went and came back in the same change is still the same.
            model.items = items
            if captures, pick(4) == 0 { model.mark = "\(step)" }
            reconciler.flushIfNeeded()
            if !hadRepeats, let item = items.isEmpty ? nil : items[pick(items.count)] {
                let button = try #require(backend.findWidgets { $0.descriptor.kind == .button && $0.descriptor.properties.title == item.title + model.mark }.first)
                backend.tap(button.handle)
                reconciler.flushIfNeeded()
                taps[item.id, default: 0] += 1
            }
            let seen = try shown(backend)
            let mark = model.mark
            let rows: [[String]] = items.map { item in
                hadRepeats ? [item.title + mark] : [item.title + mark, "\(item.id): \(taps[item.id] ?? 0)"]
            }
            let expected = ["top"] + rows.joined() + ["bottom"]
            #expect((hadRepeats ? seen.filter { !$0.contains(":") } : seen) == expected, "step \(step)")
        }
        #expect(backend.widgets.count < 3 * model.items.count + 10, "Nothing is left behind.")
    }

    private struct SelectingList: View {
        @ObservedObject var model: Model
        var body: some View {
            VStack {
                Button("Change one") { model.items[500].title += "!" }
                Button("Pick") { model.picked = model.picked == [10] ? [900] : [10] }
                if model.isSingle {
                    List(selection: Binding(get: { model.picked.first }, set: { model.picked = Set([$0].compactMap(\.self)) })) {
                        ForEach(model.items) { Row(item: $0) }
                    }
                } else {
                    List(selection: $model.picked) { ForEach(model.items) { Row(item: $0) } }
                }
            }
        }
    }

    @Test("Rows of a list with a selection are left alone unless they change or are selected", arguments: [true, false])
    func selecting(isSingle: Bool) throws {
        let model = Model(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        model.items = (0..<1000).map { Item(id: $0, title: "row \($0)") }
        (model.isSingle, model.picked) = (isSingle, [10])
        reconciler.mount(SelectingList(model: model))
        func press(_ title: String) throws -> (bodies: Int, views: UInt64) {
            let before = reconciler.evaluationCount
            Self.bodies = 0
            backend.tap(try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first).handle)
            reconciler.flushIfNeeded()
            return (Self.bodies, reconciler.evaluationCount - before)
        }
        let changed = try press("Change one")
        #expect(changed.bodies == 1 && changed.views < 40, "\(changed)")
        for _ in 0..<2 {
            let picked = try press("Pick")
            #expect(picked.bodies <= 2 && picked.views < 60, "\(picked)")
        }
    }

    private struct PeopleTable: View {
        @ObservedObject var model: Model
        @State private var text = ""
        var body: some View {
            VStack {
                Button("Change one") { model.items[3].title += "!" }
                Button("Pick") { model.picked = model.picked == [2] ? [4] : [2] }
                TextField("Name", text: $text)
                Table(model.items, selection: $model.picked) {
                    TableColumn("Title") { Text(verbatim: $0.title) }
                    TableColumn("Row") { Row(item: $0) }
                }
            }
        }
    }

    @Test("Cells of a table are left alone while they say the same")
    func table() throws {
        let model = Model(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        model.items = (0..<1000).map { Item(id: $0, title: "row \($0)") }
        model.picked = [2]
        reconciler.mount(PeopleTable(model: model))
        let rows = UInt64(backend.findWidgets { $0.descriptor.kind == .tableRow }.count)
        func views(_ change: () throws -> Void) rethrows -> UInt64 {
            let before = reconciler.evaluationCount
            try change()
            reconciler.flushIfNeeded()
            return reconciler.evaluationCount - before
        }
        func press(_ title: String) throws { backend.tap(try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first).handle) }
        func texts(_ text: String) -> Int { backend.findWidgets { $0.descriptor.properties.text == text }.count }
        let field = try #require(backend.findFirst(kind: .textField)).handle
        #expect(views { backend.enterText(field, text: "a") } < rows + 30, "one for each row, none for the cells")
        #expect(try views { try press("Change one") } < rows + 50)
        #expect(texts("row 3") == 0 && texts("row 3!") == 2)
        #expect(try views { try press("Pick") } < rows + 30)
        let selected = backend.findWidgets { $0.descriptor.kind == .tableRow && $0.descriptor.properties.isSelected == true }
        #expect(selected.count == 1)
    }

    @Test("After any change of the data and the selection a list shows the right rows as selected", arguments: 1...20, [false, true])
    func randomSelections(seed: UInt64, isSingle: Bool) throws {
        var random = seed
        func pick(_ count: Int) -> Int {
            random = random &* 6364136223846793005 &+ 1442695040888963407
            return Int(random >> 33) % count
        }
        let model = Model(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        model.isSingle = isSingle
        model.items = (0..<6).map { Item(id: $0, title: "row \($0)") }
        reconciler.mount(SelectingList(model: model))
        var next = 6
        for step in 0..<60 {
            for _ in 0...pick(2) {
                let place = pick(model.items.count + 1)
                switch pick(6) {
                case 0: model.items.insert(Item(id: next, title: "row \(next)"), at: place); next += 1
                case 1 where model.items.count > 1: model.items.remove(at: place % model.items.count)
                case 2: model.items[place % model.items.count].title += "!"
                case 3: model.items.reverse()
                default: model.picked = Set((0..<(isSingle ? 1 : pick(4))).map { _ in pick(next) })
                }
            }
            reconciler.flushIfNeeded()
            let rows = backend.findWidgets { $0.descriptor.properties.listRowIndex != nil }
            let selected = rows.filter { $0.descriptor.properties.listRowIsSelected == true }.map { titles(in: $0, backend) }
            let expected = model.items.filter { model.picked.contains($0.id) }.map { "\($0.title) \($0.id)" }
            #expect(rows.count == model.items.count && Set(selected) == Set(expected), "step \(step)")
        }
    }

    private func titles(in row: MockBackend.WidgetRecord, _ backend: MockBackend) -> String {
        row.children.compactMap { backend.widgets[$0]?.descriptor.properties.text }.joined(separator: " ")
    }
}
