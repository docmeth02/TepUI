import SwiftUI

/// Texts whose places tell how wide their letters are.
struct FontsScreen: View {
    private let word = "Hamburgefonts "

    var body: some View {
        VStack(alignment: .leading) {
            Group {
                Text(word + "s")
                Text(word + "c").fontWidth(.condensed)
                Text(word + "p").fontWidth(.compressed)
                Text(word + "e").fontWidth(.expanded)
                Text(word + "f").fontDesign(.serif)
                Text("\(Text(word).fontWidth(.condensed))r")
            }
            .font(.system(size: 24)).fixedSize()
            // In this font of the app's, each letter is a block as wide as it is high.
            Text("blocks").font(.custom("Tep Blocks", size: 24))
            Button("button") {}.font(.custom("TepBlocks-Regular", size: 24)).buttonStyle(.plain)
            Text("\(Text("part").font(.custom("Tep Blocks", fixedSize: 24)))")
            TextField("prompt", text: .constant("field")).textFieldStyle(.plain).font(.custom("Tep Blocks", size: 24))
                .frame(width: 200).accessibilityLabel("field in blocks")
            Text(word + "n").font(.custom("No Such Font", size: 24))
            Canvas { context, _ in context.draw(Text("ab").font(.custom("Tep Blocks", size: 24)), at: .zero, anchor: .topLeading) }
                .frame(width: 100, height: 24).accessibilityLabel("drawn blocks").accessibilityAddTraits(.isImage)
            Canvas { context, _ in
                context.draw(Text(word + "x").font(.system(size: 24)).fontWidth(.condensed), at: .zero, anchor: .topLeading)
            }
            .frame(width: 250, height: 40)
        }
    }
}
