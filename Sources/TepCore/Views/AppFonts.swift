import Foundation

/// The face of a font that the app names: one of its own files, or a family that the system may have.
package struct FontFace: Equatable, Hashable, Sendable, Codable {
    public var family: String
    /// Nil for a font of the system.
    public var file: String?
    /// Of the file, as in CSS, from 100 to 900.
    public var weight: Int?
    public var isItalic: Bool?
}

/// The font files among the app's resources, by the names in them. An app needs no list of them.
enum AppFonts {
    struct File: Equatable {
        var path = "", family = "", names: Set<String> = [], weight = 400, isItalic = false
    }

    /// Found once. (Only a test sets it.)
    nonisolated(unsafe) static var files: [File] = {
        let manager = FileManager.default
        func files(in folder: String) -> [String] {
            ((try? manager.contentsOfDirectory(atPath: folder)) ?? []).sorted().map { "\(folder)/\($0)" }
        }
        let roots = TepAssetCatalog.candidateRoots(bundle: nil).filter { !$0.contains(".xcassets") }
        var seen: Set<String> = []
        return roots.flatMap { root -> [String] in
            let own = files(in: root)
            return own + own.filter { ($0 as NSString).lastPathComponent.lowercased().contains("font") }.flatMap(files(in:))
        }
        .filter { ["ttf", "otf"].contains(($0 as NSString).pathExtension.lowercased()) && seen.insert($0).inserted }
        .compactMap { path in manager.contents(atPath: path).flatMap { read([UInt8]($0), path: path) } }
    }()

    /// The face for a name, which can be of a family or of one of its fonts, as `Lora-Bold`.
    static func face(named name: String, weight: Int, isItalic: Bool, in files: [File] = files) -> FontFace {
        let named = files.filter { $0.names.contains(name.lowercased()) }
        guard let base = named.first(where: { $0.weight == 400 && !$0.isItalic }) ?? named.first else { return FontFace(family: name) }
        let wanted = (weight: weight == 400 ? base.weight : weight, isItalic: isItalic || base.isItalic)
        func distance(_ file: File) -> Int { abs(file.weight - wanted.weight) + (file.isItalic == wanted.isItalic ? 0 : 1000) }
        let best = files.filter { $0.family == base.family }.min { distance($0) < distance($1) } ?? base
        return FontFace(family: best.family, file: best.path, weight: best.weight, isItalic: best.isItalic)
    }

    /// Reads the tables `name` and `OS/2` of a TrueType or OpenType font.
    static func read(_ bytes: [UInt8], path: String) -> File? {
        func number(_ place: Int, _ count: Int = 2) -> Int {
            guard place >= 0, place + count <= bytes.count else { return 0 }
            return bytes[place..<place + count].reduce(0) { $0 << 8 | Int($1) }
        }
        var tables: [String: Int] = [:]
        for index in 0..<number(4) {
            let entry = 12 + 16 * index
            guard entry + 16 <= bytes.count else { return nil }
            tables[String(decoding: bytes[entry..<entry + 4], as: UTF8.self)] = number(entry + 8, 4)
        }
        guard let start = tables["name"] else { return nil }
        // 1 is the family of up to four fonts, 4 the full name, 6 the one in PostScript, and 16 the whole family.
        var names: [Int: String] = [:]
        for index in 0..<number(start + 2) {
            let entry = start + 6 + 12 * index, kind = number(entry + 6)
            let from = start + number(start + 4) + number(entry + 10), to = from + number(entry + 8)
            guard [1, 4, 6, 16].contains(kind), to <= bytes.count, from < to else { continue }
            let isWide = number(entry) != 1, isEnglish = number(entry + 4) == (isWide ? 0x409 : 0)
            guard names[kind] == nil || isEnglish else { continue }
            names[kind] = isWide ? String(decoding: stride(from: from, to: to - 1, by: 2).map { UInt16(number($0)) }, as: UTF16.self)
                : String(decoding: bytes[from..<to], as: UTF8.self)
        }
        guard let family = names[16] ?? names[1] else { return nil }
        let style = tables["OS/2"]
        return File(path: path, family: family, names: Set(names.values.map { $0.lowercased() }),
                    weight: style.map { number($0 + 4) } ?? 400, isItalic: style.map { number($0 + 62) & 1 == 1 } ?? false)
    }
}

extension Font {
    /// Nil for the system's own font.
    package var face: FontFace? {
        name.map { AppFonts.face(named: $0, weight: fontWeight.cssValue, isItalic: isItalic) }
    }
}
