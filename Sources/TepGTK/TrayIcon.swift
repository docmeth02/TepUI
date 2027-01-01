#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import TepCore

/// Tells whether the desktop has a bar for icons, as that of KDE. Plain GNOME has none.
@MainActor
final class TrayWatch {
    /// The bus of a test.
    static var address: String?

    private var native: UnsafeMutableRawPointer?
    private let changed: @MainActor (Bool) -> Void

    init(changed: @escaping @MainActor (Bool) -> Void) {
        self.changed = changed
        native = tepui_tray_watch_new(Self.address, { raw, isThere in
            guard let raw else { return }
            let watch = Unmanaged<TrayWatch>.fromOpaque(raw).takeUnretainedValue()
            MainActor.assumeIsolated { watch.changed(isThere != 0) }
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    isolated deinit { tepui_tray_watch_free(native) }
}

/// A `MenuBarExtra` in the desktop's bar.
@MainActor
final class TrayIcon {
    struct Row: Equatable {
        enum Kind: Int32 { case item, line, menu, check, choice }

        var kind: Kind
        var title = ""
        var isEnabled = true
        var isOn = false
        /// What it stands for: a widget, and the choice in it.
        var widget: WidgetHandle
        var choice: Int?
        var rows: [Row] = []
    }

    private struct Key: Hashable {
        let widget: WidgetHandle
        let choice: Int?
    }

    private var native: UnsafeMutableRawPointer?
    private var rows: [Row] = []
    private var ids: [Key: Int32] = [:]
    private var rowsByID: [Int32: Row] = [:]
    /// Nil for the icon itself.
    private let clicked: @MainActor (Row?) -> Void

    init?(clicked: @escaping @MainActor (Row?) -> Void) {
        self.clicked = clicked
        native = tepui_tray_new(TrayWatch.address, { raw, id in
            guard let raw else { return }
            let icon = Unmanaged<TrayIcon>.fromOpaque(raw).takeUnretainedValue()
            MainActor.assumeIsolated { icon.clicked(icon.rowsByID[id]) }
        }, Unmanaged.passUnretained(self).toOpaque())
        if native == nil { return nil }
    }

    isolated deinit { tepui_tray_free(native) }

    func show() { tepui_tray_show(native) }

    func update(title: String, icon: String?, isMenu: Bool, rows: [Row]) {
        tepui_tray_set(native, title, icon, isMenu ? 1 : 0)
        guard rows != self.rows else { return }
        self.rows = rows
        rowsByID = [:]
        tepui_tray_clear_rows(native)
        add(rows, to: 0)
        tepui_tray_rows_changed(native)
    }

    private func add(_ rows: [Row], to parent: Int32) {
        for row in rows {
            // A row keeps its number, by which an open menu knows it.
            let key = Key(widget: row.widget, choice: row.choice), id = ids[key] ?? Int32(ids.count + 1)
            ids[key] = id
            rowsByID[id] = row
            tepui_tray_add_row(native, id, parent, row.kind.rawValue, row.title, row.isEnabled ? 1 : 0, row.isOn ? 1 : 0)
            add(row.rows, to: id)
        }
    }
}

extension GTK4AdwaitaBackend {
    /// After the views were updated: puts each `MenuBarExtra` into the desktop's bar, if there is one, and what is in its menu.
    func syncTrayIcons() {
        menuBarExtras = menuBarExtras.filter { liveWidgets[$0]?.properties.menuBarExtra != nil }
        if menuBarExtras.isEmpty {
            (trayIcons, trayWatch) = ([:], nil)
            hasTray = false
            return
        }
        if trayWatch == nil {
            trayWatch = TrayWatch { [weak self] isThere in self?.trayChanged(isThere) }
        }
        guard hasTray else { return }
        trayIcons = trayIcons.filter { menuBarExtras.contains($0.key) }
        for handle in menuBarExtras {
            guard let extra = liveWidgets[handle], let traits = extra.properties.menuBarExtra else { continue }
            let isNew = trayIcons[handle] == nil
            guard let icon = trayIcons[handle] ?? TrayIcon(clicked: { [weak self] in self?.trayClicked($0, of: handle) }) else { continue }
            trayIcons[handle] = icon
            let symbol = traits.systemImage.map { SemanticSymbol.lookup($0).freedesktopIconName }
            icon.update(
                title: extra.properties.title ?? "", icon: symbol.flatMap { Self.hasThemeIcon($0) ? $0 : nil },
                isMenu: !traits.opensWindow, rows: trayRows(in: handle)
            )
            if isNew { icon.show() }
        }
    }

    private func trayChanged(_ isThere: Bool) {
        guard isThere != hasTray else {
            if isThere { trayIcons.values.forEach { $0.show() } }
            return
        }
        hasTray = isThere
        if !isThere { trayIcons = [:] }
        // The menu in the window has them only while there is no such bar.
        if let extra = menuBarExtras.first { layOutAgain(around: extra) }
    }

    private func trayClicked(_ row: TrayIcon.Row?, of extra: WidgetHandle) {
        guard let row else {
            // It opens a window. Bars open menus themselves.
            if liveWidgets[extra]?.properties.menuBarExtra?.opensWindow == true, let button = trayRows(in: extra).first { trayClicked(button, of: extra) }
            return
        }
        chooseFromTray(row)
    }

    func trayRows(in parent: WidgetHandle) -> [TrayIcon.Row] {
        var rows: [TrayIcon.Row] = []
        /// A line only between other rows.
        func line(_ widget: WidgetHandle) {
            if let last = rows.last, last.kind != .line { rows.append(.init(kind: .line, widget: widget)) }
        }
        for child in children(ofMenu: parent) {
            guard let view = liveWidgets[child] else { continue }
            let properties = view.properties, isEnabled = properties.isDisabled != true
            let title = properties.title ?? properties.text ?? trayTitle(of: child) ?? properties.accessibilityLabel ?? ""
            switch view.kind {
            case .divider:
                line(child)
            case .button, .link, .navigationLink:
                rows.append(.init(kind: .item, title: title, isEnabled: isEnabled, widget: child))
            case .toggle:
                rows.append(.init(kind: .check, title: title, isEnabled: isEnabled, isOn: properties.isOn == true, widget: child))
            case .menu:
                rows.append(.init(kind: .menu, title: title, isEnabled: isEnabled, widget: child, rows: trayRows(in: child)))
            case .picker:
                let choices = (properties.options ?? []).enumerated().map { index, option in
                    TrayIcon.Row(kind: .choice, title: option, isEnabled: isEnabled, isOn: index == properties.selectedIndex, widget: child, choice: index)
                }
                if title.isEmpty { rows += choices } else { rows.append(.init(kind: .menu, title: title, isEnabled: isEnabled, widget: child, rows: choices)) }
            case .section:
                line(child)
                if let title = properties.title, !title.isEmpty { rows.append(.init(kind: .item, title: title, isEnabled: false, widget: child, choice: -1)) }
                rows += trayRows(in: child)
            case .text:
                rows.append(.init(kind: .item, title: title, isEnabled: false, widget: child))
            default:
                rows += trayRows(in: child)
            }
        }
        if rows.last?.kind == .line { rows.removeLast() }
        return rows
    }

    /// The words of a label that is made of views.
    private func trayTitle(of handle: WidgetHandle) -> String? {
        for child in children(ofMenu: handle) {
            if let text = liveWidgets[child]?.properties.text ?? trayTitle(of: child) { return text }
        }
        return nil
    }
}
#endif
