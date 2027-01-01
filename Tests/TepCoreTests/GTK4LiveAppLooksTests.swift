#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

@Observable
@MainActor
private final class Shown {
    var tab = 0
    var more = false
}

/// What the small apps in Tests/Apps turned up.
extension GTK4LiveBackendTests {
    @Test("A symbol that GNOME's theme has nothing fitting for has an icon of its own")
    func ownSymbolIcons() throws {
        let session = GTK4HarnessSession(title: "Icons", width: 300, height: 200)
        defer { session.close() }
        guard session.backend.isLiveDisplayActive else { return }
        let names = ["chart.bar", "chart.pie", "trophy.fill", "cart", "tag"].map(GTK4AdwaitaBackend.freedesktopIconName)
        #expect(names.allSatisfy { $0.hasPrefix("tepui-") } && Set(names).count == names.count, "\(names)")
        #expect(GTK4AdwaitaBackend.freedesktopIconName(for: "trash") == "user-trash-symbolic")
        session.mountAndPresent(Image(systemName: "chart.bar").font(.system(size: 80)).foregroundStyle(.red))
        let image = try #require(session.backend.liveWidgets.first { $0.value.kind == .image }?.key)
        let colors = (0..<20).flatMap { x in
            (0..<20).map { y in session.backend.liveColor(of: image, x: (Double(x) + 0.5) / 20, y: (Double(y) + 0.5) / 20) ?? -1 }
        }
        #expect(Set(colors).count > 1) // drawn, and not all of the room
    }

    @Test("A page with only a least size fills its sheet")
    func leastSizeInSheet() throws {
        let session = GTK4HarnessSession(title: "LeastSize", width: 900, height: 700)
        defer { session.close() }
        guard session.backend.isLiveDisplayActive else { return }
        session.mountAndPresent(Text(verbatim: "base").sheet(isPresented: .constant(true)) {
            NavigationStack { Form { Text(verbatim: "row") }.navigationTitle("Page") }.frame(minWidth: 200, minHeight: 150)
        })
        session.pump(ticks: 40)
        let form = try #require(session.backend.liveWidgets.first { $0.value.kind == .form }?.key)
        let size = session.backend.liveSize(of: form)
        #expect(size.width > 300 && size.height > 300, "\(size)")
    }

    @Test("A drawn view and a stack with a label have a role that can have a name")
    func rolesOfLabelledViews() throws {
        let session = GTK4HarnessSession(title: "Roles", width: 400, height: 300)
        defer { session.close() }
        let backend = session.backend
        guard backend.isLiveDisplayActive else { return }
        session.mountAndPresent(VStack {
            Capsule().frame(width: 50, height: 10).accessibilityLabel("Travel bar")
            HStack { Text(verbatim: "a"); Text(verbatim: "b") }.accessibilityLabel("Both")
        })
        func role(_ label: String) throws -> GtkAccessibleRole {
            let handle = try #require(backend.liveWidgets.first { $0.value.properties.accessibilityLabel == label }?.key)
            return tepui_test_accessible_role(backend.nativePointers[handle])
        }
        #expect(try role("Travel bar") == GTK_ACCESSIBLE_ROLE_IMG)
        #expect(try role("Both") == GTK_ACCESSIBLE_ROLE_GROUP)
    }

    @Test("Beside a sidebar of tabs, the bar of the page that shows is the window's")
    func tabsWithStacksHaveOneBar() throws {
        struct Pages: View {
            @Bindable var shown: Shown
            var body: some View {
                TabView(selection: $shown.tab) {
                    Tab("One", systemImage: "star", value: 0) { NavigationStack { Text(verbatim: "1").navigationTitle("First") } }
                    Tab("Two", systemImage: "star", value: 1) { NavigationStack { Text(verbatim: "2").navigationTitle("Second") } }
                    Tab("Three", systemImage: "star", value: 2) { Text(verbatim: "3") }
                }
            }
        }
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        backend.managesWindowChrome = true
        var changes: [Bool] = []
        backend.onRootChanged = { _ in changes.append(backend.rootContainsNavigationChrome()) }
        let reconciler = Reconciler(backend: backend), shown = Shown()
        reconciler.mount(Pages(shown: shown))
        defer { reconciler.unmount() }
        func shows(_ tab: Int) {
            shown.tab = tab
            for _ in 0..<3 { reconciler.flushIfNeeded(); GTK4MainQueueBridge.iteratePendingMainLoopEvents() }
        }
        #expect(backend.rootContainsNavigationChrome())
        #expect(backend.liveSidebarHasBar)
        shows(1)
        #expect(backend.rootContainsNavigationChrome() && backend.liveSidebarHasBar)
        shows(2) // no bar of its own: the window has one
        #expect(!backend.rootContainsNavigationChrome() && !backend.liveSidebarHasBar)
        #expect(changes.last == false)
        shows(0)
        #expect(backend.rootContainsNavigationChrome() && backend.liveSidebarHasBar)
        #expect(changes.last == true)
    }

    @Test("Rows beside the sections of a form are on cards, and keep their place as rows come and go")
    func looseRowsOfForm() throws {
        struct Options: View {
            var shown: Shown
            var body: some View {
                Form {
                    Text(verbatim: "first")
                    if shown.more { Text(verbatim: "second") }
                    Section("Middle") { Text(verbatim: "in") }
                    Text(verbatim: "last")
                }
            }
        }
        let session = GTK4HarnessSession(title: "Loose", width: 600, height: 600), shown = Shown()
        defer { session.close() }
        let backend = session.backend
        guard backend.isLiveDisplayActive else { return }
        session.mountAndPresent(Options(shown: shown))
        func top(_ text: String) throws -> Double {
            let handle = try unwrapped(backend.liveWidgets.first { $0.value.properties.text == text }?.key)
            #expect(tepui_test_is_on_card(backend.nativePointers[handle]) != 0, "\(text)")
            let place = session.bounds(of: handle)
            return try unwrapped(place?.origin.y)
        }
        #expect(try top("first") < top("in"))
        #expect(try top("in") < top("last"))
        shown.more = true
        session.pump(ticks: 20)
        #expect(try top("first") < top("second"))
        #expect(try top("second") < top("in"))
        #expect(try top("in") < top("last"))
        shown.more = false
        session.pump(ticks: 20)
        #expect(try top("first") < top("in"))
    }
}
#endif
