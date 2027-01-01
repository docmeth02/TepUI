#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

// Tests with a window are all in one suite, which runs them one by one: the screen has one mouse and one focus.
extension GTK4LiveBackendTests {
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
                Text("b").badge(count).badgeProminence(count == 7 ? .increased : .decreased).accessibilityIdentifier("text")
                Button("Less") { count = 5 }.accessibilityIdentifier("less")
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
            @MainActor func looks(_ row: WidgetHandle) -> [Bool] {
                ["dim-label", "tepui-loud-badge", "tepui-quiet-badge"].map { backend.liveRowBadge(of: row, hasClass: $0) }
            }
            #expect(looks(label) == [true, false, false] && looks(text) == [false, true, false], "badgeProminence")
            if let less = handle("less") { backend.emitNativeClick(for: less) }
            await settle()
            #expect(backend.liveRowBadge(of: text) == "5" && looks(label) == [true, false, false] && looks(text) == [false, false, true])
            backend.emitNativeClick(for: clear)
            await settle()
            #expect(backend.liveRowBadge(of: label) == "" && backend.liveRowBadge(of: text) == "")
        }
    }

    /// The item is above or below the view that hides its bar.
    private struct BottomBars: View {
        @State var hides = [false, false]
        var body: some View {
            HStack {
                NavigationStack {
                    Button("First") { hides[0].toggle() }.accessibilityIdentifier("first")
                        .toolbar { ToolbarItem(placement: .bottomBar) { Text("a") } }
                        .toolbar(hides[0] ? .hidden : .automatic, for: .bottomBar)
                }
                NavigationStack {
                    Button("Second") { hides[1].toggle() }.accessibilityIdentifier("second")
                        .toolbar(hides[1] ? .hidden : .automatic, for: .bottomBar)
                        .navigationTitle("Two")
                        .toolbar { ToolbarItem(placement: .bottomBar) { Text("b") } }
                }
            }
        }
    }

    @Test("toolbar(.hidden, for: .bottomBar) takes away the bar of its page, and no other's")
    func liveHiddenBottomBars() async throws {
        let backend = GTK4AdwaitaBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(BottomBars())
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 600, height: 300) {
            @MainActor func press(_ name: String?) async -> [Int?] {
                if let button = backend.liveWidgets.first(where: { name != nil && $0.value.properties.accessibilityIdentifier == name })?.key {
                    backend.emitNativeClick(for: button)
                }
                for _ in 0..<8 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
                let bars = backend.liveWidgets.filter { $0.value.kind == .toolbar }.keys.sorted { $0.rawValue < $1.rawValue }
                return bars.map { backend.liveToolbarBottomCount(for: $0) }
            }
            #expect(await press(nil) == [1, 1])
            #expect(await press("first") == [0, 1])
            #expect(await press("second") == [0, 0])
            #expect(await press("first") == [1, 0])
            #expect(await press("second") == [1, 1])
        }
    }

    private struct Settings: View {
        @State var isOn = false
        @State var name = ""
        var body: some View {
            Form {
                Section {
                    Toggle(isOn: $isOn) {
                        Text("Sync").accessibilityIdentifier("title")
                        Text("Over Wi-Fi only").accessibilityIdentifier("subtitle")
                    }.accessibilityIdentifier("sync")
                    if isOn { Text("On").accessibilityIdentifier("more") }
                    TextField("Name", text: $name).labelsHidden().accessibilityIdentifier("name")
                } header: {
                    Text("Account").accessibilityIdentifier("header")
                }
                Toggle(isOn: $isOn) { Text("Check").accessibilityIdentifier("check") }.toggleStyle(.checkbox)
            }
        }
    }

    @Test("A section of a form is a boxed list, a click on its row changes the switch, and labels that are views show")
    func liveFormRows() async throws {
        let backend = GTK4AdwaitaBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Settings())
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 400, height: 400) {
            @MainActor func settle() async {
                for _ in 0..<12 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            @MainActor func handle(_ name: String) -> WidgetHandle? {
                backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == name }?.key
            }
            @MainActor func place(_ name: String) -> CGRect { handle(name).map { backend.livePlace(of: $0) } ?? .zero }
            @MainActor func row(_ name: String) -> UnsafeMutablePointer<GtkWidget>? {
                handle(name).flatMap { backend.liveNativePointer(for: $0) }.flatMap { gtk_widget_get_parent($0) }
            }
            await settle()
            #expect(place("title").width > 0 && place("subtitle").minY >= place("title").maxY && place("check").width > 0,
                    "\(place("title")) \(place("subtitle")) \(place("check"))")
            #expect(place("header").height > 0 && place("header").maxY <= place("sync").minY)
            guard let sync = row("sync"), let list = gtk_widget_get_parent(sync), row("name").flatMap({ gtk_widget_get_parent($0) }) == list else {
                Issue.record("the rows are in no list"); return
            }
            #expect(gtk_widget_has_css_class(list, "boxed-list") != 0)
            _ = gtk_widget_activate(sync)
            await settle()
            #expect(place("more").minY > place("sync").minY && place("more").maxY < place("name").maxY, "\(place("more"))")
            #expect(row("more").flatMap { gtk_widget_get_parent($0) } == list)
        }
    }

    private struct Mail: View {
        @State var picked: String? = "In"
        @State var asks = true
        var body: some View {
            NavigationSplitView {
                List(selection: $picked) {
                    Section("Mail") {
                        Text("In").accessibilityIdentifier("in").badge(3).tag("In")
                        Text("Sent").accessibilityIdentifier("sent").tag("Sent")
                    }
                }
                .navigationTitle("Boxes")
            } detail: {
                Text(verbatim: "shows \(picked ?? "-")").accessibilityIdentifier("shown").navigationTitle("Detail")
                    .toolbar { Button("Write", systemImage: "plus") {} }
            }
            .alert("Sure?", isPresented: $asks) { Button("Yes") {} }
        }
    }

    @Test("A sidebar in sections has rows with badges, its window has buttons, and an alert that is there from the start shows in it")
    func liveSidebarFromTheStart() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        backend.managesWindowChrome = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Mail())
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 800, height: 500, hostsDialogs: true) {
            for _ in 0..<40 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
            }
            @MainActor func first(_ matches: (WidgetDescriptor) -> Bool) -> WidgetHandle? { backend.liveWidgets.first { matches($0.value) }?.key }
            guard let alert = first({ $0.kind == .alert }), let split = first({ $0.kind == .navigationSplitView }),
                  let link = first({ $0.kind == .navigationLink && $0.properties.isSelected == true }),
                  let other = first({ $0.kind == .navigationLink && $0.properties.isSelected != true }) else { Issue.record("not all there"); return }
            #expect(backend.liveDialogWidth(of: alert) > 0)
            #expect(backend.liveNativePointer(for: split).map { tepui_has_window_controls($0) != 0 } == true)
            #expect(backend.liveRowBadge(of: link) == "3" && backend.liveRowBadge(of: other) == "")
            #expect(backend.liveSize(of: link).width == backend.liveSize(of: other).width)
            backend.emitNativeClick(for: other)
            reconciler.flushIfNeeded()
            #expect(first { $0.properties.text == "shows Sent" } != nil)
        }
    }
}

