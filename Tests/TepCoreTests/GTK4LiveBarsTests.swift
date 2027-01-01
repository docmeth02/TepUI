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
    var added = 0
    var query = ""
    var selection: TextSelection?
    var placement = AdaptableTabBarPlacement.automatic
    var alignment = ToolbarTitleAlignment.leading
}

private struct LibraryView: View {
    @Bindable var shown: Shown

    var body: some View {
        TabView(selection: $shown.tab) {
            Tab("Home", systemImage: "house", value: 0) { Color.blue }
            TabSection("Library") {
                Tab("Songs", systemImage: "music.note", value: 1) { Color.green }
            }
            .sectionActions { Button("Add") { shown.added += 1 } }
            Tab("About", systemImage: "info", value: 2) { Color.red }
        }
        .tabViewSidebarHeader { Text("Header").frame(maxWidth: .infinity) }
        .tabViewSidebarFooter { Text("Footer") }
        .tabViewSidebarBottomBar { Text("Bottom") }
        .defaultAdaptableTabBarPlacement(shown.placement)
    }
}

private struct PageView: View {
    @Bindable var shown: Shown

    var body: some View {
        NavigationStack {
            Text("found").searchable(text: $shown.query)
                .searchSelection($shown.selection)
                .searchToolbarBehavior(.minimize)
                .navigationTitle("Title")
                .toolbarTitleAlignment(shown.alignment)
                .toolbarTitleMenu { Button("Rename") {} }
        }
    }
}

private struct ColumnView: View {
    let shown: Shown

    var body: some View {
        NavigationSplitView {
            List { Text("side") }
        } detail: {
            VStack(spacing: 0) {
                if shown.tab == 0 {
                    Color.blue.accessibilityIdentifier("plain")
                } else {
                    Color.green.accessibilityIdentifier("with toolbar")
                        .toolbar { Button("Act") {}.accessibilityIdentifier("act") }
                }
            }
            .navigationTitle("Title")
        }
    }
}

extension GTK4LiveBackendTests {
    @MainActor
    private func widgets(_ backend: GTK4AdwaitaBackend, _ kind: WidgetKind) -> [WidgetHandle] {
        backend.liveWidgets.filter { $0.value.kind == kind }.map(\.key)
    }

    @MainActor
    private func settle(_ reconciler: Reconciler) async {
        for _ in 0..<20 {
            GTK4MainQueueBridge.iteratePendingMainLoopEvents()
            reconciler.flushIfNeeded()
            try? await Task.sleep(for: .milliseconds(17))
        }
    }

