#if os(Windows)
import Foundation
import WinSDK

/// The language and region set in Windows, which Foundation doesn't read there: it always says `en_001`.
enum WindowsLocale {
    /// Such as "de-DE", the format for numbers and dates.
    static var identifier: String? {
        var name = [WCHAR](repeating: 0, count: Int(LOCALE_NAME_MAX_LENGTH))
        guard GetUserDefaultLocaleName(&name, Int32(name.count)) > 0 else { return nil }
        return String(decoding: name.prefix { $0 != 0 }, as: UTF16.self)
    }

    /// The languages of Windows' own texts, best first.
    static var languages: [String] {
        var (count, size): (ULONG, ULONG) = (0, 0)
        guard GetUserPreferredUILanguages(DWORD(MUI_LANGUAGE_NAME), &count, nil, &size), size > 0 else { return [] }
        var names = [WCHAR](repeating: 0, count: Int(size))
        guard GetUserPreferredUILanguages(DWORD(MUI_LANGUAGE_NAME), &count, &names, &size) else { return [] }
        return names.split(separator: 0).map { String(decoding: $0, as: UTF16.self) }
    }
}
#endif
