import SwiftUI

private struct Plank: Identifiable { let id: String }

/// Drops between the rows of a list and on a table's, the app's own picture under the finger, and a button to hold over.
struct RowDropsScreen: View {
    @State private var got = "nothing"
    @State private var presses = 0
    @State private var size = "unknown"

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: "got \(got)")
            Text(verbatim: "presses \(presses) size \(size)")
            HStack {
                Text("own picture").frame(width: 140, height: 50).background(Color.green)
                    .draggable("new") { Color(red: 1, green: 0, blue: 0).frame(width: 160, height: 90) }
                Text("measure").frame(width: 100, height: 50).background(Color.yellow)
                    .dropDestination(for: String.self) { _, session in size = "\(Int(session.size.width.rounded())) by \(Int(session.size.height.rounded()))" }
            }
            Button("Hold here") { presses += 1 }.buttonStyle(.bordered).springLoadingBehavior(.enabled)
            List {
                ForEach(["row one", "row two"], id: \.self) { Text($0).frame(height: 50) }
                    .dropDestination(for: String.self) { items, index in got = "\(items.joined()) at \(index)" }
            }
            .frame(height: 170)
            Table(of: Plank.self) {
                TableColumn("Name") { Text($0.id) }
            } rows: {
                TableRow(Plank(id: "plank")).draggable("the plank")
                    .dropDestination(for: String.self) { items in got = "\(items.joined()) on it" }
            }
            .frame(height: 130)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.white)
    }
}

/// Drops into a section and a column that have no rows yet, and a group that opens under what is held over it.
struct EmptyDropsScreen: View {
    @State private var got = "nothing"

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: "got \(got)")
            Text("carry me").frame(width: 140, height: 50).background(Color.green).draggable("it")
            DisclosureGroup("Closed group") { Text("what was inside") }.springLoadingBehavior(.enabled)
            LazyVStack {
                ForEach([String](), id: \.self) { Text($0) }
                    .dropDestination(for: String.self) { items, index in got = "\(items.joined()) in the column at \(index)" }
            }
            .frame(height: 70).background(Color.yellow).overlay { Text("empty column").allowsHitTesting(false) }
            List {
                Section("Empty shelf") {
                    ForEach([String](), id: \.self) { Text($0) }
                        .dropDestination(for: String.self) { items, index in got = "\(items.joined()) on the shelf at \(index)" }
                }
                // So many that each row is an item of the list.
                Section("Full shelf") { ForEach(0..<200, id: \.self) { Text(verbatim: "book \($0)") } }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.white)
    }
}
