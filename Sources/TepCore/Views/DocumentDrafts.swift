import Foundation

/// Keeps the unsaved changes of documents when the system ends the app, or may do so without asking. The next window
/// without a document of its own shows them again, still unsaved.
@MainActor
public final class _DocumentDrafts {
    struct Draft {
        let folder: URL
        /// What the document's file would have in it.
        let content: URL
        let details: Details
    }

    struct Details: Codable {
        /// The name of the file in the draft's folder.
        var name: String
        var type: String
        var place: Place
    }

    /// Where a document was opened or saved, if it was.
    struct Place: Codable, Equatable {
        var path: String?
        /// What the system calls that place.
        var origin: String?
        var url: URL? { path.map { URL(fileURLWithPath: $0) } }
    }

    /// What a window's scene storage has, so that it gets its own document back.
    struct Window: Codable, Equatable {
        var draft: String?
        var place: Place
        private static let key = "tepui.document"

        init(draft: String?, place: Place) { (self.draft, self.place) = (draft, place) }

        @MainActor init?(in store: any PreferencesStore) {
            guard let value = store.string(forKey: Self.key),
                  let window = try? JSONDecoder().decode(Self.self, from: Data(value.utf8)) else { return nil }
            self = window
        }

        @MainActor static func keep(_ window: Self?, in store: any PreferencesStore) {
            guard let value = window.flatMap({ try? JSONEncoder().encode($0) }) else { return store.removeValue(forKey: key) }
            store.set(String(decoding: value, as: UTF8.self), forKey: key)
        }
    }

    private let folder: URL
    /// Drafts of windows that are open.
    private var used: Set<String> = []
    /// Whether the system may end the app once it is in the background. If not, the host calls `keepAll()`.
    let keepsInBackground: Bool
    private var windows: [ObjectIdentifier: @MainActor () -> Void] = [:]
    /// Called once there is a window with a document.
    public var onFirstWindow: (@MainActor () -> Void)?

    public init(folder: URL, keepsInBackground: Bool = true) {
        self.folder = folder
        self.keepsInBackground = keepsInBackground
    }

    func add(_ window: ObjectIdentifier, keep: @escaping @MainActor () -> Void) {
        windows[window] = keep
        onFirstWindow?()
        onFirstWindow = nil
    }

    func remove(_ window: ObjectIdentifier) { windows[window] = nil }

    /// Before the system ends the app.
    public func keepAll() {
        for keep in windows.values { keep() }
    }

    func newID() -> String {
        let id = UUID().uuidString
        used.insert(id)
        return id
    }

    /// The window is gone. Its draft stays for the next one.
    func release(_ id: String) { used.remove(id) }

    /// How many no open window has.
    var countLeft: Int { left.count }

    /// The one with this ID, or the latest one, that no open window has.
    func take(_ id: String? = nil, orLatest: Bool = true) -> (id: String, draft: Draft)? {
        guard let latest = left.filter({ orLatest || $0.0 == id }).max(by: { $0.2 < $1.2 }) else { return nil }
        used.insert(latest.0)
        return (latest.0, latest.1)
    }

    private var left: [(String, Draft, Date)] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).compactMap { id -> (String, Draft, Date)? in
            let place = folder.appendingPathComponent(id), about = place.appendingPathComponent("about.json")
            guard !used.contains(id), let data = try? Data(contentsOf: about),
                  let details = try? JSONDecoder().decode(Details.self, from: data) else { return nil }
            let date = (try? FileManager.default.attributesOfItem(atPath: about.path))?[.modificationDate] as? Date
            return (id, Draft(folder: place, content: place.appendingPathComponent(details.name), details: details), date ?? .distantPast)
        }
    }

    /// Replaces the earlier draft only when the new one is complete.
    func keep(_ data: Data, _ details: Details, as id: String) throws {
        let files = FileManager.default
        let place = folder.appendingPathComponent(id), new = folder.appendingPathComponent(id + ".new")
        try? files.removeItem(at: new)
        try files.createDirectory(at: new, withIntermediateDirectories: true)
        try data.write(to: new.appendingPathComponent(details.name))
        try JSONEncoder().encode(details).write(to: new.appendingPathComponent("about.json"))
        try? files.removeItem(at: place)
        try files.moveItem(at: new, to: place)
    }

    func remove(_ id: String) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(id))
    }
}

private struct _DocumentDraftsKey: @preconcurrency EnvironmentKey {
    @MainActor static let defaultValue: _DocumentDrafts? = nil
}

extension EnvironmentValues {
    /// Nil where the app is always asked before it ends.
    @MainActor public var _documentDrafts: _DocumentDrafts? {
        get { self[_DocumentDraftsKey.self] }
        set { self[_DocumentDraftsKey.self] = newValue }
    }
}
