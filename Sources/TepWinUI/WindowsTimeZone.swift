#if os(Windows)
import Foundation
import WinSDK

/// Foundation looks for the time zone by its name in the language of Windows, but only knows the English names: with any
/// other language all times are in GMT. `DateFormatter` finds out on its own, and still needs to be told.
enum WindowsTimeZone {
    /// Has Foundation read the right one, from the variable that it looks at first. The variable is only there meanwhile, as
    /// programs that the app starts may understand it differently.
    static let adopt: Void = {
        guard GetEnvironmentVariableW("TZ".wide, nil, 0) == 0, let identifier else { return }
        SetEnvironmentVariableW("TZ".wide, identifier.wide)
        NSTimeZone.resetSystemTimeZone()
        _ = TimeZone.current
        SetEnvironmentVariableW("TZ".wide, nil)
    }()

    /// Such as "Europe/Berlin", from the ICU that is a part of Windows 10 and later.
    private static var identifier: String? {
        typealias Convert = @convention(c) (
            UnsafePointer<WCHAR>, Int32, UnsafePointer<CChar>?, UnsafeMutablePointer<WCHAR>, Int32, UnsafeMutablePointer<Int32>) -> Int32
        var zone = DYNAMIC_TIME_ZONE_INFORMATION()
        guard GetDynamicTimeZoneInformation(&zone) != DWORD(bitPattern: -1),
              let library = LoadLibraryExW("icu.dll".wide, nil, DWORD(LOAD_LIBRARY_SEARCH_SYSTEM32)),
              let function = GetProcAddress(library, "ucal_getTimeZoneIDForWindowsID") else { return nil }
        let name = withUnsafeBytes(of: &zone.TimeZoneKeyName) { Array($0.bindMemory(to: WCHAR.self)) }
        var region = [WCHAR](repeating: 0, count: 16)
        GetUserDefaultGeoName(&region, Int32(region.count))
        var result = [WCHAR](repeating: 0, count: 128), status: Int32 = 0
        let length = unsafeBitCast(function, to: Convert.self)(
            name, -1, String(decoding: region.prefix { $0 != 0 }, as: UTF16.self), &result, Int32(result.count), &status)
        return status <= 0 && length > 0 ? String(decoding: result.prefix(Int(length)), as: UTF16.self) : nil
    }
}

private extension String {
    var wide: [WCHAR] { Array(utf16) + [0] }
}
#endif
