@testable import TepAndroid
@testable import TepCore
import Testing

@MainActor
@Suite("Accessibility children")
struct AccessibleChildrenTests {
    @Test("A screen reader can use a button among them, and touches can't")
    func button() throws {
        final class Log { var clicks = 0 }
        let log = Log(), backend = ComposeBackend(), reconciler = Reconciler(backend: backend)
        reconciler.mount(Color.blue.accessibilityChildren { Button("Cell") { log.clicks += 1 } })
        let button = try #require(backend.liveWidgets.first { $0.value.properties.title == "Cell" }?.key)
        backend.dispatchClick(handle: button)
        #expect(log.clicks == 0)
        backend.hasScreenReader = true
        backend.dispatchClick(handle: button)
        #expect(log.clicks == 1)
    }
}
