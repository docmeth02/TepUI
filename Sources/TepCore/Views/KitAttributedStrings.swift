#if !canImport(Darwin)
import Foundation

// What UIKit and AppKit add to Foundation's NSAttributedString: names for the attributes, and paragraph styles.

public extension NSAttributedString.Key {
    /// A `UIFont` or `NSFont`.
    static let font = Self("NSFont")
    /// A `UIColor` or `NSColor`, as is `backgroundColor`.
    static let foregroundColor = Self("NSColor")
    static let backgroundColor = Self("NSBackgroundColor")
    /// A number, as is `baselineOffset`.
    static let kern = Self("NSKern")
    static let baselineOffset = Self("NSBaselineOffset")
    /// The raw value of an `NSUnderlineStyle`.
    static let underlineStyle = Self("NSUnderline")
    static let strikethroughStyle = Self("NSStrikethrough")
    /// A `URL` or a string.
    static let link = Self("NSLink")
    static let paragraphStyle = Self("NSParagraphStyle")
}

public struct NSUnderlineStyle: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let single = Self(rawValue: 1)
    public static let thick = Self(rawValue: 2)
    public static let double = Self(rawValue: 9)
    public static let patternDot = Self(rawValue: 0x100)
    public static let patternDash = Self(rawValue: 0x200)
    public static let byWord = Self(rawValue: 0x8000)
}

public enum NSTextAlignment: Int, Sendable { case left, center, right, justified, natural }

public enum NSLineBreakMode: Int, Sendable {
    case byWordWrapping, byCharWrapping, byClipping, byTruncatingHead, byTruncatingTail, byTruncatingMiddle
}

/// As in SwiftUI, a `Text` doesn't follow it: there, use `.multilineTextAlignment`, `.lineSpacing` and `.truncationMode`.
public class NSParagraphStyle: NSObject, NSMutableCopying {
    public var alignment = NSTextAlignment.natural
    public var lineBreakMode = NSLineBreakMode.byWordWrapping
    public var lineSpacing: CGFloat = 0
    public var paragraphSpacing: CGFloat = 0
    public var paragraphSpacingBefore: CGFloat = 0
    public var firstLineHeadIndent: CGFloat = 0
    public var headIndent: CGFloat = 0
    public var tailIndent: CGFloat = 0
    public var minimumLineHeight: CGFloat = 0
    public var maximumLineHeight: CGFloat = 0
    public var lineHeightMultiple: CGFloat = 0

    public class var `default`: NSParagraphStyle { NSParagraphStyle() }
    override public required init() {}

    public func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = NSMutableParagraphStyle()
        (copy.alignment, copy.lineBreakMode, copy.lineSpacing) = (alignment, lineBreakMode, lineSpacing)
        (copy.paragraphSpacing, copy.paragraphSpacingBefore) = (paragraphSpacing, paragraphSpacingBefore)
        (copy.firstLineHeadIndent, copy.headIndent, copy.tailIndent) = (firstLineHeadIndent, headIndent, tailIndent)
        (copy.minimumLineHeight, copy.maximumLineHeight, copy.lineHeightMultiple) = (minimumLineHeight, maximumLineHeight, lineHeightMultiple)
        return copy
    }
}

public final class NSMutableParagraphStyle: NSParagraphStyle {}

public extension AttributedString {
    /// With the attributes that `Text` shows.
    init(_ string: NSAttributedString) {
        self.init()
        string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { attributes, range, _ in
            var part = AttributedString(string.attributedSubstring(from: range).string)
            func number(_ key: NSAttributedString.Key) -> CGFloat? {
                switch attributes[key] {
                case let value as CGFloat: value
                case let value as Int: CGFloat(value)
                case let value as NSNumber: CGFloat(value.doubleValue)
                default: nil
                }
            }
            func color(_ key: NSAttributedString.Key) -> Color? {
                (attributes[key] as? UIColor).map { Color($0) } ?? (attributes[key] as? NSColor).map { Color($0) }
            }
            part.font = (attributes[.font] as? UIFont).map { Font($0) } ?? (attributes[.font] as? NSFont).map { Font($0) }
            part.foregroundColor = color(.foregroundColor)
            part.backgroundColor = color(.backgroundColor)
            part.kern = number(.kern)
            part.baselineOffset = number(.baselineOffset)
            if number(.underlineStyle) ?? 0 != 0 { part.underlineStyle = .single }
            if number(.strikethroughStyle) ?? 0 != 0 { part.strikethroughStyle = .single }
            part.link = attributes[.link] as? URL ?? (attributes[.link] as? String).flatMap { URL(string: $0) }
            self += part
        }
    }
}
#endif
