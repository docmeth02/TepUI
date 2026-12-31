#if !canImport(CoreGraphics) || !(os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS))
import Foundation
@testable import TepCore
@testable import TepWinUI
import Testing

@Suite("Large CGImage encoding")
@MainActor
struct LargeImageEncodingTests {
    private struct Chart: View {
        let image: CGImage
        var body: some View { Image(decorative: image, scale: 2) }
    }

    private func makeImage(width: Int, height: Int, shade: UInt8) throws -> CGImage {
        var rgba = [UInt8](repeating: shade, count: width * height * 4)
        for i in stride(from: 3, to: rgba.count, by: 4) { rgba[i] = 255 }
        let provider = try #require(CGDataProvider(data: Data(rgba) as CFData))
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        return try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider
        ))
    }

    private func shownNow(_ backend: MockBackend) throws -> WidgetProperties {
        try #require(backend.widgets.values.first { $0.descriptor.kind == .image }).descriptor.properties
    }

    /// The properties of the one image shown, once `ready` holds (or after five seconds).
    private func shown(
        _ backend: MockBackend, _ reconciler: Reconciler, until ready: (WidgetProperties) -> Bool
    ) async throws -> WidgetProperties {
        for _ in 0..<500 {
            let props = try shownNow(backend)
            if ready(props) { return props }
            try await Task.sleep(nanoseconds: 10_000_000)
            reconciler.flushIfNeeded()
        }
        return try shownNow(backend)
    }

    @Test("A large CGImage takes its place at once and is encoded after the body has run")
    func largeImageArrivesLater() async throws {
        let image = try makeImage(width: 640, height: 320, shade: 90)
        let backend = MockBackend(autoFlush: true)
        backend.largeImageData = .later
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Chart(image: image))

        // Mounting did not wait for the encoding, and the image already has its size.
        let first = try shownNow(backend)
        #expect(first.imageData == nil)
        #expect(first.imagePointWidth == 320)
        #expect(first.imagePointHeight == 160)

        let loaded = try await shown(backend, reconciler) { $0.imageData != nil }
        #expect(loaded.imageData != nil)
        #expect(loaded.imageData == image.encodingCache.cachedPNG)
        #expect(loaded.imagePointWidth == 320)
    }

    @Test("A host that needs the data at once gets it")
    func otherHostsEncodeInPlace() throws {
        let image = try makeImage(width: 640, height: 320, shade: 70)
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Chart(image: image))
        let props = try shownNow(backend)
        #expect(props.imageData != nil)
        #expect(props.imageData == image.encodingCache.cachedPNG)
    }

    @Test("A host that takes pixels gets them at once, and nothing is encoded", arguments: [(640, 320), (40, 20)])
    func pixelsAreNotEncoded(width: Int, height: Int) throws {
        let image = try makeImage(width: width, height: height, shade: 60)
        let backend = MockBackend(autoFlush: true)
        backend.largeImageData = .asPixels
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Chart(image: image))
        let props = try shownNow(backend)
        #expect(props.imagePixels == image)
        #expect(props.imageData == nil && image.encodingCache.cachedPNG == nil)
        #expect(props.imagePointWidth == Double(width) / 2 && props.imagePointHeight == Double(height) / 2)
        // For the places that need a file.
        #expect(props.encodedImageData == image.encodingCache.cachedPNG)
    }

    @Test("The WinUI host gets the pixels of the image that a widget shows, and only of that one")
    func winUICopiesPixels() throws {
        func image(_ rgba: [UInt8], _ alpha: CGImageAlphaInfo) throws -> CGImage {
            let provider = try #require(CGDataProvider(data: Data(rgba) as CFData))
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            return try #require(CGImage(
                width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue), provider: provider
            ))
        }
        let straight = try image([200, 100, 50, 255, 200, 100, 50, 51], .last)
        let multiplied = try image([40, 20, 10, 51, 0, 0, 0, 0], .premultipliedLast)
        let backend = WinUI3Backend()
        let reconciler = Reconciler(backend: backend)

        func pixels(of image: CGImage, count: Int = 8) throws -> [UInt8]? {
            let handle = try #require(backend.drainMutationBatch().compactMap { mutation -> WidgetHandle? in
                switch mutation {
                case .create(let handle, let descriptor), .update(let handle, let descriptor): descriptor.kind == .image ? handle : nil
                default: nil
                }
            }.last)
            var target = [UInt8](repeating: 7, count: count)
            let isCopied = target.withUnsafeMutableBufferPointer { backend.copyPixels(of: handle, number: image.encodingCache.number, to: $0) }
            return isCopied ? target : nil
        }

        reconciler.mount(Chart(image: straight))
        #expect(try pixels(of: straight) == [50, 100, 200, 255, 10, 20, 40, 51])
        reconciler.mount(Chart(image: multiplied))
        #expect(try pixels(of: multiplied) == [10, 20, 40, 51, 0, 0, 0, 0])
        reconciler.mount(Chart(image: straight))
        #expect(try pixels(of: multiplied) == nil)
        reconciler.mount(Chart(image: multiplied))
        #expect(try pixels(of: multiplied, count: 4) == nil)
    }

    @Test("The WinUI host gets the pixels of an image, but the file of one that it draws itself")
    func winUIGetsFileOfDrawnImage() throws {
        let image = Image(decorative: try makeImage(width: 20, height: 10, shade: 90), scale: 1)
        let backend = WinUI3Backend()
        let reconciler = Reconciler(backend: backend)
        let views = [image, image.resizable(), image.resizable(resizingMode: .tile), image.renderingMode(.template), image.resizable().interpolation(.none)]
        for (index, view) in views.enumerated() {
            reconciler.mount(view)
            let mutations = try JSONDecoder().decode(WinUIMutationBatch.self, from: backend.drainEncodedBatchJSON()).mutations
            let sent = try #require(mutations.last { $0.widget?.kind == "image" })
            #expect((sent.widget?.imagePixels != nil) == (index < 2), "\(index)")
            #expect((sent.widget?.imageDataBase64 != nil || sent.keepsImageData == true) == (index >= 2), "\(index)")
        }
    }

    @Test("Measuring a large image in ViewThatFits does not encode it")
    func measuringDoesNotEncode() async throws {
        let image = try makeImage(width: 640, height: 320, shade: 150)
        let backend = MockBackend(autoFlush: true)
        backend.largeImageData = .later
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ViewThatFits(in: .horizontal) {
            Chart(image: image)
            ScrollView(.horizontal) { Chart(image: image) }
        })
        // Nothing encoded it while mounting; the shown candidate then gets its data.
        #expect(try shownNow(backend).imageData == nil)
        let loaded = try await shown(backend, reconciler) { $0.imageData != nil }
        #expect(loaded.imageData != nil)
    }

    @Test("An image encoded already is shown at once")
    func encodedImageIsImmediate() throws {
        let image = try makeImage(width: 640, height: 320, shade: 40)
        let png = try #require(Image(decorative: image, scale: 2).rawData)
        let backend = MockBackend(autoFlush: true)
        backend.largeImageData = .later
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Chart(image: image))
        #expect(try shownNow(backend).imageData == png)
    }

    @Test("Replacing an image before it is encoded shows the new one")
    func replacedWhileEncoding() async throws {
        let old = try makeImage(width: 640, height: 320, shade: 10)
        let new = try makeImage(width: 600, height: 300, shade: 200)
        let backend = MockBackend(autoFlush: true)
        backend.largeImageData = .later
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Chart(image: old))
        reconciler.mount(Chart(image: new))
        let props = try await shown(backend, reconciler) { $0.imageData != nil && $0.imagePointWidth == 300 }
        #expect(props.imagePointWidth == 300)
        #expect(props.imageData != nil)
        #expect(props.imageData == new.encodingCache.cachedPNG)
    }

    @Test("Modifiers keep a large image's pixels")
    func modifiersKeepTheImage() throws {
        let image = try makeImage(width: 640, height: 320, shade: 120)
        let fitted = Image(decorative: image, scale: 2).resizable().aspectRatio(contentMode: .fit)
        #expect(fitted.rawData != nil)
        #expect(fitted.rawData == image.encodingCache.cachedPNG)
    }
}
#endif
