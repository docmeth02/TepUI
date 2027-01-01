import Testing
@testable import TepCore

@Suite("Fonts by name")
@MainActor
struct FontFamilyTests {
    @Test("A font with an empty name is the usual one")
    func emptyName() {
        func face(_ font: Font) -> String? { TextRun(TextPiece(text: "Hello", style: TextStyle(font: font))).face?.family }
        #expect(face(.custom("Fira Sans", size: 15)) == "Fira Sans")
        #expect(face(.custom("", size: 15)) == nil && face(.body) == nil)
    }
}
