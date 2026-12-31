#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Testing
@testable import TepCore
@testable import TepGTK

extension GTK4LiveBackendTests {
    @Test("Small capitals are narrower, and leading and line spacing move lines apart")
    func fontDetails() async throws {
        let backend = GTK4AdwaitaBackend()
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        let lines = "A\nB\nC", body = Font.body
        reconciler.mount(VStack {
            Text(verbatim: "abc").font(.system(size: 30))
            Text(verbatim: "abc").font(.system(size: 30).lowercaseSmallCaps())
            Text(verbatim: "abc").font(.system(size: 30).uppercaseSmallCaps())
            Text(verbatim: "ABC").font(.system(size: 30))
            Text(verbatim: "ABC").font(.system(size: 30).uppercaseSmallCaps())
            Text(verbatim: "") + Text(verbatim: "ABC").font(.system(size: 30).smallCaps())
            Text(verbatim: lines).font(body)
            Text(verbatim: lines).font(body.leading(.loose))
            Text(verbatim: lines).font(body.leading(.tight))
            Text(verbatim: lines).font(body).lineSpacing(8)
        })
        await backend.withLiveTestWindow(width: 400, height: 700) {
            let sizes = backend.liveWidgets.filter { $0.value.kind == .text }.keys.sorted { $0.rawValue < $1.rawValue }.map { backend.liveSize(of: $0) }
            guard sizes.count == 10 else { Issue.record("\(sizes)"); return }
            let (width, height) = (sizes.map(\.width), sizes.map(\.height))
            #expect(width[1] < width[0] && width[2] == width[0] && width[4] < width[3] && width[5] == width[4], "\(width)")
            #expect(height[7] > height[6] && height[8] < height[6] && abs(height[9] - height[6] - 24) <= 3, "\(height)")
        }
    }
}
#endif
