import Foundation
import TepCore
#if os(Windows)
import WinSDK
#endif

/// The files of sounds, which the host plays.
enum WindowsSounds {
    /// The sounds of Windows that come nearest to those of the Mac. They are named by file because the sounds that a
    /// person can choose for events ("SystemAsterisk") are almost all the same one from Windows 11 on.
    static let files = [
        "Basso": "Windows Critical Stop", "Blow": "Windows Balloon", "Bottle": "Windows Default", "Frog": "Windows Error",
        "Funk": "Windows Exclamation", "Glass": "Windows Ding", "Hero": "tada", "Morse": "Windows Navigation Start",
        "Ping": "ding", "Pop": "Windows Pop-up Blocked", "Purr": "Windows Notify System Generic", "Sosumi": "chord",
        "Submarine": "Windows Background", "Tink": "Windows Information Bar",
    ]

    private static let folder: String = {
        #if os(Windows)
        var path = [WCHAR](repeating: 0, count: Int(MAX_PATH) + 1)
        _ = GetSystemWindowsDirectoryW(&path, UINT(path.count))
        return String(decoding: path.prefix { $0 != 0 }, as: UTF16.self) + "/Media"
        #else
        return ""
        #endif
    }()

    /// The file to play, if the system has such a sound.
    static func path(for sound: TepSound) -> String? {
        switch sound {
        case .file(let url): return url.path
        case .system(let name):
            return files[name].map { "\(folder)/\($0).wav" }
        }
    }
}
