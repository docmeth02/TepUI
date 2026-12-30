/// `Self._printChanges()`: tells why a view's body ran.
@MainActor
enum ChangeReport {
    /// Whether the body that runs asked for it.
    static var isWanted = false

    /// What a view's properties were when this was last told.
    private final class Last {
        let values: [(name: String, value: Any)]
        init(_ values: [(name: String, value: Any)]) { self.values = values }
    }

    /// After the body, and apart from it: reading a property here doesn't make the view depend on it.
    @inline(never)
    static func tell(_ view: some View, on node: ViewNode) {
        isWanted = false
        let outerReads = EnvironmentLocation.reads
        EnvironmentLocation.reads = nil
        defer { EnvironmentLocation.reads = outerReads }

        let last = node.stateBackings[118] as? Last
        var isSelfNew = false, fields: [String] = [], values: [(name: String, value: Any)] = []
        for child in Mirror(reflecting: view).children {
            guard let name = child.label else { continue }
            let property = child.value as? any _TellsValue
            // The rest of the wrappers hold objects, which are the same when something in them changes.
            if property == nil, child.value is any StatePropertyInstallable || child.value is any EnvironmentPropertyInstallable { continue }
            guard let value = property == nil ? child.value : property?._valueToCompare else { continue }
            values.append((name, value))
            guard let before = last?.values.first(where: { $0.name == name }), !SameInputs.areSame(anything: before.value, value) else { continue }
            fields.append(name)
            if property == nil { isSelfNew = true }
        }
        node.stateBackings[118] = Last(values)
        var changes = last == nil ? ["@self", "@identity"] : isSelfNew ? ["@self"] : []
        changes += fields
        if changes.isEmpty { changes = ["@dependencies"] }
        TepDiagnostics.tell("\(type(of: view)): \(changes.joined(separator: ", ")) changed.")
    }
}

/// A property wrapper with a value that can be compared with an earlier one.
@MainActor
protocol _TellsValue {
    var _valueToCompare: Any? { get }
}

extension State: _TellsValue { var _valueToCompare: Any? { wrappedValue } }
extension Binding: _TellsValue { var _valueToCompare: Any? { wrappedValue } }
extension AppStorage: _TellsValue { var _valueToCompare: Any? { wrappedValue } }
extension SceneStorage: _TellsValue { var _valueToCompare: Any? { wrappedValue } }
extension FocusState: _TellsValue { var _valueToCompare: Any? { wrappedValue } }
extension Environment: _TellsValue {
    /// Not an object: that can be missing as long as the body doesn't read it.
    var _valueToCompare: Any? { Value.self is AnyClass ? nil : wrappedValue }
}

public extension View {
    /// Tells on the console why the body that calls this runs: `@self` if the view was made with other values, which
    /// are named, `@identity` if it is new, the wrapped properties that have another value, and `@dependencies` if it
    /// was something else that the body reads, such as an object.
    ///
    /// ```swift
    /// var body: some View {
    ///     let _ = Self._printChanges()
    ///     Text(title)
    /// }
    /// ```
    static func _printChanges() { ChangeReport.isWanted = true }

    /// The same as ``_printChanges()``.
    static func _logChanges() { ChangeReport.isWanted = true }
}
