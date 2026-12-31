import SwiftUI
import UniformTypeIdentifiers

public struct SmallAppApp: App {
    public init() {}

    public var body: some Scene {
        DocumentGroup(newDocument: Letter()) { LetterPage(letter: $0.$document) }
    }
}

struct Letter: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text = ""

    init() {}

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
