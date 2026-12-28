import Foundation

/// Metadata and helpers for the prebuilt `TepWinUI.Host` runtime pack (`strata-yht.1`)
/// and NSIS installer script generation (`strata-yht.4`).
public enum TepWindowsRuntimePack {
    public static let launcherExecutable = "TepWinUI.Launcher.exe"
    /// What `tepui init` and `tepui adopt` write. Without it, the launcher looks for an app that is registered.
    public static let defaultEntrySymbol = "tepui_app_create_winui_session"

    public static func runtimeIdentifier(for arch: TepArch) -> String {
        arch == .arm64 ? "win-arm64" : "win-x64"
    }

    public static func archiveFileName(for arch: TepArch) -> String {
        "TepWinUI-Host-\(runtimeIdentifier(for: arch)).zip"
    }

    /// Of the same release, as the launcher and the app's library have to fit.
    public static func defaultDownloadURL(for arch: TepArch) -> String {
        "https://github.com/vindhyadatascience/TepUI/releases/download/\(TepCLI.version)/\(archiveFileName(for: arch))"
    }

    public static func appManifestJSON(
        appName: String,
        dllName: String,
        entrySymbol: String = defaultEntrySymbol,
        urlScheme: String? = nil,
        opensFiles: Bool = false,
        width: Int = 1000,
        height: Int = 760
    ) -> String {
        let escapedApp = jsonEscape(appName)
        let escapedDLL = jsonEscape(dllName)
        let escapedEntry = jsonEscape(entrySymbol)
        return """
        {
          "appName": "\(escapedApp)",
          "dllName": "\(escapedDLL)",
          "entrySymbol": "\(escapedEntry)",
          "windowTitle": "\(escapedApp)",
          "linkSchemes": [\(urlScheme.map { "\"\(jsonEscape($0))\"" } ?? "")],
          "opensFiles": \(opensFiles),
          "width": \(width),
          "height": \(height)
        }
        """
    }

    /// Windows tells kinds of files apart by their extensions. `nil` for one that isn't known.
    static func extensions(for kind: String) -> [String]? {
        if kind.hasPrefix(".") { return [String(kind.dropFirst())] }
        if kind.hasSuffix("/*") {
            let group = knownExtensions.filter { $0.key.hasPrefix(kind.dropLast()) }
            return group.isEmpty ? nil : group.values.flatMap { $0 }.sorted()
        }
        return knownExtensions[kind]
    }

    private static let knownExtensions: [String: [String]] = [
        "text/plain": ["txt"], "text/csv": ["csv"], "text/tab-separated-values": ["tsv"], "text/html": ["html", "htm"],
        "text/markdown": ["md"], "text/xml": ["xml"], "text/calendar": ["ics"], "text/vcard": ["vcf"],
        "application/xml": ["xml"], "application/json": ["json"], "application/yaml": ["yaml", "yml"],
        "application/rtf": ["rtf"], "application/pdf": ["pdf"], "application/zip": ["zip"], "application/gzip": ["gz"],
        "application/epub+zip": ["epub"],
        "image/png": ["png"], "image/jpeg": ["jpg", "jpeg"], "image/gif": ["gif"], "image/webp": ["webp"],
        "image/heic": ["heic"], "image/tiff": ["tif", "tiff"], "image/bmp": ["bmp"], "image/svg+xml": ["svg"],
        "audio/mpeg": ["mp3"], "audio/mp4": ["m4a"], "audio/wav": ["wav"], "audio/flac": ["flac"], "audio/ogg": ["ogg"],
        "video/mp4": ["mp4"], "video/quicktime": ["mov"], "video/webm": ["webm"], "video/x-matroska": ["mkv"],
    ]

    private static func jsonEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}

public struct TepNSISConfig: Equatable, Sendable {
    public var appName: String
    public var version: String
    public var publisher: String
    public var arch: TepArch
    public var stageDirectory: String
    public var outputInstallerPath: String
    public var launcherExecutable: String
    public var iconPath: String?
    /// The `myapp` of links such as `myapp://…` that open the app.
    public var urlScheme: String?
    /// The extensions of files that a person can open with the app, without the dot.
    public var fileExtensions: [String]

    public init(
        appName: String,
        version: String,
        publisher: String = "TepUI",
        arch: TepArch = .x86_64,
        stageDirectory: String,
        outputInstallerPath: String,
        launcherExecutable: String = TepWindowsRuntimePack.launcherExecutable,
        iconPath: String? = nil,
        urlScheme: String? = nil,
        fileExtensions: [String] = []
    ) {
        self.appName = appName
        self.version = version
        self.publisher = publisher
        self.arch = arch
        self.stageDirectory = stageDirectory
        self.outputInstallerPath = outputInstallerPath
        self.launcherExecutable = launcherExecutable
        self.iconPath = iconPath
        self.urlScheme = urlScheme
        self.fileExtensions = fileExtensions
    }
}

