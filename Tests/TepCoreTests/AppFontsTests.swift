import Foundation
import Testing
@testable import TepCore

@Suite("Fonts of the app")
@MainActor
struct AppFontsTests {
    /// Only the tables that are read.
    private func font(names: [Int: String], weight: Int, isItalic: Bool = false) -> [UInt8] {
        func two(_ value: Int) -> [UInt8] { [UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)] }
        func four(_ value: Int) -> [UInt8] { two(value >> 16) + two(value & 0xFFFF) }
        var records: [UInt8] = [], texts: [UInt8] = []
        for (kind, name) in names.sorted(by: { $0.key < $1.key }) {
            let text = name.utf16.flatMap { two(Int($0)) }
            records += two(3) + two(1) + two(0x409) + two(kind) + two(text.count) + two(texts.count)
            texts += text
        }
        let name = two(0) + two(names.count) + two(6 + records.count) + records + texts
        let style = two(4) + two(0) + two(weight) + [UInt8](repeating: 0, count: 56) + two(isItalic ? 1 : 0)
        let start = 12 + 32
        return four(0x10000) + two(2) + [UInt8](repeating: 0, count: 6)
            + Array("OS/2".utf8) + four(0) + four(start) + four(style.count)
            + Array("name".utf8) + four(0) + four(start + style.count) + four(name.count) + style + name
    }

    private func lora() throws -> [AppFonts.File] {
        try [("Regular", 400, false), ("Bold", 700, false), ("Italic", 400, true)].map { style, weight, isItalic in
            try #require(AppFonts.read(font(names: [1: "Lora", 4: "Lora \(style)", 6: "Lora-\(style)"], weight: weight, isItalic: isItalic), path: "/\(style).ttf"))
        }
    }

    @Test("A font is found by its family, its full name or its name in PostScript, and the file fits the weight")
    func names() throws {
        let files = try lora()
        func file(_ name: String, _ weight: Int = 400, isItalic: Bool = false) -> String? {
            AppFonts.face(named: name, weight: weight, isItalic: isItalic, in: files).file
        }
        #expect(file("Lora") == "/Regular.ttf" && file("lora bold") == "/Bold.ttf" && file("Lora-Italic") == "/Italic.ttf")
        #expect(file("Lora", 700) == "/Bold.ttf" && file("Lora", isItalic: true) == "/Italic.ttf")
        #expect(AppFonts.face(named: "Lora-Bold", weight: 400, isItalic: false, in: files) == FontFace(family: "Lora", file: "/Bold.ttf", weight: 700, isItalic: false))
        #expect(AppFonts.face(named: "Georgia", weight: 700, isItalic: false, in: files) == FontFace(family: "Georgia"), "maybe the system has it")
    }

    @Test("What isn't a font, or ends too early, is left out")
    func brokenFiles() throws {
        #expect(AppFonts.read([], path: "") == nil && AppFonts.read(Array("<html>".utf8), path: "") == nil)
        let whole = font(names: [1: "Lora"], weight: 400)
        for length in 0..<whole.count { _ = AppFonts.read(Array(whole[..<length]), path: "") }
    }

    @Test("The name goes to the host, in texts, their parts and canvases")
    func hosts() throws {
        #expect(Font.custom("Georgia", size: 20).bold().face?.family == "Georgia" && Font.body.face == nil)
        #expect(Font.custom("Georgia", size: 20, relativeTo: .title).pointSize == 20)
        #expect(Font.custom("Georgia", size: 20) != Font.custom("Lora", size: 20))
        let text = Text("a") + Text("b").font(.custom("Georgia", size: 20))
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(text)
        let runs = try #require(backend.findFirst(kind: .text)?.descriptor.properties.textRuns)
        #expect(runs.map { $0.face?.family } == [nil, "Georgia"])
    }
}