    @Test("A column has one bar, whether what is in it brings a toolbar or not, also when that changes")
    func liveBarOfAColumn() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), shown = Shown()
        shown.tab = 1
        reconciler.mount(ColumnView(shown: shown))
        defer { reconciler.unmount() }
        @MainActor func place(_ name: String) -> CGRect? {
            backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == name }.map { backend.livePlace(of: $0.key) }
        }
        await backend.withLiveTestWindow(width: 700, height: 400) {
            await settle(reconciler)
            let top = place("with toolbar")?.minY ?? 0
            #expect(top > 20)
            #expect(place("act").map { $0.maxY <= top } == true)

            shown.tab = 0
            await settle(reconciler)
            #expect(place("plain")?.minY == top)

            shown.tab = 1
            await settle(reconciler)
            #expect(place("with toolbar")?.minY == top)
            #expect(place("act").map { $0.maxY <= top } == true)
        }
    }

    @Test("A sidebar of tabs has titles, actions and views around its tabs, and a tab bar has none")
    func liveTabSidebar() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), shown = Shown()
        reconciler.mount(LibraryView(shown: shown))
        defer { reconciler.unmount() }
        let tabs = try #require(widgets(backend, .tabView).first)
        @MainActor func text(_ text: String) -> WidgetHandle? {
            widgets(backend, .text).first { backend.liveLabelText(for: $0) == text }
        }
        await backend.withLiveTestWindow(width: 700, height: 400) {
            await settle(reconciler)
            #expect((0..<3).map { backend.liveTabSectionTitle(for: tabs, at: $0) } == ["", "Library", ""])
            let places = [text("Header"), widgets(backend, .button).first, text("Footer"), text("Bottom")]
                .map { $0.map(backend.livePlace(of:)) ?? .zero }
            #expect(places.map(\.minY) == places.map(\.minY).sorted(), "\(places)")
            #expect(places.allSatisfy { $0.minX >= 12 }, "\(places)")
            let page = widgets(backend, .color).map(backend.livePlace(of:)).first ?? .zero
            #expect(page.width > 400 && page.height > 380, "\(page)")
            #expect(places[3].maxY > 380, "\(places)")
            #expect(places.allSatisfy { $0.width > 0 && $0.maxX < 260 }, "\(places)")
            if let button = widgets(backend, .button).first { backend.emitNativeClick(for: button) }
            #expect(shown.added == 1)
            backend.emitNativeTabSelect(for: tabs, index: 1)
            await settle(reconciler)
            #expect(shown.tab == 1)
            #expect(backend.liveTabSectionTitle(for: tabs, at: 1) == "Library")
            #expect(text("Header").map { backend.livePlace(of: $0).width > 0 } == true)
            shown.placement = .tabBar
            await settle(reconciler)
            #expect(backend.liveTabViewIsSidebar(for: tabs) == false)
            #expect(text("Header") == nil)
            shown.placement = .automatic
            await settle(reconciler)
            #expect(text("Bottom").map { backend.livePlace(of: $0).maxY > 380 } == true)
        }
    }

    @Test("The app hears when animations are turned off, until its window is closed")
    func liveAccessibilitySettings() async {
        struct Calm: View {
            @Environment(\.accessibilityReduceMotion) var isCalm
            var body: some View { Text(isCalm ? "calm" : "lively") }
        }
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        tepui_settings_set_animations(1) // the harness turns them off
        reconciler.mount(Calm())
        let observer = GTK4ColorSchemeObserver(reconciler: reconciler)
        func text() -> String? { backend.liveWidgets.values.compactMap(\.properties.text).first }
        #expect(text() == "lively")
        tepui_settings_set_animations(0)
        #expect(text() == "calm")
        await settle(reconciler)
        observer.stop()
        tepui_settings_set_animations(1)
        #expect(text() == "calm")
        reconciler.setAccessibility([])
        reconciler.unmount()
    }

    @Test("A page of a navigation has all the room, and what doesn't fill it is in the middle")
    func liveNavigationPageRoom() async {
        for isColor in [true, false] {
            let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
            guard backend.isLiveDisplayActive else { return }
            let reconciler = Reconciler(backend: backend)
            reconciler.mount(NavigationStack { if isColor { Color.red.navigationTitle("Title") } else { Text("Hello").navigationTitle("Title") } })
            defer { reconciler.unmount() }
            await backend.withLiveTestWindow(width: 400, height: 300) {
                await settle(reconciler)
                let place = widgets(backend, isColor ? .color : .text).first.map(backend.livePlace(of:)) ?? .zero
                if isColor {
                    #expect(place.width == 400 && place.height > 230, "\(place)")
                } else {
                    #expect(place.width < 200 && abs(place.midX - 200) < 3 && abs(place.midY - 173) < 6, "\(place)")
                }
            }
        }
    }

    @Test("A click on a title opens its menu, titles can lead, and a small search field is a button until it is used")
    func liveTitleAndSearch() async throws {
        let mouse = "/usr/bin/xdotool"
        try #require(FileManager.default.isExecutableFile(atPath: mouse), "install xdotool")
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend), shown = Shown()
        reconciler.mount(PageView(shown: shown))
        defer { reconciler.unmount() }
        let stack = try #require(widgets(backend, .navigationStack).first)
        let field = try #require(widgets(backend, .searchBar).first)
        await backend.withLiveTestWindow(width: 500, height: 300) {
            await settle(reconciler)
            #expect(backend.liveSearchIsButton(field))
            #expect(backend.liveTitle(of: stack).place.minX < 60, "\(backend.liveTitle(of: stack))")
            shown.alignment = .center
            await settle(reconciler)
            let place = backend.liveTitle(of: stack).place
            #expect(abs(place.midX - 250) < 40, "\(place)")
            for _ in 0..<4 where !backend.liveTitle(of: stack).isMenuOpen {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: mouse)
                process.arguments = "mousemove \(Int(place.midX)) \(Int(place.midY)) sleep 0.1 click 1".split(separator: " ").map(String.init)
                try? process.run()
                await settle(reconciler)
            }
            #expect(backend.liveTitle(of: stack).isMenuOpen)

            for _ in 0..<4 where backend.liveSearchIsButton(field) {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: mouse)
                process.arguments = "key Escape sleep 0.2 key ctrl+f".split(separator: " ").map(String.init)
                try? process.run()
                await settle(reconciler)
            }
            #expect(!backend.liveSearchIsButton(field))
            shown.query = "pears"
            await settle(reconciler)
            backend.selectLiveText(of: field, 1..<3)
            await settle(reconciler)
            let start = shown.query.index(after: shown.query.startIndex)
            #expect(shown.selection == TextSelection(range: start..<shown.query.index(start, offsetBy: 2)))
        }
    }

    @Test("A bar's text is for the bar's color, and radio buttons can be side by side")
    func barTextAndRadios() async throws {
        let blue = Color(red: 0, green: 0, blue: 0.4), green = Color(red: 0, green: 1, blue: 0)
        let picker = Picker("", selection: .constant(0)) {
            Text("One").tag(0)
            Text("Two").tag(1)
        }
        .pickerStyle(.radioGroup).horizontalRadioGroupLayout().navigationTitle("MMMMMMMM")
        @MainActor func shown(_ page: some View) async -> (bar: Set<Int>, radios: CGSize?)? {
            let backend = GTK4AdwaitaBackend()
            guard backend.isLiveDisplayActive else { return nil }
            let reconciler = Reconciler(backend: backend)
            reconciler.mount(NavigationStack { page })
            var found: Set<Int> = [], size: CGSize?
            await backend.withLiveTestWindow(width: 400, height: 300) {
                for _ in 0..<12 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
                let stack = backend.liveWidgets.first { $0.value.kind == .navigationStack }!.key
                for x in 0..<80 { for y in 0..<20 { if let color = backend.liveColor(of: stack, x: 0.3 + Double(x) / 200, y: Double(y) / 130) { found.insert(color) } } }
                size = backend.liveSize(of: backend.liveWidgets.first { $0.value.kind == .picker }!.key)
            }
            reconciler.unmount()
            return (found, size)
        }
        guard let light = await shown(picker.toolbarBackground(blue, for: .navigationBar).toolbarColorScheme(.dark, for: .navigationBar)) else { return }
        #expect(light.bar.contains(0xFFFFFF) && light.bar.contains(0x000066), "white on blue: \(light.bar.count) colors")
        if let size = light.radios { #expect(size.width > size.height * 2, "one row: \(size)") }
        let own = await shown(picker.toolbarBackground(blue, for: .navigationBar).toolbarForegroundStyle(green, for: .navigationBar))
        #expect(own?.bar.contains(0x00FF00) == true, "the title is green")
        // Without a color of the bar's own, the text stays readable on the window's.
        let plain = await shown(picker.toolbarColorScheme(.dark, for: .navigationBar))
        #expect(plain?.bar.contains { $0 >> 16 < 0x60 } == true, "the title stays dark")
    }

    @Test("A page can hide the bar of tabs above it, and a sidebar of tabs stays")
    func hiddenTabBar() async throws {
        struct Page: View {
            let shown: Shown
            var body: some View {
                @Bindable var shown = shown
                TabView(selection: $shown.tab) {
                    Tab("Home", systemImage: "house", value: 0) {
                        NavigationStack {
                            NavigationLink("Open") { Text("Detail").toolbar(.hidden, for: .tabBar) }.navigationTitle("Home")
                        }
                    }
                    Tab("Film", systemImage: "film", value: 1) { Text("Film").toolbar(.hidden, for: .tabBar) }
                }
            }
        }
        for isSidebar in [false, true] {
            let backend = GTK4AdwaitaBackend(), shown = Shown()
            guard backend.isLiveDisplayActive else { return }
            let reconciler = Reconciler(backend: backend)
            reconciler.mount(isSidebar ? AnyView(Page(shown: shown).tabViewStyle(.sidebarAdaptable)) : AnyView(Page(shown: shown).tabViewStyle(.tabBarOnly)))
            await backend.withLiveTestWindow(width: 500, height: 300) {
                @MainActor func settle() async {
                    for _ in 0..<10 {
                        GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                        reconciler.flushIfNeeded()
                        try? await Task.sleep(for: .milliseconds(17))
                    }
                }
                @MainActor func hasBar() -> Bool { backend.tabSwitcherBoxes.values.contains { gtk_widget_get_mapped($0) != 0 } }
                await settle()
                #expect(hasBar())
                let link = backend.liveWidgets.first { $0.value.kind == .navigationLink || $0.value.properties.title == "Open" }!.key
                backend.emitNativeClick(for: link)
                await settle()
                #expect(backend.liveWidgets.values.contains { $0.properties.text == "Detail" })
                #expect(hasBar() == isSidebar, "on the page that was opened")
                let stack = backend.liveWidgets.first { $0.value.kind == .navigationStack }!.key
                backend.emitNativeNavStackBack(for: stack)
                await settle()
                #expect(hasBar(), "back on the first page")
                shown.tab = 1
                await settle()
                #expect(hasBar() == isSidebar, "on the other tab")
                shown.tab = 0
                await settle()
                #expect(hasBar())
            }
            reconciler.unmount()
        }
    }

    @Test("A window can do without its title bar, and keeps its buttons unless it is plain")
    func windowsWithoutTitleBar() async throws {
        #expect(GTK4AdwaitaBackend(enableLiveDisplay: true).isLiveDisplayActive)
        let window = try #require(tepui_adw_window_new(nil, "Clock", 300, 200))
        defer { tepui_test_window_close(window) }
        let content = try #require(gtk_label_new("12:00"))
        gtk_widget_set_vexpand(content, 1)
        tepui_adw_window_set_managed_content(window, "Clock", content, 0)
        tepui_window_present(window)
        func top() async throws -> Double {
            for _ in 0..<30 { try await Task.sleep(for: .milliseconds(20)); GTK4MainQueueBridge.iteratePendingMainLoopEvents() }
            var place = graphene_rect_t()
            #expect(gtk_widget_compute_bounds(content, window, &place) != 0)
            return Double(place.origin.y)
        }
        #expect(try await top() > 20)
        let buttons = try #require(tepui_find_window_controls(window))
        for (kind, isAtTop, hasButtons) in [(1, true, true), (2, true, false), (0, false, true)] {
            tepui_window_set_title_bar(window, Int32(kind))
            #expect(try await (top() < 1) == isAtTop, "\(kind)")
            #expect((gtk_widget_get_mapped(buttons) != 0) == hasButtons, "\(kind)")
        }
    }
}
#endif
