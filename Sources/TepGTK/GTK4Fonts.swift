import Foundation
#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
#endif

enum GTK4Fonts {
    #if os(Linux) && canImport(CGTK4Adwaita)
    /// By their names in small letters. Fonts that are installed while the app runs are found after its next start.
    private static let families: [String: String] = {
        final class Names { var all: [String] = [] }
        let names = Names()
        tepui_each_font_family({ name, context in
            guard let name, let context else { return }
            Unmanaged<Names>.fromOpaque(context).takeUnretainedValue().all.append(String(cString: name))
        }, Unmanaged.passUnretained(names).toOpaque())
        return Dictionary(names.all.map { ($0.lowercased(), $0) }) { first, _ in first }
    }()

    static var all: [String] { Array(families.values) }

    /// Pango would take any font for a name that it doesn't know, and not the usual one of the app.
    static func installed(_ family: String?) -> String? {
        family.flatMap { families[$0.lowercased()] }
    }
    #else
    static func installed(_ family: String?) -> String? { family }
    #endif
}
