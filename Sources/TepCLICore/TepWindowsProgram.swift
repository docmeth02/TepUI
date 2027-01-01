import Foundation

/// Gives a Windows program (.exe) the name, version and icon of the app. Written for any system, as Windows' own
/// functions for this are only there. The rest of its resources stays, such as the manifest that Windows App SDK starts by.
struct TepWindowsProgram {
    struct Icon: Equatable {
        /// The width and height in pixels, up to 256.
        var size: Int
        /// A PNG, or a bitmap as it is in an .ico file.
        var data: Data
        var bitCount = 32
    }

    enum Problem: Error, CustomStringConvertible {
        case notAProgram
        case noRoom
        case notAnIcon(String)

        var description: String {
            switch self {
            case .notAProgram: "TepUI's launcher is not a 64-bit Windows program."
            case .noRoom: "TepUI's launcher has no room for the app's name and icon."
            case .notAnIcon(let path): "\(path) is not an .ico file."
            }
        }
    }

    var name: String
    var version: String
    var publisher: String
    /// None keeps the program's own.
    var icons: [Icon] = []

    // MARK: Icons

    static func icons(inFile path: String) throws -> [Icon] {
        guard let file = FileManager.default.contents(atPath: path).map(Bytes.init), file.data.count >= 6,
              file.u16(0) == 0, file.u16(2) == 1, file.u16(4) > 0 else { throw Problem.notAnIcon(path) }
        return try (0..<Int(file.u16(4))).map { index in
            let at = 6 + index * 16
            guard at + 16 <= file.data.count else { throw Problem.notAnIcon(path) }
            let (length, start) = (Int(file.u32(at + 8)), Int(file.u32(at + 12)))
            guard start + length <= file.data.count else { throw Problem.notAnIcon(path) }
            let size = Int(file.data[at])
            return Icon(size: size == 0 ? 256 : size, data: Data(file.data[start..<start + length]), bitCount: Int(file.u16(at + 6)))
        }
    }

    /// Those of the package's `AppIcon` that aren't too large, one of each size.
    static func icons(ofPackageAt path: String) -> [Icon] {
        guard let largest = TepAndroidProject.appIcon(in: path) else { return [] }
        let folder = URL(fileURLWithPath: largest).deletingLastPathComponent().path
        var found: [Int: Icon] = [:]
        for file in ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted() {
            guard let size = TepAndroidProject.pngWidth("\(folder)/\(file)"), size <= 256, found[size] == nil,
                  let data = FileManager.default.contents(atPath: "\(folder)/\(file)") else { continue }
            found[size] = Icon(size: size, data: data)
        }
        return found.values.sorted { $0.size < $1.size }
    }

    // MARK: The program

    /// The changed program. Its resources are in a new section at the end; the old ones stay behind unused.
    func applied(to program: Data) throws -> Data {
        var file = Bytes(program)
        guard file.data.count > 0x40, file.u16(0) == 0x5A4D else { throw Problem.notAProgram }
        let header = Int(file.u32(0x3C))
        guard header + 0x108 < file.data.count, file.u32(header) == 0x4550, file.u16(header + 24) == 0x20B else { throw Problem.notAProgram }
        let count = Int(file.u16(header + 6)), optional = header + 24, sections = optional + Int(file.u16(header + 20))
        let (sectionAlignment, fileAlignment) = (Int(file.u32(optional + 32)), Int(file.u32(optional + 36)))
        let new = sections + count * 40
        guard sectionAlignment > 0, fileAlignment > 0, new + 40 <= Int(file.u32(optional + 60)), new + 40 <= file.data.count,
              file.data[new..<new + 40].allSatisfy({ $0 == 0 }) else { throw Problem.noRoom }

        struct Section { let address, size, start, length: Int }
        let all = (0..<count).map { index in
            let at = sections + index * 40
            return Section(
                address: Int(file.u32(at + 12)), size: Int(file.u32(at + 8)), start: Int(file.u32(at + 20)), length: Int(file.u32(at + 16))
            )
        }
        func place(_ address: Int) throws -> Int {
            guard let section = all.first(where: { $0.address <= address && address < $0.address + max($0.size, $0.length) }) else { throw Problem.notAProgram }
            return section.start + address - section.address
        }

        let directory = optional + 112 + 2 * 8
        var resources: [Resource] = []
        if file.u32(directory) != 0 { resources = try Self.resources(of: file, at: place(Int(file.u32(directory))), place: place) }
        resources.removeAll { $0.type == .number(16) || !icons.isEmpty && [.number(3), .number(14)].contains($0.type) }
        resources += own

        let address = align(all.map { $0.address + max($0.size, $0.length) }.max() ?? 0, sectionAlignment)
        let section = Self.section(of: resources, at: address)
        file.data.append(Data(count: align(file.data.count, fileAlignment) - file.data.count))
        let start = file.data.count, length = align(section.count, fileAlignment)
        file.data.append(section)
        file.data.append(Data(count: length - section.count))

        file.data.replaceSubrange(new..<new + 8, with: Array(".rsrc2".utf8) + [0, 0])
        for (offset, value) in [(8, section.count), (12, address), (16, length), (20, start), (36, 0x4000_0040)] { file.set(new + offset, UInt32(value)) }
        file.set16(header + 6, UInt16(count + 1))
        file.set(optional + 8, file.u32(optional + 8) + UInt32(length)) // initialized data
        file.set(optional + 56, UInt32(align(address + section.count, sectionAlignment))) // the whole program in memory
        file.set(optional + 64, 0) // a checksum, which only drivers need
        file.set(directory, UInt32(address))
        file.set(directory + 4, UInt32(section.count))
        // A signature is no longer true.
        file.set(optional + 112 + 4 * 8, 0)
        file.set(optional + 112 + 4 * 8 + 4, 0)
        return file.data
    }

