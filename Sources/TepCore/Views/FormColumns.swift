// `.formStyle(.columns)`: labels in one column, controls in the next, without cards or scrolling.

private struct FormStyleKey: EnvironmentKey {
    static var defaultValue: FormStyleDescriptor { .automatic }
}

private struct IsFormRowKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    var formStyle: FormStyleDescriptor {
        get { self[FormStyleKey.self] }
        set { self[FormStyleKey.self] = newValue }
    }

    /// Whether the next view that shows something is a row of a form with columns.
    var isFormRow: Bool {
        get { self[IsFormRowKey.self] }
        set { self[IsFormRowKey.self] = newValue }
    }
}

private struct IsInGroupedFormKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

private struct IsGroupedFormRowKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

private struct LabeledControlKey: EnvironmentKey {
    static var defaultValue: ViewIdentity? { nil }
}

extension EnvironmentValues {
    var isInGroupedForm: Bool {
        get { self[IsInGroupedFormKey.self] }
        set { self[IsInGroupedFormKey.self] = newValue }
    }

    /// Whether the next view that shows something is a row of a grouped form.
    var isGroupedFormRow: Bool {
        get { self[IsGroupedFormRowKey.self] }
        set { self[IsGroupedFormRowKey.self] = newValue }
    }

    /// The place of the control of the `LabeledContent` that this is in.
    fileprivate var labeledControl: ViewIdentity? {
        get { self[LabeledControlKey.self] }
        set { self[LabeledControlKey.self] = newValue }
    }
}

/// The text fields after a label in a grouped form. A field takes all the room there is, so fields
/// under one another would each start where their label ends. That shows where a field has a box:
/// there they have one width, at the end of the row, and less if there isn't room for it.
@MainActor
enum _LabeledFields {
    static var width: Double? = {
        #if os(Windows)
        240
        #else
        nil
        #endif
    }()

    /// Only a field that is the whole control, and has no width of its own.
    static func limit(_ properties: inout WidgetProperties, of node: ViewNode, in environment: EnvironmentValues) {
        guard let width, let control = environment.labeledControl else { return }
        var frame = properties.frame ?? FrameConstraints()
        guard frame.width == nil, frame.minWidth == nil, frame.idealWidth == nil, frame.maxWidth == nil else { return }
        var place = node.parent
        while let at = place, at.identity != control {
            if at.widgetHandle != nil { return }
            place = at.parent
        }
        guard place != nil else { return }
        frame.idealWidth = width
        frame.maxWidth = width
        properties.frame = frame
    }

    struct Control: _BuiltinView {
        typealias Body = Never
        var body: Never { fatalError() }
        let content: AnyView

        func _reconcile(
            into node: ViewNode, reconciler: Reconciler, environment: EnvironmentValues, modifiers: ModifierContext
        ) {
            var environment = environment
            environment.labeledControl = node.identity
            let id = node.identity.appending(.slot(0))
            let child = reconciler.reconcile(
                view: content, existing: node.childrenByIdentity[id], identity: id,
                environment: environment, modifiers: modifiers, parent: node
            )
            reconciler.replaceChildren(of: node, with: [child])
        }
    }
}

/// A view that is one row of a form with columns, and not a wrapper around rows.
@MainActor
protocol _FormRow {
    /// What goes before it. Without one, it is only in the column of the controls.
    var formLabel: String? { get }
    /// Itself, not showing that label.
    var withoutFormLabel: Self { get }
}

extension _FormRow {
    var formLabel: String? { nil }
    var withoutFormLabel: Self { self }
}

/// The two cells of a row. `modifiers` are those of the control.
struct _FormColumnsRow: _BuiltinView {
    typealias Body = Never
    var body: Never { fatalError() }

    let label: AnyView
    let control: AnyView
    var modifiers = ModifierContext()

    fileprivate struct Control: _BuiltinView {
        typealias Body = Never
        var body: Never { fatalError() }
        let content: AnyView
        let modifiers: ModifierContext

        func _reconcile(
            into node: ViewNode, reconciler: Reconciler, environment: EnvironmentValues, modifiers outer: ModifierContext
        ) {
            let id = node.identity.appending(.slot(0))
            let child = reconciler.reconcile(
                view: content, existing: node.childrenByIdentity[id], identity: id,
                environment: environment, modifiers: modifiers, parent: node
            )
            reconciler.replaceChildren(of: node, with: [child])
        }
    }

    func _reconcile(
        into node: ViewNode, reconciler: Reconciler, environment: EnvironmentValues, modifiers outer: ModifierContext
    ) {
        var environment = environment
        environment.isFormRow = false
        let id = node.identity.appending(.slot(90))
        let row = GridRow {
            label.gridColumnAlignment(.trailing)
            Control(content: control, modifiers: modifiers)
        }
        let child = reconciler.reconcile(
            view: row, existing: node.childrenByIdentity[id], identity: id,
            environment: environment, modifiers: ModifierContext(), parent: node
        )
        reconciler.replaceChildren(of: node, with: [child])
    }
}

