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

    private struct CountingRow: View {
        let item: Item
        @State private var taps = 0
        var body: some View {
            Button(item.title) { taps += 1 }
            Text(verbatim: "\(item.id): \(taps)")
        }
    }

    private struct Rows: View {
        @ObservedObject var model: Model
        var body: some View {
            VStack {
                Text(verbatim: "top")
                ForEach(model.items) { CountingRow(item: $0) }
                Text(verbatim: "bottom")
            }
        }
    }

    private final class Model: TepCore.ObservableObject { @TepCore.Published var items: [Item] = [] }

    /// What the stack shows, in order.
    private func shown(_ backend: MockBackend) throws -> [String] {
        let stack = try #require(backend.findFirst(kind: .vStack))
        #expect(Set(stack.children).count == stack.children.count, "No control is there twice.")
        return stack.children.compactMap { backend.widgets[$0]?.descriptor.properties }.map { $0.title ?? $0.text ?? "" }
    }

    @Test("After any change of the data the same is shown as if made anew, and rows keep their state", arguments: 1...20)
    func randomChanges(seed: UInt64) throws {
        var random = seed
        func pick(_ count: Int) -> Int {
            random = random &* 6364136223846793005 &+ 1442695040888963407
            return Int(random >> 33) % count
        }
        let model = Model(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        model.items = (0..<6).map { Item(id: $0, title: "row \($0)") }
        reconciler.mount(Rows(model: model))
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
            reconciler.flushIfNeeded()
            if !hadRepeats, let item = items.isEmpty ? nil : items[pick(items.count)] {
                let button = try #require(backend.findWidgets { $0.descriptor.kind == .button && $0.descriptor.properties.title == item.title }.first)
                backend.tap(button.handle)
                reconciler.flushIfNeeded()
                taps[item.id, default: 0] += 1
            }
            let seen = try shown(backend)
            if hadRepeats {
                #expect(seen.filter { !$0.contains(":") } == ["top"] + items.map(\.title) + ["bottom"], "step \(step)")
            } else {
                #expect(seen == ["top"] + items.flatMap { [$0.title, "\($0.id): \(taps[$0.id] ?? 0)"] } + ["bottom"], "step \(step)")
            }
        }
        #expect(backend.widgets.count < 3 * model.items.count + 10, "Nothing is left behind.")
    }
}