private struct Asking: View {
    @State var asks = true
    var body: some View {
        NavigationStack {
            Text("Page").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Leave") {} }
                ToolbarItem(placement: .confirmationAction) { Button("Save") {} }
            }
        }
        .alert("Send it?", isPresented: $asks) {
            Button("Send") {}
            Button("Cancel", role: .cancel) {}
        }
    }
}

extension GTK4LiveBackendTests {
    @Test("Return presses the one button of an alert that goes on, and a bar's confirming button is the suggested one")
    func liveDefaultButtons() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Asking())
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 600, height: 400, hostsDialogs: true) {
            @MainActor func settle() async {
                for _ in 0..<40 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            @MainActor func button(_ title: String) -> WidgetHandle? { backend.liveWidgets.first { $0.value.kind == .button && $0.value.properties.title == title }?.key }
            await settle()
            #expect(button("Save").map { backend.liveWidgetHasCSSClass("suggested-action", for: $0) } == true)
            #expect(button("Leave").map { backend.liveWidgetHasCSSClass("suggested-action", for: $0) } == false)
            let alert = backend.liveWidgets.first { $0.value.kind == .alert }?.key
            #expect(alert.flatMap { backend.liveWindowColor(of: $0) }.map { $0 & 0xFF < 0xF0 } == true)
            #expect(alert.flatMap { backend.liveAlertDefaultResponse(for: $0) } == button("Send").map { "btn-\($0.rawValue)" })
        }
    }
}

