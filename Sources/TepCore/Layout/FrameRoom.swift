import Foundation

extension ModifierContext {
    /// The sides that a frame leaves to the view: without the padding inside of it.
    var widthInFrame: Double? { self.frame?.width.map { inside($0, \.leading, \.trailing) } }
    var heightInFrame: Double? { self.frame?.height.map { inside($0, \.top, \.bottom) } }
    var maxWidthInFrame: Double? { self.frame?.maxWidth.map { inside($0, \.leading, \.trailing) } }
    var maxHeightInFrame: Double? { self.frame?.maxHeight.map { inside($0, \.top, \.bottom) } }

    /// What the padding leaves of a size that is offered to the view with it.
    func widthInPadding(_ width: Double) -> Double { max(0, width - Double((self.padding?.leading ?? 0) + (self.padding?.trailing ?? 0))) }
    func heightInPadding(_ height: Double) -> Double { max(0, height - Double((self.padding?.top ?? 0) + (self.padding?.bottom ?? 0))) }

    private func inside(_ side: Double, _ first: KeyPath<EdgeInsets, CGFloat>, _ last: KeyPath<EdgeInsets, CGFloat>) -> Double {
        guard self.paddingInsideFrame == true, let padding = self.padding else { return side }
        return max(0, side - Double(padding[keyPath: first] + padding[keyPath: last]))
    }
}
