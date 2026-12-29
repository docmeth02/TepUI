// How long the core takes for a change on a screen with many rows, without a host: see Tools/speed/README.md.
import TepCore

struct Item: Identifiable, Equatable {
    let id: Int
    var title: String
    static let thousand = (0..<1000).map { Item(id: $0, title: "row \($0)") }
}

struct Row: View {
    let item: Item
    var isPicked = false
    var body: some View {
        HStack {
            Text(verbatim: item.title)
            Spacer()
            Text(verbatim: isPicked ? "picked" : "\(item.id)").foregroundStyle(.secondary)
        }
    }
}

enum Kind: String, CaseIterable {
    case stack = "VStack", capturing = "VStack, rows that know the picked one", list = "List", selection = "List with a selection"
    case lazy = "LazyVStack in a ScrollView", table = "Table with a selection"
}

/// A thousand rows, and what changes them.
struct Screen: View {
    let kind: Kind
    @State private var items = Item.thousand
    @State private var text = ""
    @State private var picked: Int? = 10

    var body: some View {
        VStack {
            Button("change a row") { items[500].title += "!" }
            Button("add a row") { items.append(Item(id: items.last!.id + 1, title: "new")) }
            Button("remove the first row") { items.removeFirst() }
            Button("pick another row") { picked = picked == 10 ? 900 : 10 }
            TextField("Name", text: $text)
            switch kind {
            case .stack: VStack { ForEach(items) { Row(item: $0) } }
            case .capturing: VStack { ForEach(items) { Row(item: $0, isPicked: $0.id == picked) } }
            case .list: List { ForEach(items) { Row(item: $0) } }
            case .selection: List(selection: $picked) { ForEach(items) { Row(item: $0) } }
            case .lazy: ScrollView { LazyVStack { ForEach(items) { Row(item: $0) } } }
            case .table:
                Table(items, selection: $picked) {
                    TableColumn("Title") { Text(verbatim: $0.title) }
                    TableColumn("Number") { Text(verbatim: "\($0.id)") }
                }
            }
        }
    }
}

@MainActor
func median(of count: Int, _ work: () -> Void) -> Double {
    let clock = ContinuousClock()
    let times = (0..<count).map { _ in clock.measure(work) }.sorted()
    return Double(times[count / 2].components.attoseconds) / 1e15 + Double(times[count / 2].components.seconds) * 1000
}

@MainActor
func measure(_ kind: Kind) {
    func say(_ what: String, _ time: Double) { print("\(kind.rawValue), \(what): \((time * 100).rounded() / 100) ms") }

    say("open", median(of: 5) {
        let reconciler = Reconciler(backend: MockBackend(autoFlush: true))
        reconciler.mount(Screen(kind: kind))
        reconciler.unmount()
    })
    let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
    reconciler.mount(Screen(kind: kind))
    for title in ["change a row", "add a row", "remove the first row", "pick another row"] {
        if title == "pick another row", kind == .stack || kind == .list || kind == .lazy { continue } // shows nothing of it
        let button = backend.findWidgets { $0.descriptor.properties.title == title }.first!.handle
        say(title, median(of: 40) { backend.tap(button); reconciler.flushIfNeeded() })
    }
    let field = backend.findFirst(kind: .textField)!.handle
    var typed = 0
    say("type a character", median(of: 40) { typed += 1; backend.enterText(field, text: "\(typed)"); reconciler.flushIfNeeded() })
    reconciler.unmount()
}

// `speed List` measures the kinds of screens that begin with it.
let wanted = CommandLine.arguments.dropFirst().joined(separator: " ")
Kind.allCases.filter { $0.rawValue.hasPrefix(wanted) }.forEach(measure)
