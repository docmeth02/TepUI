import Foundation

/// What opens a package's app on Windows: the dynamic library with the app, and TepUI's launcher, which loads it.
struct TepWindowsProject: Equatable {
    /// The app's name in its window and its package.
    let name: String
    let library: String
    /// Where TepUI is, if the package refers to a local copy.
    let tepuiPath: String?

    /// The app's own library is the package's only dynamic one, unless `product` names another.
    static func find(packagePath: String, product: String?, runner: any TepCommandRunner) throws -> TepWindowsProject {
        guard let package = TepAndroidProject.Package(path: packagePath, runner: runner) else { throw Problem.noPackage(packagePath) }
        let libraries = package.dynamicLibraries
        guard let library = product ?? libraries.first else { throw Problem.noLibrary(package.name) }
        guard libraries.contains(library) else { throw Problem.notALibrary(library) }
        guard product != nil || libraries.count == 1 else { throw Problem.severalLibraries(libraries) }
        let isTepUI = runner.fileExists(atPath: launcherProject(tepuiPath: packagePath, scratchPath: ""))
        return TepWindowsProject(name: package.name, library: library, tepuiPath: isTepUI ? packagePath : package.tepuiPath)
    }

    /// The launcher's project, in the sources of TepUI that the package is built with.
    static func launcherProject(tepuiPath: String?, scratchPath: String) -> String {
        "\(tepuiPath ?? "\(scratchPath)/checkouts/TepUI")/Sources/TepWinUI/WinUIHost/TepWinUI.Launcher/TepWinUI.Launcher.csproj"
    }

    /// Windows has it, and it writes and reads zip files. The `tar` on the PATH can be another one.
    static let tar = #"C:\Windows\System32\tar.exe"#

    /// For the commands of Windows' own shell, which take a slash for an option.
    static func shellPath(_ path: String) -> String { path.replacingOccurrences(of: "/", with: #"\"#) }

    /// Puts what the app's library needs beside it: Swift's runtime, other libraries and resources of the package.
    static func stageNeeds(ofLibraryIn products: String?, into stage: String, runner: any TepCommandRunner, log: (String) -> Void) throws {
        let fm = FileManager.default
        let path = runner.environmentValue(for: "Path") ?? runner.environmentValue(for: "PATH") ?? ""
        guard let runtime = path.split(separator: ";").map(String.init).first(where: { runner.fileExists(atPath: "\($0)/swiftCore.dll") }) else {
            throw Problem.noRuntime
        }
        for folder in [runtime, products].compactMap({ $0 }) {
            let names = try fm.contentsOfDirectory(atPath: folder).filter { name in
                [".dll", ".resources", ".bundle"].contains { name.lowercased().hasSuffix($0) }
            }
            for name in names {
                if fm.fileExists(atPath: "\(stage)/\(name)") { try fm.removeItem(atPath: "\(stage)/\(name)") }
                try fm.copyItem(atPath: "\(folder)/\(name)", toPath: "\(stage)/\(name)")
            }
            log("==> Staged \(names.count) libraries and resources from \(folder)")
        }
    }

    enum Problem: Error, CustomStringConvertible {
        case noPackage(String)
        case noLibrary(String)
        case notALibrary(String)
        case severalLibraries([String])
        case noProducts(String)
        case noRuntime
        case otherArchitecture(TepArch)

        var description: String {
            switch self {
            case .noPackage(let path): "There is no Swift package in \(path)."
            case .notALibrary(let name): "\(name) is not a dynamic library of the package."
            case .severalLibraries(let names): "Say which library starts the app, with --product: \(names.joined(separator: ", "))."
            case .noProducts(let output): "`swift build --show-bin-path` failed: \(output)"
            case .noRuntime: "Swift's runtime (swiftCore.dll) is not on the PATH. Swift's installer puts it there."
            case .otherArchitecture(let arch): "The Swift runtime of this PC is for \(arch.rawValue). Package for the other architecture on a PC that has it."
            case .noLibrary(let name): """
                \(name) has no dynamic library for the Windows app to load. Add one to Package.swift:

                    products: [.library(name: "\(name)Bridge", type: .dynamic, targets: ["\(name)Bridge"])],
                    // in its target, with TepUI's product TepWinUI:
                    @_cdecl("\(TepWindowsRuntimePack.defaultEntrySymbol)")
                    public func \(TepWindowsRuntimePack.defaultEntrySymbol)() -> UInt64 {
                        TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createAppSession(MyApp()) } ?? 0
                    }
                """
            }
        }
    }
}

extension TepRunPlanner {
    /// Builds the app's library and the launcher, and starts it until its window is closed.
    static func planWindows(options: TepRunOptions, arch: TepArch, runner: any TepCommandRunner) throws -> TepRunPlan {
        let project = try TepWindowsProject.find(packagePath: options.packagePath, product: options.product, runner: runner)
        let package = ["--package-path", options.packagePath, "-c", options.configuration]
        let products = runner.run(executable: "swift", arguments: ["build"] + package + ["--show-bin-path"], environment: [:])
        let folder = products.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard products.succeeded, !folder.isEmpty else { throw TepWindowsProject.Problem.noProducts(products.stderr) }
        let launcher = "\(options.outputDir)/windows"
        return TepRunPlan(targetOS: .windows, packagePlan: nil, launchCommands: [
            TepPlannedCommand(
                executable: "swift", arguments: ["build"] + package + ["--product", project.library],
                description: "Build \(project.library)"
            ),
            TepPlannedCommand(
                executable: "dotnet",
                arguments: [
                    "build", TepWindowsProject.launcherProject(tepuiPath: project.tepuiPath, scratchPath: "\(options.packagePath)/.build"),
                    "-c", "Release", "-p:Platform=\(arch == .arm64 ? "ARM64" : "x64")", "-o", launcher,
                ],
                description: "Build TepUI's launcher"
            ),
            TepPlannedCommand(
                executable: "\(launcher)/\(TepWindowsRuntimePack.launcherExecutable)",
                arguments: [
                    "--dll", "\(folder)/\(project.library).dll",
                    "--entry", options.sessionFactory ?? TepWindowsRuntimePack.defaultEntrySymbol, "--title", project.name,
                ],
                description: "Open \(project.name)"
            ),
        ])
    }
}
