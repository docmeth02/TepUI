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

        let changed = try work { try press("Change one") }
        #expect(changed.bodies == 1 && changed.made == 0 && changed.updated == 1 && changed.removed == 0, "\(changed)")
        let evaluated = reconciler.evaluationCount
        let typed = work { backend.enterText(field, text: "a") }
        #expect(reconciler.evaluationCount - evaluated < 20, "The rows aren't looked through.")
        #expect(typed.bodies == 0 && typed.made == 0 && typed.updated <= 1 && typed.arranged == 0, "\(typed)")
        let added = try work { try press("Add one") }
        #expect(added.bodies == 1 && added.made == 4 && added.updated == 0 && added.arranged <= 2, "\(added)")
        let removed = try work { try press("Remove the first") }
        #expect(removed.bodies == 0 && removed.made == 0 && removed.updated == 0 && removed.removed == 4, "\(removed)")
        withExtendedLifetime(reconciler) {}
    }
}
