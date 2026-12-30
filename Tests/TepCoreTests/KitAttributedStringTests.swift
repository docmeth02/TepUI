#if !canImport(Darwin)
import Foundation
import Testing
import TepCore

@Suite("Attributed strings of UIKit and AppKit")
struct KitAttributedStringTests {
    @Test("Their attributes are those of the text")
    func attributes() throws {
        let paragraph = try #require(NSParagraphStyle.default.mutableCopy() as? NSMutableParagraphStyle)
        paragraph.lineBreakMode = .byTruncatingTail
        let string = NSMutableAttributedString(string: "Größe 👍🏽 ", attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.red, .paragraphStyle: paragraph,
        ])
        string.append(NSAttributedString(string: "link", attributes: [
            .font: UIFont.systemFont(ofSize: 20), .backgroundColor: UIColor.blue, .kern: 2, .baselineOffset: 1.5,
            .underlineStyle: NSUnderlineStyle.single.rawValue, .link: "https://example.com",
        ]))
        string.addAttribute(.strikethroughStyle, value: 1, range: NSRange(location: 0, length: 2))

        let text = AttributedString(string), runs = Array(text.runs)
        #expect(String(text.characters) == "Größe 👍🏽 link")
        try #require(runs.count == 3)
        #expect(runs[0].strikethroughStyle == .single && runs[1].strikethroughStyle == nil)
        #expect(runs[1].font == Font(NSFont.systemFont(ofSize: 11, weight: .bold)) && runs[1].foregroundColor == Color(NSColor.red))
        #expect(runs[2].font == Font(UIFont.systemFont(ofSize: 20)) && runs[2].backgroundColor == Color(UIColor.blue))
        #expect(runs[2].kern == 2 && runs[2].baselineOffset == 1.5 && runs[2].underlineStyle == .single)
        #expect(runs[2].link == URL(string: "https://example.com"))
        #expect((string.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.lineBreakMode == .byTruncatingTail)
    }
}
#endif
