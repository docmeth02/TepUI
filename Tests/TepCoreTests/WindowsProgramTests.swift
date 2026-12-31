import Foundation
import Testing
@testable import TepCLICore

@Suite("The app's name and icon on a Windows program")
struct WindowsProgramTests {
    /// The least that is a program: one section with some code, and room for more in its header.
    private var program: Data {
        var file = [UInt8](repeating: 0, count: 0x400)
        func set(_ at: Int, _ value: UInt32, bytes: Int = 4) { for i in 0..<bytes { file[at + i] = UInt8(truncatingIfNeeded: value >> (8 * i)) } }
        set(0, 0x5A4D, bytes: 2)
        set(0x3C, 0x80)
        set(0x80, 0x4550)
        set(0x86, 1, bytes: 2) // sections
        set(0x94, 240, bytes: 2) // the size of the optional header
        set(0x98, 0x20B, bytes: 2)
        set(0x98 + 32, 0x1000)
        set(0x98 + 36, 0x200)
        set(0x98 + 56, 0x2000)
        set(0x98 + 60, 0x200)
        let section = 0x98 + 240
        for (offset, value) in [(8, 0x10), (12, 0x1000), (16, 0x200), (20, 0x200)] as [(Int, UInt32)] { set(section + offset, value) }
        return Data(file)
    }

    private func text(_ data: Data) -> String {
        String(decoding: stride(from: 0, to: data.count - 1, by: 2).map { UInt16(data[data.startIndex + $0]) | UInt16(data[data.startIndex + $0 + 1]) << 8 }, as: UTF16.self)
    }

    @Test("A program gets the name, version and icons of the app, and keeps its other resources")
    func named() throws {
        let pictures = [TepWindowsProgram.Icon(size: 32, data: Data([1, 2, 3])), .init(size: 256, data: Data(repeating: 7, count: 70_000))]
        let first = TepWindowsProgram(name: "Größe", version: "1.2.3", publisher: "Someone", icons: pictures)
        let once = try first.applied(to: program)
        let resources = try TepWindowsProgram.resources(of: once)
        #expect(resources.map(\.type) == [.number(3), .number(3), .number(14), .number(16)])
        #expect(resources.prefix(2).map(\.data) == pictures.map(\.data))
        #expect(resources[2].name == .number(32512), "the number that TepUI's host looks for")
        #expect(Array(resources[2].data.prefix(8)) == [0, 0, 1, 0, 2, 0, 32, 32] && resources[2].data[20] == 0, "256 is written as 0")
        for part in ["Größe.exe", "1.2.3", "Someone"] { #expect(text(resources[3].data).contains(part)) }
        #expect(once.prefix(0x86).elementsEqual(program.prefix(0x86)) && once[0x200..<0x400].elementsEqual(program[0x200..<0x400]))

        // Without icons it keeps those it has.
        let twice = try TepWindowsProgram(name: "Other", version: "2", publisher: "").applied(to: once)
        let kept = try TepWindowsProgram.resources(of: twice)
        #expect(kept.dropLast() == resources.dropLast())
        let version = text(try #require(kept.last).data)
        #expect(version.contains("Other.exe") && !version.contains("Größe"))
    }

    @Test("What isn't a program, or an icon, is refused")
    func refused() throws {
        let own = TepWindowsProgram(name: "App", version: "1", publisher: "")
        #expect(throws: TepWindowsProgram.Problem.self) { try own.applied(to: Data("#!/bin/sh".utf8)) }
        #expect(throws: TepWindowsProgram.Problem.self) { try own.applied(to: program.prefix(0x90)) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).ico")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data([0, 0, 1, 0, 9, 0]).write(to: file)
        #expect(throws: TepWindowsProgram.Problem.self) { try TepWindowsProgram.icons(inFile: file.path) }
    }

    @Test("Icons come from an .ico file, or from the package's asset catalog")
    func icons() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let own = try TepWindowsProgram.icons(inFile: root.appendingPathComponent("Assets/TepUI.ico").path)
        #expect(own.count > 1 && own.allSatisfy { !$0.data.isEmpty } && own.contains { $0.size == 256 })

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let set = folder.appendingPathComponent("Assets.xcassets/AppIcon.appiconset")
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        for size in [1024, 256, 16] {
            let head: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, UInt8(size >> 8), UInt8(size & 255), 0, 0, 0, 0]
            try Data(head).write(to: set.appendingPathComponent("icon\(size).png"))
        }
        #expect(TepWindowsProgram.icons(ofPackageAt: folder.path).map(\.size) == [16, 256])
        #expect(TepWindowsProgram.icons(ofPackageAt: set.path).isEmpty)
    }
}