private struct Columns: View {
    let hasThree: Bool
    @State var box: String?
    @State var letter: String?

    var body: some View {
        if hasThree {
            NavigationSplitView { boxes } content: {
                List(selection: $letter) { Text("First").tag("First") }.navigationTitle("Letters")
            } detail: { Text(verbatim: "letter \(letter ?? "none")").navigationTitle("Letter") }
        } else {
            NavigationSplitView { boxes } detail: { Text(verbatim: "box \(box ?? "none")").navigationTitle("Box") }
        }
    }

    var boxes: some View { List(selection: $box) { Text("Inbox").tag("Inbox") }.navigationTitle("Boxes") }
}

extension GTK4LiveBackendTests {
    @Test("In a narrow window a split view shows one column, a selection leads on, and back gives it up", arguments: [false, true])
    func liveNarrowColumns(hasThree: Bool) throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Columns(hasThree: hasThree))
        defer { reconciler.unmount() }
        let split = try #require(backend.liveWidgets.first { $0.value.kind == .navigationSplitView }?.key)
        func update() { reconciler.flushIfNeeded(); GTK4MainQueueBridge.iteratePendingMainLoopEvents(); reconciler.flushIfNeeded() }
        func pick(_ title: String) throws {
            func isIn(_ handle: WidgetHandle) -> Bool {
                backend.liveWidgets[handle]?.properties.text == title || backend.children(of: handle).contains(where: isIn)
            }
            backend.emitNativeClick(for: try #require(backend.liveWidgets.keys.first { backend.liveWidgets[$0]?.kind == .navigationLink && isIn($0) }))
            update()
        }
        func shows(_ text: String) -> Bool { backend.liveWidgets.contains { $0.value.properties.text == text } }
        #expect(backend.liveSplitViewCollapsed(for: split) == false)
        backend.isNarrow = true
        #expect(backend.liveSplitViewCollapsed(for: split) == true)
        #expect(backend.liveSplitViewShowsContent(for: split) == false, "the sidebar first")
        try pick("Inbox")
        #expect(backend.liveSplitViewShowsContent(for: split) == true)
        if hasThree {
            #expect(backend.liveSplitViewContentTitle(for: split) == "Letters")
            try pick("First")
            #expect(backend.liveSplitViewContentTitle(for: split) == "Letter")
            #expect(shows("letter First"))
            backend.goBackLive(inSplitView: split)
            update()
            #expect(shows("letter none"))
            #expect(backend.liveSplitViewShowsContent(for: split) == true, "to the column in the middle")
            #expect(backend.liveSplitViewContentTitle(for: split) == "Letters")
        } else {
            #expect(shows("box Inbox"))
        }
        backend.goBackLive(inSplitView: split)
        update()
        #expect(backend.liveSplitViewShowsContent(for: split) == false)
        if !hasThree { #expect(shows("box none")) }
        backend.isNarrow = false
        #expect(backend.liveSplitViewCollapsed(for: split) == false)
        #expect(backend.liveSplitViewShowsContent(for: split) == true)
    }
}

private struct Clearing: View {
    @State var picked: String? = "Two"
    var body: some View {
        VStack {
            Button("Clear") { picked = nil }
            List(["One", "Two"], id: \.self, selection: $picked) { Text($0) }
        }
    }
}

extension GTK4LiveBackendTests {
    @Test("A list's row isn't highlighted any more when the app clears the selection")
    func liveClearedSelection() throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Clearing())
        defer { reconciler.unmount() }
        let list = try #require(backend.liveWidgets.first { $0.value.kind == .list }?.key)
        #expect(backend.liveSelectedRow(of: list) == 1)
        backend.emitNativeClick(for: try #require(backend.liveWidgets.first { $0.value.kind == .button && $0.value.properties.title == "Clear" }?.key))
        reconciler.flushIfNeeded()
        #expect(backend.liveSelectedRow(of: list) == nil)
    }
}

