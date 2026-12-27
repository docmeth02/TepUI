import SwiftUI

/// 25,000 rows, which would take the app minutes to build all.
struct ManyRowsScreen: View {
    let isStack: Bool
    @State private var opened = -1

    var body: some View {
        ScrollViewReader { reader in
            VStack {
                HStack {
                    Button("Top") { reader.scrollTo(0, anchor: .top) }
                    Button("Middle") { reader.scrollTo(12000, anchor: .top) }
                    Button("End") { reader.scrollTo(24999, anchor: .bottom) }
                }
                Text(verbatim: "opened \(opened)")
                if isStack {
                    ScrollView {
                        Text("above the stack")
                        LazyVStack(alignment: .leading) { rows }
                        Text("below the stack")
                    }
                } else {
                    List {
                        Text("before the section")
                        Section("The games") { rows }
                    }
                }
            }
        }
    }

    private var rows: some View {
        ForEach(0..<25000, id: \.self) { row in
            Button { opened = row } label: {
                VStack(alignment: .leading) {
                    Text(verbatim: "game \(row)")
                    // Not all are as high as the others.
                    if row % 7 == 3 { Text("a note\non two lines") }
                }
            }
        }
    }
}
