@_exported import Foundation

#if (os(macOS) || os(iOS) || os(tvOS) || os(visionOS)) && canImport(WebKit) && canImport(SwiftUI)
@_exported import WebKit
#else
@_exported import TepCore
#endif
