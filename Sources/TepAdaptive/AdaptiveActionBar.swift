import TepCore

/// One definition of an action for buttons in a view (`AdaptiveActionBar`) and for a menu of the menu bar
/// (`AdaptiveCommandMenu`).
public struct AdaptiveAction: Identifiable {
    public let id: String
    public let title: String
    public let systemImage: String?
    public let shortcut: KeyboardShortcut?
    public let helpText: String?
    public let isDisabled: Bool
    public let handler: @MainActor () -> Void

    public init(
        id: String,
        title: String,
        systemImage: String? = nil,
        shortcut: KeyboardShortcut? = nil,
        helpText: String? = nil,
        isDisabled: Bool = false,
        handler: @escaping @MainActor () -> Void
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.shortcut = shortcut
        self.helpText = helpText
        self.isDisabled = isDisabled
        self.handler = handler
    }
}

/// Capability-aware toolbar / command strip.
/// Automatically attaches keyboard shortcuts when `capabilities.hasKeyboardShortcuts` is true
/// and hover tooltips when `capabilities.hasPointerHover` is true.
public struct AdaptiveActionBar: View {
    @Environment(\.platformCapabilities) private var capabilities

    public let actions: [AdaptiveAction]

    public init(actions: [AdaptiveAction]) {
        self.actions = actions
    }

    public var body: some View {
        HStack(spacing: 8) {
            ForEach(actions) { action in
                actionButton(for: action)
            }
        }
    }

    @ViewBuilder
    private func actionButton(for action: AdaptiveAction) -> some View {
        if let icon = action.systemImage {
            decoratedButton(Button(action.title, systemImage: icon, action: action.handler), for: action)
        } else {
            decoratedButton(Button(action.title, action: action.handler), for: action)
        }
    }

    @ViewBuilder
    private func decoratedButton<V: View>(_ base: V, for action: AdaptiveAction) -> some View {
        if capabilities.hasKeyboardShortcuts, let shortcut = action.shortcut {
            base
                .keyboardShortcut(shortcut)
                .help(capabilities.hasPointerHover ? (action.helpText ?? action.title) : "")
                .disabled(action.isDisabled)
        } else if capabilities.hasPointerHover {
            base
                .help(action.helpText ?? action.title)
                .disabled(action.isDisabled)
        } else {
            base
                .disabled(action.isDisabled)
        }
    }
}

/// The same actions as a menu of the menu bar.
public struct AdaptiveCommandMenu: Commands {
    public let title: String
    public let actions: [AdaptiveAction]

    public init(_ title: String, actions: [AdaptiveAction]) {
        self.title = title
        self.actions = actions
    }

    public var body: some Commands {
        CommandMenu(title) {
            ForEach(actions) { action in
                Button(action.title, action: action.handler)
                    .keyboardShortcut(action.shortcut)
                    .disabled(action.isDisabled)
            }
        }
    }
}
