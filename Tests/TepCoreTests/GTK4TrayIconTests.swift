#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

/// A session bus with a bar for icons, as a desktop has.
@MainActor
private final class Desktop {
    let address: String
    private(set) var registered: [String] = []
    private let daemon = Process()
    private var bus: OpaquePointer?
    private var object: guint = 0

    init() throws {
        let output = Pipe()
        daemon.executableURL = URL(fileURLWithPath: "/usr/bin/dbus-daemon")
        daemon.arguments = ["--session", "--nofork", "--nopidfile", "--print-address"]
        daemon.standardOutput = output
        daemon.standardError = FileHandle.nullDevice // else a crashed test would never end
        try daemon.run()
        address = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func openBar() throws {
        let xml = """
            <node><interface name='org.kde.StatusNotifierWatcher'>\
            <property name='IsStatusNotifierHostRegistered' type='b' access='read'/>\
            <method name='RegisterStatusNotifierItem'><arg type='s' direction='in'/></method></interface></node>
            """
        let node = try #require(g_dbus_node_info_new_for_xml(xml, nil)), bus = try #require(tepui_bus_open(address))
        var calls = GDBusInterfaceVTable()
        calls.method_call = { _, _, _, _, _, values, call, raw in
            let name = g_variant_get_child_value(values, 0)
            let text = String(cString: g_variant_get_string(name, nil))
            g_variant_unref(name)
            g_dbus_method_invocation_return_value(call, nil)
            guard let raw else { return }
            let desktop = Unmanaged<Desktop>.fromOpaque(raw).takeUnretainedValue()
            MainActor.assumeIsolated { desktop.registered.append(text) }
        }
        calls.get_property = { _, _, _, _, _, _, _ in g_variant_new_boolean(1) }
        object = g_dbus_connection_register_object(
            bus, "/StatusNotifierWatcher", g_dbus_node_info_lookup_interface(node, "org.kde.StatusNotifierWatcher"), &calls,
            Unmanaged.passUnretained(self).toOpaque(), nil, nil)
        _ = g_bus_own_name_on_connection(bus, "org.kde.StatusNotifierWatcher", G_BUS_NAME_OWNER_FLAGS_NONE, nil, nil, nil, nil)
        self.bus = bus
    }

    func closeBar() {
        guard let bus else { return }
        g_dbus_connection_unregister_object(bus, object)
        tepui_bus_close(bus)
        (self.bus, registered) = (nil, [])
    }

    func end() {
        closeBar()
        kill(daemon.processIdentifier, SIGKILL) // it was started with SIGTERM blocked
    }

    /// What an icon answers.
    func ask(_ path: String, _ method: String, _ arguments: String...) async throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/gdbus")
        process.arguments = ["call", "--address", address, "--dest", try #require(registered.last), "--object-path", path, "--method", method, "--"] + arguments
        process.standardOutput = output
        try process.run()
        await wait { !process.isRunning }
        return String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
    }

    func layout() async throws -> String { try await ask("/MenuBar", "com.canonical.dbusmenu.GetLayout", "0", "-1", "[]") }
}

@MainActor
private func wait(_ rounds: Int = 300, until isDone: () -> Bool) async {
    for _ in 0..<rounds where !isDone() {
        GTK4MainQueueBridge.iteratePendingMainLoopEvents()
        try? await Task.sleep(for: .milliseconds(10))
    }
}

private struct Garden: App {
    struct Items: View {
        @State private var isRaining = false
        @State private var bed = 1

        var body: some View {
            Button("Water_all") { Garden.log.append("water") }
            Divider()
            Toggle("Rain", isOn: $isRaining)
            Picker("Bed", selection: $bed) {
                Text("Herbs").tag(0)
                Text("Roses").tag(1)
            }
            Button("Dig") { Garden.log.append("dig") }.disabled(true)
        }
    }

    nonisolated(unsafe) static var log: [String] = []
    var body: some Scene {
        WindowGroup { Text("garden") }
        MenuBarExtra("Garden", systemImage: "gear") { Items() }
    }
}

extension GTK4LiveBackendTests {
    @Test("A menu bar extra is an icon in the desktop's bar, with its menu, and in the main menu where there is no such bar")
    func trayIcon() async throws {
        let desktop = try Desktop()
        TrayWatch.address = desktop.address
        defer {
            TrayWatch.address = nil
            desktop.end()
        }
        Garden.log = []
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(Garden()))
        defer { reconciler.unmount() }
        let root = try #require(backend.liveWidgets.first { $0.value.properties.hostsCommandMenus == true }?.key)
        let menus = try #require(backend.liveMainMenuCount(for: root))
        await wait(30) { backend.hasTray }
        #expect(!backend.hasTray && backend.trayIcons.isEmpty)

        try desktop.openBar()
        await wait { !desktop.registered.isEmpty }
        #expect(desktop.registered.count == 1)
        #expect(backend.liveMainMenuCount(for: root) == menus - 1)
        let title = try await desktop.ask("/StatusNotifierItem", "org.freedesktop.DBus.Properties.GetAll", "org.kde.StatusNotifierItem")
        #expect(title.contains("'Title': <'Garden'>") && title.contains("'ItemIsMenu': <true>") && title.contains("'Menu': <objectpath '/MenuBar'>"))

        var layout = try await desktop.layout()
        #expect(layout.contains("Water__all") && layout.contains("'separator'") && layout.contains("'toggle-state': <0>"), "\(layout)")
        let rows = try #require(backend.trayIcons.first.map { backend.trayRows(in: $0.key) })
        #expect(rows.map(\.kind) == [.item, .line, .check, .menu, .item])
        #expect(rows.map(\.title) == ["Water_all", "", "Rain", "Bed", "Dig"])
        #expect(rows[3].rows.map(\.title) == ["Herbs", "Roses"] && rows[3].rows.map(\.isOn) == [false, true])
        #expect(!rows[4].isEnabled)

        // The rows have the numbers 1 to 7 in the order of the menu.
        func choose(_ id: Int) async throws {
            _ = try await desktop.ask("/MenuBar", "com.canonical.dbusmenu.Event", "\(id)", "clicked", "<0>", "0")
            await wait(20) { reconciler.flushIfNeeded(); return false }
        }
        for id in [1, 3, 5, 7] { try await choose(id) }
        #expect(Garden.log == ["water"])
        let now = backend.trayRows(in: try #require(backend.trayIcons.first?.key))
        #expect(now[2].isOn && now[3].rows.map(\.isOn) == [true, false])
        layout = try await desktop.layout()
        #expect(layout.contains("'checkmark'>, 'toggle-state': <1>") || layout.contains("'toggle-state': <1>"), "\(layout)")

        desktop.closeBar()
        await wait { !backend.hasTray }
        #expect(backend.trayIcons.isEmpty && backend.liveMainMenuCount(for: root) == menus)
        try desktop.openBar()
        await wait { !desktop.registered.isEmpty }
        #expect(desktop.registered.count == 1 && backend.liveMainMenuCount(for: root) == menus - 1)
    }
}
#endif
