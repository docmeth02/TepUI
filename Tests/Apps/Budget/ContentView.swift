import Observation
import SwiftUI

struct Expense: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var amount: Int
    var kind: Kind

    enum Kind: String, Codable, CaseIterable, Identifiable {
        case food = "Food", home = "Home", travel = "Travel"

        var id: Self { self }
        var symbol: String {
            switch self {
            case .food: "cart"
            case .home: "house"
            case .travel: "airplane"
            }
        }
    }
}

/// What was spent, in a file.
@Observable @MainActor
final class Ledger {
    var expenses: [Expense] { didSet { save() } }

    private static let file = URL.documentsDirectory.appending(path: "ledger.json")

    init() {
        expenses = (try? JSONDecoder().decode([Expense].self, from: Data(contentsOf: Self.file)))
            ?? [Expense(name: "Rent", amount: 700, kind: .home), Expense(name: "Bread", amount: 4, kind: .food)]
    }

    var total: Int { expenses.reduce(0) { $0 + $1.amount } }

    func total(of kind: Expense.Kind) -> Int { expenses.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount } }

    private func save() {
        try? FileManager.default.createDirectory(at: .documentsDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(expenses).write(to: Self.file, options: .atomic)
    }
}

public struct ContentView: View {
    @State private var ledger = Ledger()
    @AppStorage("limit") private var limit = 1000
    @AppStorage("showsDollars") private var showsDollars = false
    @SceneStorage("tab") private var tab = "expenses"

    public init() {}

    public var body: some View {
        TabView(selection: $tab) {
            ExpenseList().tabItem { Label("Expenses", systemImage: "list.bullet") }.tag("expenses")
            Overview(limit: limit).tabItem { Label("Overview", systemImage: "chart.bar") }.tag("overview")
            Options(limit: $limit, showsDollars: $showsDollars).tabItem { Label("Options", systemImage: "gear") }.tag("options")
        }
        .environment(ledger)
        .environment(\.currency, showsDollars ? "$" : "€")
    }
}

extension EnvironmentValues {
    @Entry var currency = "€"
}

struct ExpenseList: View {
    @Environment(Ledger.self) private var ledger
    @Environment(\.currency) private var currency
    @State private var edited: Expense?

    var body: some View {
        NavigationStack {
            List {
                ForEach(Expense.Kind.allCases) { kind in
                    let expenses = ledger.expenses.filter { $0.kind == kind }
                    if !expenses.isEmpty {
                        Section(kind.rawValue) {
                            ForEach(expenses) { expense in
                                Button { edited = expense } label: {
                                    LabeledContent {
                                        Text("\(currency)\(expense.amount)")
                                    } label: {
                                        Label(expense.name, systemImage: kind.symbol)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Expenses")
            .safeAreaInset(edge: .bottom) {
                Text("Total \(currency)\(ledger.total)").font(.headline).padding().frame(maxWidth: .infinity).background(.bar)
            }
            .toolbar {
                Button("New Expense", systemImage: "plus") { edited = Expense(name: "", amount: 10, kind: .food) }
            }
            .sheet(item: $edited) { ExpenseEditor(expense: $0) }
        }
    }
}

struct ExpenseEditor: View {
    @Environment(Ledger.self) private var ledger
    @Environment(\.dismiss) private var dismiss
    @State var expense: Expense
    @State private var showsError = false

    private var index: Int? { ledger.expenses.firstIndex { $0.id == expense.id } }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $expense.name)
                Stepper("Amount: \(expense.amount)", value: $expense.amount, in: 0...10_000, step: 5)
                Picker("Kind", selection: $expense.kind) {
                    ForEach(Expense.Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if let index {
                    Button("Delete Expense", role: .destructive) {
                        ledger.expenses.remove(at: index)
                        dismiss()
                    }
                }
            }
            .navigationTitle(index == nil ? "New Expense" : "Edit Expense")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .alert("The expense needs a name", isPresented: $showsError) {
                Button("OK") {}
            } message: {
                Text("Type what the money was for.")
            }
        }
        .frame(minWidth: 320, minHeight: 300)
    }

    private func save() {
        guard !expense.name.trimmingCharacters(in: .whitespaces).isEmpty else { return showsError = true }
        if let index { ledger.expenses[index] = expense } else { ledger.expenses.append(expense) }
        dismiss()
    }
}

struct Overview: View {
    @Environment(Ledger.self) private var ledger
    @Environment(\.currency) private var currency
    let limit: Int

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ProgressView(value: min(Double(ledger.total), Double(limit)), total: Double(limit)) {
                        Text("Spent \(currency)\(ledger.total) of \(currency)\(limit)")
                    }
                    if ledger.total > limit { Label("Over the limit", systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                        ForEach(Expense.Kind.allCases) { kind in
                            GridRow {
                                Label(kind.rawValue, systemImage: kind.symbol)
                                Text("\(currency)\(ledger.total(of: kind))").gridColumnAlignment(.trailing)
                            }
                        }
                    }
                    ForEach(Expense.Kind.allCases) { kind in
                        Capsule().fill(.tint)
                            .frame(width: max(4, 240 * Double(ledger.total(of: kind)) / Double(max(ledger.total, 1))), height: 12)
                            .accessibilityLabel("\(kind.rawValue) bar")
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Overview")
        }
    }
}

struct Options: View {
    @Binding var limit: Int
    @Binding var showsDollars: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Limit") {
                    Stepper("Limit: \(limit)", value: $limit, in: 0...5000, step: 100)
                }
                Section {
                    Toggle("Show dollars", isOn: $showsDollars)
                } footer: {
                    Text("Amounts aren't converted.")
                }
                NavigationLink("About") {
                    Text("Budget keeps what you spend on this device.").padding().navigationTitle("About")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Options")
        }
    }
}
