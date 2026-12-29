#if !canImport(AppKit) && !canImport(UIKit)
import SwiftUI
import Testing

/// `NSColor` and `UIColor` are both there on other platforms, with many names in common.
@Suite("Colors of UIKit and AppKit")
struct PlatformColorTests {
    @Test("Color takes them by their names alone")
    func names() {
        #expect(Color(.systemRed) == Color(uiColor: .systemRed) && Color(.systemRed) == Color(nsColor: .systemRed))
        #expect(Color(.black.withAlphaComponent(0.2)) == Color.black.opacity(0.2))
        #expect(Color(.red) == .red && Color(.clear) == .clear)
        // Only one of the two has these.
        #expect(Color(.systemBackground) == Color(uiColor: .systemBackground))
        #expect(Color(.windowBackgroundColor) == Color(nsColor: .windowBackgroundColor))
        #expect(Color(NSColor.selectedTextBackgroundColor) == Color.accentColor.opacity(0.3))
    }
}
#endif
