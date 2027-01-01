import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore
@testable import TepWinUI

@MainActor
@Suite("Small capitals, leading and the language of a text")
struct FontDetailTests {
    private func text(_ view: some View) throws -> WidgetDescriptor {
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(view)
        let found = backend.findWidgets { $0.descriptor.kind == .text }.first
        return try #require(found).descriptor
    }

    @Test("Small capitals of a font reach the hosts")
    func capitals() throws {
        #expect(Font.body.lowercaseSmallCaps().uppercaseSmallCaps() == Font.body.smallCaps())
        #expect(Font.body.smallCaps(false) == .body)
        let whole = try text(Text("Abc").font(.body.lowercaseSmallCaps()))
        #expect(try wired(whole).smallCaps == "small-caps")
        #expect(WinUIWidgetPayload(descriptor: whole).smallCaps == "small-caps")
        let part = try text(Text("a") + Text("b").font(.body.smallCaps()))
        #expect(try wired(part).textRuns?.map(\.smallCaps) == [nil, "all-small-caps"])
    }

    @Test("Leading adds to the space between lines, except in fonts with a size of their own")
    func leading() throws {
        #expect(try wired(text(Text("a").font(.body.leading(.loose)))).lineSpacing == 2)
        #expect(try wired(text(Text("a").font(.body.leading(.tight)))).lineSpacing == -2)
        #expect(try wired(text(Text("a").font(.body.leading(.loose)).lineSpacing(3))).lineSpacing == 5)
        #expect(try wired(text(Text("a").font(.system(size: 40).leading(.loose)))).lineSpacing == nil)
    }

    @Test("A text's own language counts more than that of the view around it")
    func language() throws {
        let japanese = Locale.Language(identifier: "ja")
        #expect(try wired(text(VStack { Text("直") }.typesettingLanguage(japanese))).textRuns?.first?.language?.hasPrefix("ja") == true)
        #expect(try wired(text(VStack { Text("直").typesettingLanguage(.init(identifier: "zh")) }.typesettingLanguage(japanese)))
            .textRuns?.first?.language?.hasPrefix("zh") == true)
        #expect(try wired(text(Text("直").typesettingLanguage(japanese, isEnabled: false))).textRuns == nil)
    }

    @Test("What is in a popover can keep it one in a narrow window")
    func popover() throws {
        func keeps(_ adaptation: PresentationAdaptation) throws -> Bool? {
            try wired(text(Text("a").presentationCompactAdaptation(adaptation))).keepsPopover
        }
        #expect(try keeps(.popover) == true)
        #expect(try keeps(.none) == true)
        #expect(try keeps(.sheet) == nil)
    }
}
