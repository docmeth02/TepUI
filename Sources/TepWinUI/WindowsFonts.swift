#if os(Windows)
import Foundation
import WinSDK

enum WindowsFonts {
    static func families() -> [String] {
        final class Names { var all: [String] = [] }
        guard let screen = GetDC(nil) else { return [] }
        defer { ReleaseDC(nil, screen) }
        let names = Names()
        var wanted = LOGFONTW()
        wanted.lfCharSet = BYTE(DEFAULT_CHARSET)
        _ = EnumFontFamiliesExW(screen, &wanted, { font, _, _, context in
            guard let font, let names = UnsafeRawPointer(bitPattern: Int(context)) else { return 1 }
            let name = withUnsafeBytes(of: font.pointee.lfFaceName) {
                String(decoding: $0.bindMemory(to: UInt16.self).prefix { $0 != 0 }, as: UTF16.self)
            }
            // Those with an @ are for vertical text.
            if !name.hasPrefix("@") { Unmanaged<Names>.fromOpaque(names).takeUnretainedValue().all.append(name) }
            return 1
        }, LPARAM(Int(bitPattern: Unmanaged.passUnretained(names).toOpaque())), 0)
        return withExtendedLifetime(names) { names.all }
    }
}
#endif
