// The fonts of the system.

import Foundation

@MainActor
public enum TepPlatformFonts {
    /// Set by a host: the names of the families that text can be shown in.
    public static var families: (@MainActor () -> [String])?
}

#if !(os(macOS) && !targetEnvironment(macCatalyst) && canImport(AppKit))
@MainActor
public final class NSFontManager {
    public static let shared = NSFontManager()

    /// In the order of the alphabet.
    public var availableFontFamilies: [String] {
        Set(TepPlatformFonts.families?() ?? []).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    init() {}
}

extension NSFont {
    nonisolated public var familyName: String? { fontName }
    nonisolated public var displayName: String? { fontName }
}
#endif