extension GTK4LiveBackendTests {
    @Test("ViewThatFits doesn't count its padding as room, in the size that GTK gives it", arguments: [132, 124])
    func liveFitsInPadding(width: Int) async {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(VStack {
            ViewThatFits(in: .horizontal) {
                Text("Long").frame(width: 100)
                Text("Short")
            }
            .padding(.horizontal, 16)
        }.frame(width: CGFloat(width)))
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 400, height: 200) {
            for _ in 0..<20 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
            }
            #expect(backend.liveWidgets.values.compactMap(\.properties.text) == [width == 132 ? "Long" : "Short"])
        }
    }
}

private struct Menus: View {
    var body: some View {
        NavigationStack {
            Button("Thing") {}
                .contextMenu { Button("Delete", role: .destructive) {} }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { Button("Add", systemImage: "plus") {} }
                    ToolbarItem(placement: .secondaryAction) { Button("Archive", systemImage: "archivebox") {} }
                    ToolbarItemGroup(placement: .secondaryAction) { Button("Print") {}; Button("Export") {} }
                }
        }
    }
}

extension GTK4LiveBackendTests {
    @Test("Secondary actions are in a menu that F10 opens, and Shift+F10 opens the menu of what has the focus")
    func liveMenuKeys() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        var environment = EnvironmentValues()
        (environment._barLabels, environment._secondaryActionsAreInMenu) = (.icons, true)
        let reconciler = Reconciler(backend: backend, environment: environment)
        reconciler.mount(Menus())
        defer { reconciler.unmount() }
        func handle(_ kind: WidgetKind, _ title: String? = nil) -> WidgetHandle? {
            backend.liveWidgets.first { $0.value.kind == kind && (title == nil || $0.value.properties.title == title) }?.key
        }
        let bar = try #require(handle(.toolbar)), thing = try #require(handle(.button, "Thing")), menu = try #require(handle(.contextMenu))
        #expect(backend.liveToolbarTopSlotCounts(for: bar)?.trailing == 2)
        #expect(handle(.button, "Archive") != nil, "with its words")
        await backend.withLiveTestWindow(width: 500, height: 300) {
            @MainActor func press(_ keys: String) async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                process.arguments = "mousemove 250 280 sleep 0.1 key \(keys)".split(separator: " ").map(String.init)
                try? process.run()
                for _ in 0..<30 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            for _ in 0..<4 where backend.liveMoreMenuIsOpen(of: bar) != true { await press("F10") }
            #expect(backend.liveMoreMenuIsOpen(of: bar) == true)
            for _ in 0..<4 where backend.liveMoreMenuIsOpen(of: bar) == true { await press("Escape") }
            #expect(backend.livePopoverIsVisible(for: menu) != true)
            for _ in 0..<4 where backend.livePopoverIsVisible(for: menu) != true {
                backend.focusLive(thing)
                await press("shift+F10")
            }
            #expect(backend.livePopoverIsVisible(for: menu) == true)
            let delete = handle(.button, "Delete").flatMap { backend.liveTextColor(of: $0) }
            #expect(delete.map { $0 >> 16 > 0x99 && $0 >> 8 & 0xFF < 0x66 } == true, "red, not white as on a red button: \(delete ?? 0)")
        }
    }
}

private struct CommandsInColumns: App {
    var body: some Scene {
        WindowGroup {
            NavigationSplitView {
                List { Text("row") }.navigationTitle("Side")
            } detail: {
                Text("detail").toolbar { ToolbarItem(placement: .secondaryAction) { Button("Archive") {} } }
            }
        }
        .commands { CommandMenu("Tools") { Button("Run") {} } }
    }
}

extension GTK4LiveBackendTests {
    private struct Growing: App {
        nonisolated(unsafe) static var planted = 0
        var body: some Scene {
            WindowGroup { NavigationSplitView { Text("beds") } detail: { Text("garden") } }.commands { CommandGroup(after: .newItem) { Button("Plant") { Self.planted += 1 } } }
        }
    }

    private struct InBar: App {
        nonisolated(unsafe) static var watered = 0
        var body: some Scene {
            WindowGroup { NavigationSplitView { Text("beds") } detail: { Text("garden") } }
            MenuBarExtra("Garden", systemImage: "leaf") { Button("Water") { Self.watered += 1 } }
        }
    }

    @Test("A menu bar extra is a menu in the main menu, and its buttons act")
    func liveMenuBarExtra() async throws {
        try await choose(["Down", "Return", "Return"], of: InBar()) { InBar.watered }
        #expect(InBar.watered == 1)
    }

