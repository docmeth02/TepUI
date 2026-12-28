#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import TepCore

/// Shows notifications with GIO, which finds the service of the desktop or the portal of a sandbox. GNOME shows only those
/// of an app whose desktop file is installed under its application id.
@MainActor
final class GTK4Notifications {
    private let app: UnsafeMutableRawPointer
    private var count: Int64 = 0
    private var isUrgent = false
    /// Ends a request for attention that is only for a moment.
    private var calming: Task<Void, Never>?

    init(app: UnsafeMutableRawPointer) { self.app = app }

    func install() {
        TepPlatformNotifications.show = { [app] in
            let body = [$0.subtitle, $0.body].filter { !$0.isEmpty }.joined(separator: "\n")
            tepui_app_show_notification(app, $0.id, $0.title, body)
            return true
        }
        TepPlatformNotifications.remove = { [app] in $0.forEach { tepui_app_remove_notification(app, $0) } }
        TepPlatformDock.setBadge = { [unowned self] in update(count: Self.number(in: $0), isUrgent: isUrgent) }
        TepPlatformDock.requestAttention = { [unowned self] in requestAttention(untilInFront: $0) }
    }

    func uninstall() {
        TepPlatformNotifications.show = nil
        TepPlatformNotifications.remove = nil
        TepPlatformDock.setBadge = nil
        TepPlatformDock.requestAttention = nil
        calming?.cancel()
        update(count: 0, isUrgent: false) // docks keep it after the app is gone
    }

    func appIsInFront() {
        calming?.cancel()
        update(count: count, isUrgent: false)
    }

    private func requestAttention(untilInFront: Bool) {
        // One that is there already may be until then.
        guard !isUrgent || untilInFront else { return }
        calming?.cancel()
        update(count: count, isUrgent: true)
        guard !untilInFront else { return }
        calming = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(5))) != nil, let self else { return }
            update(count: count, isUrgent: false)
        }
    }

    private func update(count: Int64, isUrgent: Bool) {
        guard (count, isUrgent) != (self.count, self.isUrgent) else { return }
        (self.count, self.isUrgent) = (count, isUrgent)
        tepui_app_update_launcher(app, count, isUrgent ? 1 : 0)
    }

    /// A label can have separators in its number.
    nonisolated static func number(in label: String?) -> Int64 {
        Int64((label ?? "").compactMap(\.wholeNumberValue).map(String.init).joined()) ?? 0
    }
}
#endif
