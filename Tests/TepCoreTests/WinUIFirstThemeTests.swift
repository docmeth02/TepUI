import Foundation
@testable import TepCore
@testable import TepWinUI
import Testing

/// A window's first views are built once, in the theme that they are shown in.
@Suite("WinUI: the theme of a window that opens")
@MainActor
struct WinUIFirstThemeTests {
    final class Seen { var schemes: [ColorScheme] = [] }

    private struct Page: View {
        let seen: Seen
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            seen.schemes.append(scheme)
            return Text("Page")
        }
    }

    @Test("The host tells it before the first window")
    func beforeTheFirstWindow() {
        let registry = TepWinUISessionRegistry()
        #expect(registry.setColorSchemeJSON(sessionID: 0, isDark: true) == nil)
        let seen = Seen()
        let id = registry.createSession { Page(seen: seen) }
        #expect(seen.schemes == [.dark])
        _ = registry.setColorSchemeJSON(sessionID: id, isDark: true)
        #expect(seen.schemes == [.dark])
        _ = registry.setColorSchemeJSON(sessionID: id, isDark: false)
        #expect(seen.schemes == [.dark, .light])
        let later = Seen()
        let second = registry.createSession { Page(seen: later) }
        #expect(later.schemes == [.light])
        for id in [id, second] { registry.destroySession(id: id) }
    }

    @Test("A window that prefers a theme starts in that one")
    func preferred() {
        let registry = TepWinUISessionRegistry()
        _ = registry.setColorSchemeJSON(sessionID: 0, isDark: true)
        let seen = Seen()
        let id = registry.createSession { Page(seen: seen).preferredColorScheme(.light) }
        #expect(seen.schemes.last == .light)
        registry.destroySession(id: id)
    }
}
