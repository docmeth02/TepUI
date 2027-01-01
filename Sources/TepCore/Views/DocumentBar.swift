import Foundation

/// A bar with a document's name and commands, as iOS has one: for a host whose menus only show for a keyboard. An editor
/// with a navigation stack of its own has them in the bar of that.
struct _DocumentPage<Editor: View>: View {
    let title: String
    let commands: [_DocumentMenuItems.Item]
    let editor: Editor
    @State private var isInOwnBar = false

    var body: some View {
        NavigationStack {
            _DocumentBarContent(commands: commands, content: editor.environment(\._documentCommands, _DocumentCommands(items: commands)))
                .navigationTitle(title)
                .toolbar(isInOwnBar ? .hidden : .automatic, for: .navigationBar)
                .onPreferenceChange(_IsInOwnBar.self) { isInOwnBar = $0 }
        }
    }
}

struct _DocumentBarContent<Content: View>: View {
    let commands: [_DocumentMenuItems.Item]
    let content: Content
    @Environment(\.hostWindow) private var hostWindow

    var body: some View {
        let bridge = (hostWindow ?? .shared).documentCommands
        content.toolbar {
            ToolbarItemGroup(placement: .secondaryAction) {
                ForEach(commands, id: \.title) { item in Button(item.title) { item.run(bridge) } }
            }
        }
    }
}

struct _IsInOwnBar: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// For the first navigation stack in an editor. One stands for another as long as its commands have the same names.
struct _DocumentCommands: Equatable {
    let items: [_DocumentMenuItems.Item]
    static func == (a: Self, b: Self) -> Bool { a.items.map(\.title) == b.items.map(\.title) }
}

private struct DocumentCommandsKey: @preconcurrency EnvironmentKey {
    @MainActor static let defaultValue: _DocumentCommands? = nil
}

private struct DocumentsHaveBarKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    @MainActor var _documentCommands: _DocumentCommands? {
        get { self[DocumentCommandsKey.self] }
        set { self[DocumentCommandsKey.self] = newValue }
    }

    /// Set by a host.
    public var _documentsHaveBar: Bool {
        get { self[DocumentsHaveBarKey.self] }
        set { self[DocumentsHaveBarKey.self] = newValue }
    }
}
