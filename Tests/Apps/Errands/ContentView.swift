import SwiftData
import SwiftUI

@Model
final class Errand {
    var title: String
    var place: String
    var isUrgent: Bool
    var isDone = false
    var created = Date.now

    init(title: String, place: String, isUrgent: Bool) {
        (self.title, self.place, self.isUrgent) = (title, place, isUrgent)
    }
}

public struct ContentView: View {
    public init() {}

    public var body: some View {
        ErrandList().modelContainer(for: Errand.self)
    }
}

struct ErrandList: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Errand.created) private var errands: [Errand]
    @AppStorage("hidesDone") private var hidesDone = false
    @State private var search = ""
    @State private var isAdding = false
    @State private var asksToClear = false

    private var shown: [Errand] {
        errands.filter { errand in
            !(hidesDone && errand.isDone) && (search.isEmpty || errand.title.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { errand in
                    NavigationLink(value: errand) { ErrandRow(errand: errand) }
                        .swipeActions(edge: .leading) {
                            Button(errand.isDone ? "Reopen" : "Finish", systemImage: "checkmark") { errand.isDone.toggle() }.tint(.green)
                        }
                        .contextMenu {
                            Button("Delete Errand", systemImage: "trash", role: .destructive) { context.delete(errand) }
                        }
                }
                .onDelete { offsets in
                    for offset in offsets { context.delete(shown[offset]) }
                }
                Section {
                    Text("\(errands.filter { !$0.isDone }.count) of \(errands.count) left").foregroundStyle(.secondary)
                }
            }
            .overlay {
                if shown.isEmpty, !search.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .searchable(text: $search, prompt: "Search errands")
            .navigationTitle("Errands")
            .navigationDestination(for: Errand.self) { ErrandPage(errand: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Errand", systemImage: "plus") { isAdding = true }
                }
                ToolbarItem(placement: .secondaryAction) { Toggle("Hide Finished", isOn: $hidesDone) }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Clear Finished", role: .destructive) { asksToClear = true }.disabled(!errands.contains(where: \.isDone))
                }
            }
            .sheet(isPresented: $isAdding) { NewErrand() }
            .confirmationDialog("Delete all finished errands?", isPresented: $asksToClear, titleVisibility: .visible) {
                Button("Delete Them", role: .destructive) {
                    for errand in errands where errand.isDone { context.delete(errand) }
                }
            }
        }
    }
}

struct ErrandRow: View {
    let errand: Errand

    var body: some View {
        HStack {
            Image(systemName: errand.isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(errand.isDone ? .green : .secondary)
                .accessibilityLabel(errand.isDone ? "Finished" : "Open")
            VStack(alignment: .leading) {
                Text(errand.title).strikethrough(errand.isDone)
                Text(errand.place).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if errand.isUrgent { Text("Urgent").font(.caption).foregroundStyle(.red) }
        }
    }
}

struct ErrandPage: View {
    @Bindable var errand: Errand

    var body: some View {
        Form {
            TextField("Title", text: $errand.title)
            Picker("Place", selection: $errand.place) {
                ForEach(NewErrand.places, id: \.self) { Text($0) }
            }
            Toggle("Urgent", isOn: $errand.isUrgent)
            Toggle("Finished", isOn: $errand.isDone)
        }
        .navigationTitle(errand.title)
    }
}

struct NewErrand: View {
    static let places = ["Market", "Post office", "Library"]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @FocusState private var isTyping: Bool
    @State private var title = ""
    @State private var place = "Market"
    @State private var isUrgent = false

    var body: some View {
        NavigationStack {
            Form {
                Section("What") {
                    TextField("Title", text: $title).focused($isTyping).onSubmit(add)
                    Toggle("Urgent", isOn: $isUrgent)
                }
                Section("Where") {
                    Picker("Place", selection: $place) {
                        ForEach(Self.places, id: \.self) { Text($0) }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Errand")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: add).disabled(title.isEmpty) }
            }
            .onAppear { isTyping = true }
        }
        .frame(minWidth: 320, minHeight: 320)
    }

    private func add() {
        guard !title.isEmpty else { return }
        context.insert(Errand(title: title, place: place, isUrgent: isUrgent))
        dismiss()
    }
}