    @Test("A command that an app adds to a standard menu acts, with the keyboard alone")
    func liveCommandGroup() async throws {
        try await choose(["Return", "Return"], of: Growing()) { Growing.planted }
        #expect(Growing.planted == 1)
    }

    /// Opens the main menu with F10 and presses these keys, until something was chosen.
    private func choose(_ keys: [String], of app: some App, count: () -> Int) async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        backend.managesWindowChrome = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(app))
        defer { reconciler.unmount() }
        let root = try #require(backend.liveWidgets.first { $0.value.properties.hostsCommandMenus == true }?.key)
        await backend.withLiveTestWindow(width: 400, height: 300) {
            @MainActor func press(_ keys: String) async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                process.arguments = "mousemove 200 280 sleep 0.1 key \(keys)".split(separator: " ").map(String.init)
                try? process.run()
                for _ in 0..<30 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            for _ in 0..<4 where backend.liveMainMenuIsOpen(for: root) != true { await press("F10") }
            for key in keys where count() == 0 { await press(key) }
        }
    }

    @Test("An app's commands are in a main menu in the header bar, which F10 opens")
    func liveMainMenu() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        backend.managesWindowChrome = true
        var environment = EnvironmentValues()
        environment._secondaryActionsAreInMenu = true
        let reconciler = Reconciler(backend: backend, environment: environment)
        reconciler.mount(AppSceneView(CommandsInColumns()))
        defer { reconciler.unmount() }
        #expect(backend.rootContainsNavigationChrome(), "the window has no title bar above the columns'")
        let root = try #require(backend.currentRoot), bar = try #require(backend.liveWidgets.first { $0.value.kind == .toolbar }?.key)
        await backend.withLiveTestWindow(width: 800, height: 300) {
            for _ in 0..<4 where backend.liveMainMenuIsOpen(for: root) != true {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                process.arguments = "mousemove 400 280 sleep 0.1 key F10".split(separator: " ").map(String.init)
                try? process.run()
                for _ in 0..<30 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            #expect(backend.liveMainMenuIsInHeaderBar(for: root) == true)
            #expect(backend.liveMainMenuIsOpen(for: root) == true && backend.liveMoreMenuIsOpen(of: bar) == false)
        }
    }
}

