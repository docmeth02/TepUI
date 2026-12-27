#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

@Suite("A small app on Linux", .serialized)
@MainActor
struct GTK4LiveSampleTests {
    @Test("Columns with a spacer on top stand on the bottom of a row")
    func liveColumnsStandOnBottom() async throws {
        let backend = GTK4AdwaitaBackend()
        let reconciler = Reconciler(backend: backend)
        let view = GeometryReader { space in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach([20, 100], id: \.self) { height in
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 4).fill(Color.red.opacity(0.5)).frame(height: Double(height)).accessibilityIdentifier("bar\(height)")
                        Text("\(height)").font(.caption).accessibilityIdentifier("text\(height)")
                    }
                    .frame(maxWidth: .infinity)
                }
                Text("low").accessibilityIdentifier("low").frame(maxWidth: .infinity)
            }
        }
        .frame(height: 180)
        reconciler.mount(view); defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 400, height: 300) {
            for _ in 0..<12 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
            }
            @MainActor func place(_ name: String) -> CGRect {
                backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == name }.map { backend.livePlace(of: $0.key) } ?? .zero
            }
            #expect(place("bar20").height == 20 && place("bar100").height == 100)
            #expect(place("bar20").maxY == place("bar100").maxY && place("text20").maxY == 180, "\(place("bar20")) \(place("bar100")) \(place("text20"))")
            #expect(place("low").maxY == 180, "\(place("low"))")
        }
    }

    private struct Rows: View {
        @State var count = 7
        var body: some View {
            List {
                Label("a", systemImage: "star").badge(count).accessibilityIdentifier("label")
                Text("b").badge(count).accessibilityIdentifier("text")
                Button("Clear", systemImage: "plus") { count = 0 }.accessibilityIdentifier("clear")
            }
        }
    }

    @Test("A list row shows its badge at its end, and a button its symbol")
    func liveRowBadges() async throws {
        let backend = GTK4AdwaitaBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Rows())
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 400, height: 300) {
            @MainActor func settle() async {
                for _ in 0..<12 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            await settle()
            @MainActor func handle(_ name: String) -> WidgetHandle? {
                backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == name }?.key
            }
            guard let label = handle("label"), let text = handle("text"), let clear = handle("clear") else { Issue.record("no rows"); return }
            #expect(backend.liveRowBadge(of: label) == "7" && backend.liveRowBadge(of: text) == "7" && backend.liveRowBadge(of: clear) == "")
            #expect(backend.liveSize(of: clear).width > 0)
            backend.emitNativeClick(for: clear)
            await settle()
            #expect(backend.liveRowBadge(of: label) == "" && backend.liveRowBadge(of: text) == "")
        }
    }
}
#endif