    // MARK: Resources

    enum ID: Hashable {
        case name(String), number(Int)

        /// Names come first, each kind in its order.
        static func isBefore(_ first: ID, _ second: ID) -> Bool {
            switch (first, second) {
            case (.name(let one), .name(let other)): one < other
            case (.number(let one), .number(let other)): one < other
            case (.name, .number): true
            case (.number, .name): false
            }
        }
    }

    struct Resource: Equatable {
        var type, name: ID
        var language: Int
        var data: Data
    }

    static func resources(of program: Data) throws -> [Resource] {
        let file = Bytes(program)
        let header = Int(file.u32(0x3C)), sections = header + 24 + Int(file.u16(header + 20))
        return try resources(of: file, at: nil) { address in
            for at in stride(from: sections, to: sections + Int(file.u16(header + 6)) * 40, by: 40) {
                let start = Int(file.u32(at + 12))
                if start <= address, address < start + Int(max(file.u32(at + 8), file.u32(at + 16))) { return Int(file.u32(at + 20)) + address - start }
            }
            throw Problem.notAProgram
        }
    }

    private static func resources(of file: Bytes, at root: Int?, place: (Int) throws -> Int) throws -> [Resource] {
        let root = try root ?? place(Int(file.u32(Int(file.u32(0x3C)) + 24 + 112 + 16)))
        func entries(_ table: Int) -> [(ID, Int)] {
            (0..<Int(file.u16(table + 12)) + Int(file.u16(table + 14))).map { index in
                let id = Int(file.u32(table + 16 + index * 8)), target = Int(file.u32(table + 20 + index * 8)) & 0x7FFF_FFFF
                guard id & 0x8000_0000 != 0 else { return (.number(id), target) }
                let name = root + id & 0x7FFF_FFFF
                return (.name(String(decoding: (0..<Int(file.u16(name))).map { file.u16(name + 2 + $0 * 2) }, as: UTF16.self)), target)
            }
        }
        var found: [Resource] = []
        for (type, names) in entries(root) {
            for (name, languages) in entries(root + names) {
                for (language, leaf) in entries(root + languages) {
                    guard case .number(let language) = language else { continue }
                    let start = try place(Int(file.u32(root + leaf))), length = Int(file.u32(root + leaf + 4))
                    guard start + length <= file.data.count else { throw Problem.notAProgram }
                    found.append(Resource(type: type, name: name, language: language, data: Data(file.data[start..<start + length])))
                }
            }
        }
        return found
    }

    /// Tables first, then the names, what tells of each resource, and the resources.
    private static func section(of resources: [Resource], at address: Int) -> Data {
        let types = Dictionary(grouping: resources, by: \.type).sorted { ID.isBefore($0.key, $1.key) }
            .map { ($0.key, Dictionary(grouping: $0.value, by: \.name).sorted { ID.isBefore($0.key, $1.key) }.map { ($0.key, $0.value.sorted { $0.language < $1.language }) }) }
        let tables = 16 + types.reduce(0) { $0 + 24 + $1.1.reduce(0) { $0 + 24 + $1.1.count * 8 } }
        var names = Data(), nameOffsets: [String: Int] = [:]
        func reference(_ id: ID) -> UInt32 {
            switch id {
            case .number(let number): return UInt32(number)
            case .name(let name):
                let offset = nameOffsets[name] ?? {
                    let offset = tables + names.count
                    nameOffsets[name] = offset
                    names.append(Bytes.words([UInt16(name.utf16.count)] + Array(name.utf16)))
                    return offset
                }()
                return UInt32(offset) | 0x8000_0000
            }
        }
        for resource in resources { _ = (reference(resource.type), reference(resource.name)) }
        let leaves = align(tables + names.count, 4)
        var section = Bytes(Data(count: align(leaves + resources.count * 16, 8)))
        section.data.replaceSubrange(tables..<tables + names.count, with: names)

        func table(at offset: Int, _ entries: [(ID, Int)]) {
            let named = entries.count { if case .name = $0.0 { true } else { false } }
            section.set16(offset + 12, UInt16(named))
            section.set16(offset + 14, UInt16(entries.count - named))
            for (index, entry) in entries.enumerated() {
                section.set(offset + 16 + index * 8, reference(entry.0))
                section.set(offset + 20 + index * 8, UInt32(entry.1))
            }
        }
        var next = 16 + types.count * 8, leaf = leaves
        var typeEntries: [(ID, Int)] = []
        for (type, all) in types {
            let typeTable = next
            next += 16 + all.count * 8
            typeEntries.append((type, typeTable | 0x8000_0000))
            var nameEntries: [(ID, Int)] = []
            for (name, languages) in all {
                nameEntries.append((name, next | 0x8000_0000))
                var languageEntries: [(ID, Int)] = []
                for resource in languages {
                    languageEntries.append((.number(resource.language), leaf))
                    section.set(leaf, UInt32(address + section.data.count))
                    section.set(leaf + 4, UInt32(resource.data.count))
                    section.data.append(resource.data)
                    section.data.append(Data(count: align(section.data.count, 8) - section.data.count))
                    leaf += 16
                }
                table(at: next, languageEntries)
                next += 16 + languages.count * 8
            }
            table(at: typeTable, nameEntries)
        }
        table(at: 0, typeEntries)
        return section.data
    }

