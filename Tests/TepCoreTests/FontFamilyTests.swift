import Testing
@testable import TepCore
@testable import TepWinUI

@Suite("Fonts by name")
@MainActor
struct FontFamilyTests {
    @Test("A part of a text keeps the name of its font, also when it is bold or italic")
    func fontOfARun() {
        let run = TextRun(TextPiece(text: "Hello", style: TextStyle(font: .custom("Fira Sans", size: 15).weight(.semibold).italic())))
        #expect(run.fontFamily == "Fira Sans" && run.weight == .semibold && run.isItalic == true && run.pointSize == 15)
        #expect(WinUITextRunPayload(run).fontFamily == "Fira Sans")
        #expect(TextRun(TextPiece(text: "Hello", style: TextStyle(font: .body))).fontFamily == nil)
    }

    @Test("Windows looks for characters in the font of that name, and then in the usual one")
    func familiesOnWindows() {
        #expect(WinUI3StyleRenderer.fluentFontFamily(for: Font.custom("Fira Sans", size: 15)) == "Fira Sans, Segoe UI Variable")
        #expect(WinUI3StyleRenderer.fluentFontFamily(for: Font.custom("Menlo", size: 15).monospaced()) == "Menlo, Cascadia Mono")
        #expect(WinUI3StyleRenderer.fluentFontFamily(for: Font.body) == "Segoe UI Variable")
        #expect(WinUI3StyleRenderer.fluentFontFamily(for: Font.custom("", size: 15)) == "Segoe UI Variable")
    }
}
