import Foundation
@testable import TepCore
@testable import TepWinUI
import Testing

/// An update has all properties of its widget, but the data of an image only if that is another one.
@Suite("Image data on the wire")
@MainActor
struct ImageSentOnceTests {
    private func image(_ data: Data?, opacity: Double) -> WidgetDescriptor {
        var props = WidgetProperties()
        props.imageData = data
        props.opacity = opacity
        return WidgetDescriptor(kind: .image, properties: props)
    }

    private func sent(_ backend: WinUI3Backend) throws -> [WinUIMutationOp] {
        try JSONDecoder().decode(WinUIMutationBatch.self, from: backend.drainEncodedBatchJSON()).mutations
    }

    @Test("An image that only fades is not sent again")
    func sameDataIsSentOnce() throws {
        let backend = WinUI3Backend(), picture = Data([1, 2, 3])
        let handle = backend.createWidget(image(picture, opacity: 0))
        #expect(try sent(backend).map(\.widget?.imageDataBase64) == ["AQID"])

        for opacity in [0.5, 1] {
            backend.updateWidget(handle, descriptor: image(Data([1, 2, 3]), opacity: opacity))
            let update = try #require(try sent(backend).first)
            #expect(update.keepsImageData == true)
            #expect(update.widget?.imageDataBase64 == nil)
            #expect(update.widget?.opacity == opacity)
        }
    }

    @Test("Another picture is sent, also after there was none, and in the same batch")
    func otherDataIsSent() throws {
        let backend = WinUI3Backend()
        let handle = backend.createWidget(image(nil, opacity: 1))
        for data in [Data([1]), Data([2]), nil, Data([2]), Data([2])] {
            backend.updateWidget(handle, descriptor: image(data, opacity: 1))
        }
        let updates = try sent(backend).dropFirst()
        #expect(updates.map(\.widget?.imageDataBase64) == ["AQ==", "Ag==", nil, "Ag==", nil])
        #expect(updates.map(\.keepsImageData) == [nil, nil, nil, nil, true])
    }

    @Test("Another widget with the same picture gets it too")
    func eachWidgetHasItsOwn() throws {
        let backend = WinUI3Backend()
        backend.destroyWidget(backend.createWidget(image(Data([1]), opacity: 1)))
        _ = backend.createWidget(image(Data([1]), opacity: 1))
        #expect(try sent(backend).map(\.widget?.imageDataBase64) == ["AQ==", nil, "AQ=="])
    }
}
