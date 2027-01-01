// Environment values that are made of others, or that say what a system has turned on.

import Foundation

private struct BackgroundMaterialKey: EnvironmentKey { static var defaultValue: Material? { nil } }
private struct KeyboardShortcutKey: EnvironmentKey { static var defaultValue: KeyboardShortcut? { nil } }
private struct SymbolRenderingModeKey: EnvironmentKey { static var defaultValue: SymbolRenderingMode? { nil } }

extension EnvironmentValues {
    /// Whether the view is in a sheet, a cover, a popover, a pushed page or a window that can be dismissed.
    public var isPresented: Bool { dismiss.hasAction }

    /// The size of a pixel in points.
    public var pixelLength: CGFloat { 1 / max(displayScale, 1) }

    /// The material that an app says is behind its views. TepUI doesn't set it: text looks the same on all of them.
    public var backgroundMaterial: Material? {
        get { self[BackgroundMaterialKey.self] }
        set { self[BackgroundMaterialKey.self] = newValue }
    }

    /// The shortcut of the button around, for button styles that show it.
    public internal(set) var keyboardShortcut: KeyboardShortcut? {
        get { self[KeyboardShortcutKey.self] }
        set { self[KeyboardShortcutKey.self] = newValue }
    }

    public var symbolRenderingMode: SymbolRenderingMode? {
        get { self[SymbolRenderingModeKey.self] }
        set { self[SymbolRenderingModeKey.self] = newValue }
    }

    public var autocorrectionDisabled: Bool {
        get { inheritedStyles.autocorrectionDisabled ?? false }
        set { inheritedStyles.autocorrectionDisabled = newValue }
    }

    public var fontResolutionContext: Font.Context { Font.Context(textScale: dynamicTypeSize.textScale) }

    // Settings that the other systems don't have, or that their controls follow by themselves.
    public var accessibilityShowBorders: Bool { false }
    public var accessibilityPlayAnimatedImages: Bool { true }
    public var accessibilityDimFlashingLights: Bool { false }
    public var accessibilityLargeContentViewerEnabled: Bool { false }
    public var accessibilityPrefersCrossFadeTransitions: Bool { false }
    public var accessibilityQuickActionsEnabled: Bool { false }
    public var accessibilityAssistiveAccessEnabled: Bool { false }
}

extension Font {
    /// What the size of a font depends on.
    public struct Context: Hashable, Sendable, CustomDebugStringConvertible {
        let textScale: Double
        public var debugDescription: String { "Font.Context(textScale: \(textScale))" }
    }

    public struct Resolved: Hashable, Sendable {
        public let pointSize: CGFloat
        public let weight: Weight
        public let width: Width
        public let leading: Leading
        public let isBold: Bool
        public let isItalic: Bool
        public let isMonospaced: Bool
        public let isLowercaseSmallCaps: Bool
        public let isUppercaseSmallCaps: Bool
        public var isSmallCaps: Bool { isLowercaseSmallCaps && isUppercaseSmallCaps }
    }

    public func resolve(in context: Context) -> Resolved {
        Resolved(
            pointSize: CGFloat(isFixedSize ? pointSize : pointSize * context.textScale), weight: fontWeight, width: fontWidth ?? .standard,
            leading: leading ?? .standard, isBold: [.semibold, .bold, .heavy, .black].contains(fontWeight), isItalic: isItalic,
            isMonospaced: design == .monospaced, isLowercaseSmallCaps: capitals == .lowercase || capitals == .all,
            isUppercaseSmallCaps: capitals == .uppercase || capitals == .all
        )
    }
}