extension GTK4LiveBackendTests {
    @Test("The main menu's button hides while the app has no menus")
    func mainMenuHides() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        backend.managesWindowChrome = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(ChangingExtraApp()))
        defer { reconciler.unmount() }
        let host = try #require(backend.liveWidgets.first { $0.value.properties.hostsCommandMenus == true }?.key)
        let button = try #require(backend.liveWidgets.first { $0.value.properties.title == "Switch" }?.key)
        await backend.withLiveTestWindow(width: 600, height: 300) {
            @MainActor func pump() async {
                for _ in 0..<20 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(5))
                }
            }
            await pump()
            #expect(backend.liveMainMenuIsShown(for: host) == true)
            for isShown in [false, true] {
                backend.emitNativeClick(for: button)
                await pump()
                #expect(backend.liveMainMenuIsShown(for: host) == isShown)
                #expect((backend.liveMainMenuCount(for: host) != 0) == isShown)
            }
        }
    }

    @Test("What appears in a reader appears once GTK has laid it out, with that width")
    func liveReaderAppears() async throws {
        final class Log { var widths: [Int] = [] }
        let log = Log(), backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(HStack(spacing: 0) {
            Text("Side").frame(width: 100)
            GeometryReader { geometry in
                Text("Page").onAppear { log.widths.append(Int(geometry.size.width)) }
            }
        })
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 500, height: 200) {
            for _ in 0..<100 where log.widths.isEmpty {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(5))
            }
        }
        #expect(log.widths == [400])
    }

    private struct Notes: App {
        var body: some Scene { WindowGroup { Text("notes").frame(maxWidth: .infinity, maxHeight: .infinity) } }
    }

    @Test("NSAlert is shown in the main window, and another one right after it")
    func liveAlerts() async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(app: Notes()); defer { reconciler.unmount() }
        let host = try #require(backend.liveWidgets.first { $0.value.kind == .alert }?.key)
        await backend.withLiveTestWindow(width: 600, height: 400, hostsDialogs: true) {
            @MainActor func waitFor(_ title: String?) async {
                for _ in 0..<300 where backend.liveAlertHeading(for: host) != title {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(10))
                }
                #expect(backend.liveAlertHeading(for: host) == title)
            }
            var answers: [NSApplication.ModalResponse] = []
            let question = NSAlert()
            question.messageText = "Delete the notes?"
            question.informativeText = "They can't be brought back."
            question.addButton(withTitle: "Delete").hasDestructiveAction = true
            question.addButton(withTitle: "Cancel")
            question.beginSheetModal(for: NSApp.keyWindow) { answer in
                answers.append(answer)
                let report = NSAlert()
                report.messageText = "Deleted"
                report.runModal()
            }
            await waitFor("Delete the notes?")
            #expect(backend.liveAlertBody(for: host) == "They can't be brought back." && Set(backend.liveAlertResponseLabels(for: host)) == ["Delete", "Cancel"])
            backend.emitNativeAlertChoice(for: host, label: "Delete")
            await waitFor("Deleted")
            #expect(answers == [.alertFirstButtonReturn] && backend.liveAlertResponseLabels(for: host) == ["OK"])
            backend.emitNativeAlertChoice(for: host, label: "OK")
            await waitFor(nil)
        }
    }

    private struct NotesWithSheet: App {
        final class Presses { var count = 0 }
        static let presses = Presses()
        var body: some Scene {
            WindowGroup {
                Text("notes").frame(maxWidth: .infinity, maxHeight: .infinity).sheet(isPresented: .constant(true)) {
                    Button("Press") { Self.presses.count += 1 }.keyboardShortcut(.defaultAction).padding(60)
                }
            }
        }
    }

    @Test("A real click on an alert's button runs its action, as Return does; Escape only closes it", arguments: [
        ("mousemove 300 229 sleep 0.1 click 1", ["closed", "fine"]), ("key Return", ["closed", "fine"]), ("key Escape", ["closed"]),
    ])
    func liveAlertInput(_ input: String, _ expected: [String]) async throws {
        final class Log { var said: [String] = [] }
        struct Page: View {
            let log: Log
            @State var shows = true
            var body: some View {
                Text("page").frame(maxWidth: .infinity, maxHeight: .infinity)
                    .alert("Really?", isPresented: Binding(get: { shows }, set: { shows = $0; log.said.append("closed") })) {
                        Button("Fine") { log.said.append("fine") }
                    }
            }
        }
        try #require(FileManager.default.isExecutableFile(atPath: "/usr/bin/xdotool"), "install xdotool")
        let log = Log(), backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Page(log: log)); defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 600, height: 400, hostsDialogs: true) {
            @MainActor func wait(_ rounds: Int) async {
                for _ in 0..<rounds {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(10))
                }
            }
            await wait(80)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
            process.arguments = input.split(separator: " ").map(String.init)
            try? process.run()
            await wait(100)
        }
        #expect(log.said.sorted() == expected.sorted())
    }

    @Test("NSAlert is in front of a sheet that is open, which is there again afterwards")
    func liveAlertOverSheet() async throws {
        try #require(FileManager.default.isExecutableFile(atPath: "/usr/bin/xdotool"), "install xdotool")
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(app: NotesWithSheet()); defer { reconciler.unmount() }
        let host = try #require(backend.liveWidgets.first { $0.value.kind == .alert }?.key)
        await backend.withLiveTestWindow(width: 600, height: 400, hostsDialogs: true) {
            @MainActor func wait(_ rounds: Int) async {
                for _ in 0..<rounds {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(10))
                }
            }
            @MainActor func pressReturn() async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
                process.arguments = ["key", "Return"]
                try? process.run()
                while process.isRunning { await wait(1) }
                await wait(60)
            }
            await wait(60)
            await pressReturn()
            #expect(NotesWithSheet.presses.count == 1, "The sheet has the keyboard.")
            var answer: NSApplication.ModalResponse?
            let question = NSAlert()
            question.messageText = "Delete the notes?"
            question.beginSheetModal(for: NSApp.keyWindow) { answer = $0 }
            await wait(60)
            #expect(backend.liveAlertHeading(for: host) == "Delete the notes?")
            await pressReturn()
            #expect(answer == .alertFirstButtonReturn && NotesWithSheet.presses.count == 1, "The alert has it now.")
            await pressReturn()
            #expect(NotesWithSheet.presses.count == 2, "The sheet has it again.")
        }
    }
}
#endif