    /// The app's version, and its icons if there are any. The first icon has the number that C# gives a program's own.
    private var own: [Resource] {
        var all = [Resource(type: .number(16), name: .number(1), language: 0, data: versionInfo)]
        guard !icons.isEmpty else { return all }
        var group = Bytes.words([0, 1, UInt16(icons.count)])
        for (index, icon) in icons.enumerated() {
            let side = UInt8(truncatingIfNeeded: icon.size)
            group.append(contentsOf: [side, side, 0, 0])
            group.append(Bytes.words([1, UInt16(icon.bitCount)]))
            group.append(Bytes.words([UInt16(truncatingIfNeeded: icon.data.count), UInt16(truncatingIfNeeded: icon.data.count >> 16), UInt16(index + 1)]))
            all.append(Resource(type: .number(3), name: .number(index + 1), language: 0, data: icon.data))
        }
        all.append(Resource(type: .number(14), name: .number(32512), language: 0, data: group))
        return all
    }

    // MARK: Version

    /// Task Manager, "Open with" and the file's properties show these.
    private var versionInfo: Data {
        let parts = TepNSISGenerator.normalizedFourPartVersion(version).split(separator: ".").map { UInt32(UInt16(clamping: Int($0) ?? 0)) }
        let numbers = parts + Array(repeating: 0, count: max(0, 4 - parts.count))
        let (high, low) = (numbers[0] << 16 | numbers[1], numbers[2] << 16 | numbers[3])
        let fixed: [UInt32] = [0xFEEF_04BD, 0x1_0000, high, low, high, low, 0x3F, 0, 0x4_0004, 1, 0, 0, 0]
        let texts = [
            ("CompanyName", publisher), ("FileDescription", name), ("FileVersion", version), ("InternalName", name),
            ("OriginalFilename", "\(name).exe"), ("ProductName", name), ("ProductVersion", version),
        ]
        let strings = texts.map { key, text in
            Self.block(key, value: Bytes.words(Array(text.utf16) + [0]), length: text.utf16.count + 1, isText: true)
        }
        return Self.block("VS_VERSION_INFO", value: Bytes.words(fixed.flatMap { [UInt16(truncatingIfNeeded: $0), UInt16($0 >> 16)] }), length: 52, children: [
            Self.block("StringFileInfo", isText: true, children: [Self.block("040904B0", isText: true, children: strings)]),
            Self.block("VarFileInfo", isText: true, children: [Self.block("Translation", value: Bytes.words([0x409, 0x4B0]), length: 4)]),
        ])
    }

    private static func block(_ key: String, value: Data = Data(), length: Int = 0, isText: Bool = false, children: [Data] = []) -> Data {
        var block = Bytes.words([0, UInt16(length), isText ? 1 : 0] + Array(key.utf16) + [0])
        for part in [value] + children where !part.isEmpty {
            block.append(Data(count: align(block.count, 4) - block.count))
            block.append(part)
        }
        var all = Bytes(block)
        all.set16(0, UInt16(block.count))
        return all.data
    }
}

private func align(_ value: Int, _ to: Int) -> Int { (value + to - 1) / to * to }

/// Numbers with their low byte first.
private struct Bytes {
    var data: Data

    init(_ data: Data) { self.data = data.startIndex == 0 ? data : Data(data) }

    func u16(_ at: Int) -> UInt16 { at + 2 <= data.count ? UInt16(data[at]) | UInt16(data[at + 1]) << 8 : 0 }
    func u32(_ at: Int) -> UInt32 { UInt32(u16(at)) | UInt32(u16(at + 2)) << 16 }
    mutating func set16(_ at: Int, _ value: UInt16) { (data[at], data[at + 1]) = (UInt8(truncatingIfNeeded: value), UInt8(value >> 8)) }
    mutating func set(_ at: Int, _ value: UInt32) {
        set16(at, UInt16(truncatingIfNeeded: value))
        set16(at + 2, UInt16(value >> 16))
    }

    static func words(_ words: [UInt16]) -> Data { Data(words.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }) }
}
