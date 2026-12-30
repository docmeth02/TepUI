import Foundation
import TepCore
#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
#endif

/// The fonts that the app names.
enum GTK4Fonts {
    #if os(Linux) && canImport(CGTK4Adwaita)
    /// Fonts that are installed while the app runs are found after its next start.
    static let all: [String] = {
        final class Names { var all: [String] = [] }
        let names = Names()
        tepui_each_font_family({ name, context in
            guard let name, let context else { return }
            Unmanaged<Names>.fromOpaque(context).takeUnretainedValue().all.append(String(cString: name))
        }, Unmanaged.passUnretained(names).toOpaque())
        return names.all
    }()
    #endif

    private static let lock = NSLock()
    nonisolated(unsafe) private static var added: Set<String> = []

    /// What GTK finds the font by, once it knows the app's file.
    static func family(of face: FontFace) -> String {
        #if os(Linux) && canImport(CGTK4Adwaita)
        if let file = face.file, lock.withLock({ added.insert(file).inserted }) { tepui_add_font_file(file) }
        #endif
        return face.family
    }

    /// For Pango's markup.
    static func attributes(of face: FontFace, hasWeight: Bool) -> [String] {
        let name = family(of: face).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "'", with: "&apos;").replacingOccurrences(of: "<", with: "&lt;")
        var attributes = ["face='\(name)'"]
        if !hasWeight, let weight = face.weight { attributes.append("weight='\(weight)'") }
        return attributes
    }
}