/// Generates cross-platform NSIS Modern UI 2 (`.nsi`) scripts that compile natively
/// via `makensis` on macOS, Linux, and Windows.
public enum TepNSISGenerator {
    public static func normalizedFourPartVersion(_ raw: String) -> String {
        let numericParts = raw
            .split(separator: ".")
            .map { part -> String in
                let digits = part.prefix(while: { $0.isNumber })
                return digits.isEmpty ? "0" : String(digits)
            }
        var padded = Array(numericParts.prefix(4))
        while padded.count < 4 {
            padded.append("0")
        }
        return padded.joined(separator: ".")
    }

    /// What tells Windows that the app opens links and files, and what takes it back. The app is offered for its
    /// files; which one opens them by itself stays the person's choice.
    private static func registration(_ config: TepNSISConfig) -> (add: String, remove: String) {
        guard config.urlScheme != nil || !config.fileExtensions.isEmpty else { return ("", "") }
        let command = #"'"$INSTDIR\${APP_EXE}" "%1"'"#
        let fileType = config.appName.filter { $0.isLetter || $0.isNumber } + ".File"
        let abilities = #"Software\${APP_NAME}\Capabilities"#
        var add = [
            #"WriteRegStr HKLM "\#(abilities)" "ApplicationName" "${APP_NAME}""#,
            #"WriteRegStr HKLM "\#(abilities)" "ApplicationDescription" "${APP_NAME}""#,
            #"WriteRegStr HKLM "Software\RegisteredApplications" "${APP_NAME}" "\#(abilities)""#,
        ]
        var remove = [
            #"DeleteRegValue HKLM "Software\RegisteredApplications" "${APP_NAME}""#,
            #"DeleteRegKey HKLM "\#(abilities)""#,
            #"DeleteRegKey /ifempty HKLM "Software\${APP_NAME}""#,
        ]
        if let scheme = config.urlScheme {
            let key = #"Software\Classes\\#(scheme)"#
            add += [
                #"WriteRegStr HKLM "\#(key)" "" "URL:${APP_NAME}""#,
                #"WriteRegStr HKLM "\#(key)" "URL Protocol" """#,
                #"WriteRegStr HKLM "\#(key)\DefaultIcon" "" "$INSTDIR\${APP_EXE}""#,
                #"WriteRegStr HKLM "\#(key)\shell\open\command" "" \#(command)"#,
                #"WriteRegStr HKLM "\#(abilities)\URLAssociations" "\#(scheme)" "\#(scheme)""#,
            ]
            // Another app may have taken the scheme since.
            remove += [
                #"ReadRegStr $0 HKLM "\#(key)\shell\open\command" """#,
                #"StrCmp $0 \#(command) 0 +2"#,
                #"DeleteRegKey HKLM "\#(key)""#,
            ]
        }
        if !config.fileExtensions.isEmpty {
            let key = #"Software\Classes\\#(fileType)"#
            add += [
                #"WriteRegStr HKLM "\#(key)" "" "${APP_NAME}""#,
                #"WriteRegStr HKLM "\#(key)\Application" "ApplicationName" "${APP_NAME}""#,
                #"WriteRegStr HKLM "\#(key)\DefaultIcon" "" "$INSTDIR\${APP_EXE}""#,
                #"WriteRegStr HKLM "\#(key)\shell\open\command" "" \#(command)"#,
            ]
            for suffix in config.fileExtensions {
                add += [
                    #"WriteRegStr HKLM "Software\Classes\.\#(suffix)\OpenWithProgids" "\#(fileType)" """#,
                    #"WriteRegStr HKLM "\#(abilities)\FileAssociations" ".\#(suffix)" "\#(fileType)""#,
                ]
                remove += [
                    #"DeleteRegValue HKLM "Software\Classes\.\#(suffix)\OpenWithProgids" "\#(fileType)""#,
                    #"DeleteRegKey /ifempty HKLM "Software\Classes\.\#(suffix)\OpenWithProgids""#,
                    #"DeleteRegKey /ifempty HKLM "Software\Classes\.\#(suffix)""#,
                ]
            }
            remove.append(#"DeleteRegKey HKLM "\#(key)""#)
        }
        // Explorer reads it again.
        let tell = "System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'"
        func lines(_ all: [String]) -> String { (all + [tell]).map { "\n  \($0)" }.joined() }
        return (lines(add), lines(remove))
    }

    public static func generateScript(_ config: TepNSISConfig) -> String {
        let productVersion = normalizedFourPartVersion(config.version)
        let archLabel = config.arch == .arm64 ? "ARM64" : "x64"
        let separator = config.stageDirectory.contains("\\") ? "\\" : "/"
        let stageGlob = config.stageDirectory.hasSuffix(separator) ? "\(config.stageDirectory)*" : "\(config.stageDirectory)\(separator)*"

        let registration = registration(config)
        var iconDefines = ""
        if let icon = config.iconPath, !icon.isEmpty {
            iconDefines = """
            !define MUI_ICON "\(icon)"
            !define MUI_UNICON "\(icon)"
            """
        }

        return """
        ; Generated by TepUI CLI (`tepui package --target windows --format nsis`)
        Unicode True
        SetCompressor /SOLID lzma

        !include "MUI2.nsh"

        !define APP_NAME "\(config.appName)"
        !define APP_VERSION "\(config.version)"
        !define APP_PUBLISHER "\(config.publisher)"
        !define APP_EXE "\(config.launcherExecutable)"
        !define UNINST_KEY "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\${APP_NAME}"
        \(iconDefines)

        Name "${APP_NAME} ${APP_VERSION} (\(archLabel))"
        OutFile "\(config.outputInstallerPath)"
        InstallDir "$PROGRAMFILES64\\${APP_NAME}"
        InstallDirRegKey HKLM "${UNINST_KEY}" "InstallLocation"
        RequestExecutionLevel admin

        VIProductVersion "\(productVersion)"
        VIAddVersionKey "ProductName" "${APP_NAME}"
        VIAddVersionKey "CompanyName" "${APP_PUBLISHER}"
        VIAddVersionKey "LegalCopyright" "${APP_PUBLISHER}"
        VIAddVersionKey "FileVersion" "${APP_VERSION}"
        VIAddVersionKey "ProductVersion" "${APP_VERSION}"
        VIAddVersionKey "FileDescription" "${APP_NAME} Installer (TepUI WinUI 3)"

        !define MUI_ABORTWARNING
        !define MUI_FINISHPAGE_RUN "$INSTDIR\\${APP_EXE}"

        !insertmacro MUI_PAGE_WELCOME
        !insertmacro MUI_PAGE_DIRECTORY
        !insertmacro MUI_PAGE_INSTFILES
        !insertmacro MUI_PAGE_FINISH

        !insertmacro MUI_UNPAGE_CONFIRM
        !insertmacro MUI_UNPAGE_INSTFILES

        !insertmacro MUI_LANGUAGE "English"

        Section "Install"
          SetRegView 64
          SetOutPath "$INSTDIR"
          File /r "\(stageGlob)"

          WriteUninstaller "$INSTDIR\\Uninstall.exe"

          CreateDirectory "$SMPROGRAMS\\${APP_NAME}"
          CreateShortCut "$SMPROGRAMS\\${APP_NAME}\\${APP_NAME}.lnk" "$INSTDIR\\${APP_EXE}"
          CreateShortCut "$SMPROGRAMS\\${APP_NAME}\\Uninstall ${APP_NAME}.lnk" "$INSTDIR\\Uninstall.exe"
          CreateShortCut "$DESKTOP\\${APP_NAME}.lnk" "$INSTDIR\\${APP_EXE}"

          WriteRegStr HKLM "${UNINST_KEY}" "DisplayName" "${APP_NAME}"
          WriteRegStr HKLM "${UNINST_KEY}" "DisplayVersion" "${APP_VERSION}"
          WriteRegStr HKLM "${UNINST_KEY}" "Publisher" "${APP_PUBLISHER}"
          WriteRegStr HKLM "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
          WriteRegStr HKLM "${UNINST_KEY}" "UninstallString" '"$INSTDIR\\Uninstall.exe"'
          WriteRegStr HKLM "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\\${APP_EXE}"
          WriteRegDWORD HKLM "${UNINST_KEY}" "NoModify" 1
          WriteRegDWORD HKLM "${UNINST_KEY}" "NoRepair" 1\(registration.add)
        SectionEnd

        Section "Uninstall"
          SetRegView 64
          Delete "$DESKTOP\\${APP_NAME}.lnk"
          Delete "$SMPROGRAMS\\${APP_NAME}\\${APP_NAME}.lnk"
          Delete "$SMPROGRAMS\\${APP_NAME}\\Uninstall ${APP_NAME}.lnk"
          RMDir "$SMPROGRAMS\\${APP_NAME}"
          RMDir /r "$INSTDIR"
          DeleteRegKey HKLM "${UNINST_KEY}"\(registration.remove)
        SectionEnd
        """
    }
}
