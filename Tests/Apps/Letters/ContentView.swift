import SwiftUI

struct LetterPage: View {
    @Binding var letter: Letter

    var body: some View {
        Form {
            TextField("Text", text: $letter.text)
            LabeledContent("Words", value: "\(letter.text.split(separator: " ").count)")
        }
        .formStyle(.grouped)
    }
}
