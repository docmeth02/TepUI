#if os(Linux) && canImport(CGTK4Adwaita)
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

extension GTK4LiveBackendTests {
    @Test("containerRelativeFrame goes by the detail column beside a sidebar, with and without a stack in it, and by the sidebar", arguments: ["stack", "detail", "sidebar"])
    func livePageSizes(in column: String) async throws {
        struct Half: View {
            var body: some View {
                Color.red.frame(height: 10).containerRelativeFrame(.horizontal) { width, _ in width / 2 }.accessibilityIdentifier("half")
            }
        }
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(NavigationSplitView {
            if column == "sidebar" { Half() } else { Text("side") }
        } detail: {
            switch column {
            case "stack": NavigationStack { Half() }
            case "detail": Half()
            default: Text("detail")
            }
        })
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 1000, height: 400) {
            for _ in 0..<60 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
            }
            guard let half = backend.liveWidgets.first(where: { $0.value.properties.accessibilityIdentifier == "half" })?.key else {
                Issue.record("not shown")
                return
            }
            let place = backend.livePlace(of: half)
            if column == "sidebar" {
                // In the middle of a column that starts at the window's left edge.
                #expect(place.width > 60 && place.width < 250 && abs(place.midX - place.width) < 4, "\(place)")
                return
            }
            // In the middle of a column that ends at the window's right edge, and half as wide.
            #expect(place.width > 250 && place.width < 450, "\(place)")
            #expect(abs((1000 - place.midX) * 2 - place.width * 2) < 4, "\(place)")
        }
    }
}
#endif
