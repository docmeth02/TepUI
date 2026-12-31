import Foundation

/// The size of a window, shared by the environments of everything in it. They find its new size
/// here after a resize, so only the views that read it have to be evaluated again.
final class WindowSize {
    /// What covers the window's content, such as a camera, in the window's own space.
    private var occlusions: [CGRect] = []
    private struct Reader { weak var source: PositionSource? }
    private var readersOfOcclusions: [ObjectIdentifier: Reader] = [:]

    func occlusions(for source: PositionSource) -> [CGRect] {
        readersOfOcclusions[ObjectIdentifier(source)] = Reader(source: source)
        return occlusions
    }

    @MainActor
    func setOcclusions(_ places: [CGRect]) {
        guard occlusions != places else { return }
        occlusions = places
        readersOfOcclusions = readersOfOcclusions.filter { $0.value.source != nil }
        for reader in readersOfOcclusions.values { reader.source?.onChange?() }
    }
    var size: CGSize

    init(_ size: CGSize) {
        self.size = size
    }

    /// Whether a window's size was read since this was last set to false. The reconciler does
    /// that around the evaluation of each view, to find the ones that read it.
    nonisolated(unsafe) static var wasRead = false
}

/// The size of a `GeometryReader`, for what is in it. An object, so that a new size changes the
/// environment only of what reads it.
final class ContainerSize {
    var width: CGFloat?
    var height: CGFloat?
    /// What this is in.
    weak var around: ContainerSize?
    /// Whether this has no size of its own, and what is in it reads that of what is around.
    var hasSizeAround = false
    var givenWidth: CGFloat? { hasSizeAround ? around?.givenWidth : width }
    var givenHeight: CGFloat? { hasSizeAround ? around?.givenHeight : height }

    /// Whether the host hasn't said yet how large this is.
    private(set) var isGuess = false
    private var hasWaited = false
    private var waiting: [@MainActor () -> Void] = []

    /// The one whose size what appears in here has to wait for.
    var unknown: ContainerSize? { isGuess ? self : around?.unknown }

    @MainActor func afterFirstSize(_ start: @escaping @MainActor () -> Void) { waiting.append(start) }

    /// One that is hidden may never get a size, so the wait has an end.
    @MainActor func waitForSize() {
        guard !isGuess, !hasWaited else { return }
        (isGuess, hasWaited) = (true, true)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            self?.endWait()
        }
    }

    /// What is evaluated from here on needn't wait. The others are for `endWait`.
    @MainActor func isKnownNow() { isGuess = false }

    @MainActor func endWait() {
        isGuess = false
        guard !waiting.isEmpty else { return }
        let all = waiting
        waiting = []
        for start in all { start() }
    }

    var readWidth: CGFloat? {
        let width = givenWidth
        if width != nil { WindowSize.wasRead = true }
        return width
    }
    var readHeight: CGFloat? {
        let height = givenHeight
        if height != nil { WindowSize.wasRead = true }
        return height
    }
}

extension ViewNode {
    /// `environment` for what is in this in a room of `width`. The height stays that of what this is in.
    /// Only what reads the size is evaluated again when that changes: see `Reconciler.containerSizeChanged`.
    func environment(_ environment: EnvironmentValues, inWidth width: CGFloat) -> (environment: EnvironmentValues, isNewSize: Bool) {
        let size = containerSize ?? ContainerSize()
        containerSize = size
        let old = (size.givenWidth, size.givenHeight)
        size.hasSizeAround = false
        size.width = width
        size.height = environment.ownViewportHeight ?? environment.container?.readHeight
        var inside = environment
        size.around = environment.container
        inside.container = size
        inside.ownViewportWidth = nil
        inside.ownViewportHeight = nil
        return (inside, old != (size.width, size.height))
    }

    /// `environment` for what has the whole room now, and had or gets a part of it at another time. In the plain
    /// one everything inside would be looked through at each such change, as its container would be another one.
    func environmentInWholeRoom(_ environment: EnvironmentValues) -> (environment: EnvironmentValues, isNewSize: Bool) {
        let size = containerSize ?? ContainerSize()
        containerSize = size
        let old = (size.givenWidth, size.givenHeight)
        size.hasSizeAround = true
        size.around = environment.container
        var inside = environment
        inside.container = size
        return (inside, old != (size.givenWidth, size.givenHeight))
    }
}

public extension EnvironmentValues {
    /// Current viewport size used by size-aware containers (`ViewThatFits`, custom `Layout`):
    /// the window's, or that of a container that knows its own.
    var viewportSize: CGSize {
        get { CGSize(width: viewportWidth, height: viewportHeight) }
        set {
            viewportWidth = newValue.width
            viewportHeight = newValue.height
        }
    }
}

extension EnvironmentValues {
    /// Whether the size of the window can be read from this.
    var hasWindowSize: Bool {
        (ownViewportWidth ?? container?.givenWidth) == nil || (ownViewportHeight ?? container?.givenHeight) == nil
    }

    /// Setting one side leaves the other the window's, without reading it.
    var viewportWidth: CGFloat {
        get { ownViewportWidth ?? container?.readWidth ?? sizeOfWindow.width }
        set { ownViewportWidth = newValue }
    }

    var viewportHeight: CGFloat {
        get { ownViewportHeight ?? container?.readHeight ?? sizeOfWindow.height }
        set { ownViewportHeight = newValue }
    }

    var sizeOfWindow: CGSize {
        guard let windowSize else { return CGSize(width: 1024, height: 768) }
        WindowSize.wasRead = true
        return windowSize.size
    }

    /// Makes both sides those of `other`, without reading them.
    mutating func takeSize(of other: EnvironmentValues) {
        (windowSize, container) = (other.windowSize, other.container)
        (ownViewportWidth, ownViewportHeight) = (other.ownViewportWidth, other.ownViewportHeight)
    }

    /// Makes both sides those of `window`.
    mutating func follow(_ window: WindowSize) {
        windowSize = window
        ownViewportWidth = nil
        ownViewportHeight = nil
        container = nil
    }

    func follows(_ window: WindowSize) -> Bool {
        windowSize === window && ownViewportWidth == nil && ownViewportHeight == nil && container == nil
    }
}
