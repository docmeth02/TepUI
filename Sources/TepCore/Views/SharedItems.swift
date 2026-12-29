import Foundation

/// An item of a `ShareLink`.
enum _SharedItem {
    case text(String)
    /// Made when it is shared: a text, an address, or that of a file if those can be shared. With the type of a file.
    case exported(fileType: UTType?, @Sendable (_ takesFiles: Bool) async throws -> String)

    nonisolated init(_ item: some Transferable) {
        switch item {
        case let url as URL: self = .text(url.absoluteString)
        case let text as String: self = .text(text)
        default:
            nonisolated(unsafe) let item = item
            self = .exported(fileType: Self.fileType(of: item)) { try await _exportedForSharing(item, takesFiles: $0) }
        }
    }

    nonisolated private static func fileType<Item: Transferable>(of item: Item) -> UTType? {
        #if canImport(Darwin)
        nil
        #else
        guard let exports = (Item.transferRepresentation as? any _WritingRepresentation)?.exports else { return nil }
        return exports.isNamed || !_textTypes.contains(exports.type) ? exports.type : nil
        #endif
    }

    /// The type of one that is shared as a file.
    nonisolated var fileType: UTType? { if case .exported(let type, _) = self { type } else { nil } }

    nonisolated var text: String? { if case .text(let text) = self { text } else { nil } }

    /// Hands the items over: at once if they are texts, else when they are made. None if one can't be.
    @MainActor
    static func hand(_ items: [_SharedItem], takesFiles: Bool, to receive: @escaping @MainActor ([String]) -> Void) {
        let texts = items.compactMap(\.text)
        guard texts.count < items.count else { return receive(texts) }
        Task { @MainActor in
            var ready: [String] = []
            for item in items {
                switch item {
                case .text(let text): ready.append(text)
                case .exported(_, let make):
                    do { ready.append(try await make(takesFiles)) } catch {
                        #if DEBUG
                        TepDiagnostics.report("Nothing was shared: \(error)")
                        #endif
                        return
                    }
                }
            }
            receive(ready)
        }
    }
}

enum _SharingProblem: Error, CustomStringConvertible {
    case nothingExported(String), noFiles

    var description: String {
        switch self {
        case .nothingExported(let type): "\(type) has no representation that can be exported."
        case .noFiles: "files can't be shared here yet, only texts and links."
        }
    }
}

/// What is shared as a text, unless it has a name of its own.
nonisolated private let _textTypes: [UTType] = [.url, .plainText, .utf8PlainText]

nonisolated private func _exportedForSharing<Item: Transferable>(_ item: Item, takesFiles: Bool) async throws -> String {
    #if canImport(Darwin)
    throw _SharingProblem.nothingExported("\(Item.self)") // Apple's own Transferable, which SwiftUI exports
    #else
    guard let part = try await Item._exports(of: item).first else { throw _SharingProblem.nothingExported("\(Item.self)") }
    // One with a name of its own is a file, whatever is in it.
    if part.name == nil, _textTypes.contains(part.type) { return String(decoding: part.data, as: UTF8.self) }
    guard takesFiles else { throw _SharingProblem.noFiles }
    return try _SharedFiles.write(part.data, named: part.name, type: part.type).absoluteString
    #endif
}

/// The files made for sharing. Nobody tells when the program that they went to has read them, so a later share deletes
/// them, once they are an hour old: the folder can be that of several apps.
enum _SharedFiles {
    nonisolated static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("tepui-share") }

    nonisolated static func write(_ data: Data, named name: String?, type: UTType) throws -> URL {
        let files = FileManager.default
        for old in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            let date = try? old.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let date, date.timeIntervalSinceNow < -3_600 { try? files.removeItem(at: old) }
        }
        let own = folder.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: own, withIntermediateDirectories: true)
        let file = own.appendingPathComponent(fileName(name, for: type))
        try data.write(to: file)
        return file
    }

    /// A name that every system takes, with the ending of its type. A plain text can have any other, as many formats are one.
    nonisolated static func fileName(_ name: String?, for type: UTType) -> String {
        var name = String((name ?? "").map { character in
            "<>:\"/\\|?*".contains(character) || character.unicodeScalars.contains { $0.value < 32 } ? "-" : character
        })
        while let last = name.last, last == "." || last == " " { name.removeLast() }
        if name.isEmpty { name = "item" }
        guard let ending = type.preferredFilenameExtension else { return name }
        let has = (name as NSString).pathExtension
        if !has.isEmpty, has.lowercased() == ending || UTType(filenameExtension: has.lowercased())?.conforms(to: type) == true { return name }
        let looksLikeOne = has.first?.isLetter == true && has.count <= 12 && has.allSatisfy { $0.isLetter || $0.isNumber }
        if looksLikeOne, [.text, .plainText, .utf8PlainText].contains(type) { return name }
        return name + "." + ending
    }
}
