import Foundation
import SwiftUI

/// What styles, effects, a split and a loaded picture look like, on white and with plain colors to compare.
struct LooksScreen: View {
    private static let picture = "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEElEQVR4nGNgYPiPAw0pCQCpcD/BFMrqcwAAAABJRU5ErkJggg=="
    @State private var words = ""
    private let red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)

    private func box(_ name: String, width: CGFloat = 60, height: CGFloat = 40, _ view: some View) -> some View {
        ZStack { view }.frame(width: width, height: height)
            .accessibilityElement(children: .ignore).accessibilityLabel(name)
    }

    private var file: URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("looks.png")
        try? Data(base64Encoded: Self.picture)?.write(to: file)
        return file
    }

    var body: some View {
        VStack(spacing: 6) {
            Text("looks")
            HStack(spacing: 6) {
                box("blurred", HStack(spacing: 0) { red; blue }.blur(radius: 6))
                box("masked", red.mask(Circle()))
                box("mixed", ZStack { Color(red: 0, green: 1, blue: 1); Color(red: 1, green: 0, blue: 1).blendMode(.multiply) })
                box("material", ZStack { HStack(spacing: 0) { red; blue }; Rectangle().fill(.ultraThinMaterial) })
                box("glass", ZStack { red; Color.clear.glassEffect() })
            }
            HStack(spacing: 6) {
                box("loaded", AsyncImage(url: file) { $0.resizable() } placeholder: { red })
                box("split", width: 200, HSplitView { red; blue })
            }
            GroupBox("Titled") { red.frame(width: 60, height: 20).accessibilityLabel("within") }.frame(width: 200)
            HStack(spacing: 6) {
                box("plainField", width: 150, height: 56, TextField("", text: $words).textFieldStyle(.plain))
                box("borderedField", width: 150, height: 56, TextField("", text: $words).textFieldStyle(.roundedBorder))
            }
            HStack(spacing: 6) {
                box("plainList", width: 150, height: 90, List { Text(" ").listRowBackground(red) }.listStyle(.plain))
                box("insetList", width: 150, height: 90, List { Text(" ").listRowBackground(red) }.listStyle(.insetGrouped))
            }
            ContentUnavailableView("No trees", systemImage: "leaf", description: Text("Plant one"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.white)
    }
}