/// `LabeledContent`: a row of two cells in a form with columns, and otherwise a line with room between.
struct _LabeledContentBody<LabelView: View, Content: View>: View {
    let label: LabelView
    let content: Content
    @Environment(\.isFormRow) private var isFormRow
    @Environment(\.isInGroupedForm) private var isInGroupedForm
    @Environment(\.[style: _ControlStyleTag<LabeledContentStyleConfiguration>()]) private var style

    @ViewBuilder var body: some View {
        if let style {
            // A `LabeledContent` in the style is a plain one.
            style.makeBody(.init(label: _StyleContent(label), content: _StyleContent(content)))
                .environment(\.[style: _ControlStyleTag<LabeledContentStyleConfiguration>()], nil)
        } else if isFormRow {
            _FormColumnsRow(label: AnyView(label), control: AnyView(content))
        } else if isInGroupedForm, _LabeledFields.width != nil {
            HStack(spacing: 8) {
                label
                Spacer().layoutPriority(-1) // the field is as wide as it may be first
                _LabeledFields.Control(content: AnyView(content))
            }
        } else {
            HStack(spacing: 8) {
                label
                Spacer()
                content
            }
        }
    }
}

extension _FormRow where Self: View {
    func formRow(_ modifiers: ModifierContext) -> _FormColumnsRow {
        var modifiers = modifiers
        guard let formLabel, !formLabel.isEmpty, modifiers.labelsHidden != true else {
            return _FormColumnsRow(label: AnyView(Text(verbatim: "")), control: AnyView(self), modifiers: modifiers)
        }
        modifiers.labelsHidden = true // it still names the control for assistive technologies
        if modifiers.accessibilityLabel == nil { modifiers.accessibilityLabel = formLabel }
        let label = Text(verbatim: formLabel).accessibilityHidden(true)
        return _FormColumnsRow(label: AnyView(label), control: AnyView(withoutFormLabel), modifiers: modifiers)
    }
}

/// A field shows its title before it in a grouped form, as on a Mac: once something is written in it, nothing else would.
@MainActor
protocol _PromptedField: _FormRow {
    var promptTitle: String? { get }
}

extension TextField: _PromptedField {}
extension SecureField: _PromptedField {}

extension Reconciler {
    @inline(never)
    func reconcileGroupedFormRow(_ view: any (_FormRow & View), into node: ViewNode, environment: EnvironmentValues, modifiers: ModifierContext) {
        var environment = environment
        environment.isGroupedFormRow = false
        guard view is any _PromptedField, let title = view.formLabel, !title.isEmpty, modifiers.labelsHidden != true else {
            (view as? any _BuiltinView)?._reconcile(into: node, reconciler: self, environment: environment, modifiers: modifiers)
            return
        }
        releaseWidget(of: node)
        var modifiers = modifiers
        if modifiers.accessibilityLabel == nil { modifiers.accessibilityLabel = title }
        let field: any (_FormRow & View) = view.withoutFormLabel
        let row = _LabeledContentBody(
            label: Text(verbatim: title).accessibilityHidden(true),
            content: _FormColumnsRow.Control(content: AnyView(field), modifiers: modifiers)
        )
        let id = node.identity.appending(.slot(91))
        let child = reconcile(
            view: row, existing: node.childrenByIdentity[id], identity: id,
            environment: environment, modifiers: ModifierContext(), parent: node
        )
        replaceChildren(of: node, with: [child])
    }
}

extension TextField: _FormRow {
    var formLabel: String? { promptTitle ?? placeholder }
    var withoutFormLabel: TextField {
        var field = self
        if promptTitle == nil { field.placeholder = "" }
        return field
    }
}

extension SecureField: _FormRow {
    var formLabel: String? { promptTitle ?? placeholder }
    var withoutFormLabel: SecureField {
        var field = self
        if promptTitle == nil { field.placeholder = "" }
        return field
    }
}

extension Picker: _FormRow { var formLabel: String? { title } }
extension DatePicker: _FormRow { var formLabel: String? { title } }
extension ColorPicker: _FormRow { var formLabel: String? { title } }

// These keep their labels, next to the control or in it.
extension Toggle: _FormRow {}
extension Stepper: _FormRow {}
extension Slider: _FormRow {}
extension Button: _FormRow {}
extension Text: _FormRow {}
extension Label: _FormRow {}
extension HStack: _FormRow {}
extension VStack: _FormRow {}
extension ZStack: _FormRow {}
extension Image: _FormRow {}
