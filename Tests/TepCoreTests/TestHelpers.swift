import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore

/// `#require` in a function of its own. In a function inside of a test, the compiler takes the macro for one that
/// doesn't throw, and warns of its `try`.
func unwrapped<T>(_ value: T?, sourceLocation: SourceLocation = #_sourceLocation) throws -> T {
    try #require(value, sourceLocation: sourceLocation)
}

/// A copy as hosts hand it over, which the receiver frees.
func copied(_ text: String) -> UnsafeMutablePointer<CChar>? {
    #if os(Windows)
    _strdup(text)
    #else
    strdup(text)
    #endif
}

/// A widget as the Android host gets it.
@MainActor
func wired(_ descriptor: WidgetDescriptor) throws -> WireWidgetPayload {
    let backend = ComposeBackend()
    _ = backend.createWidget(descriptor)
    let batch = try JSONDecoder().decode(WireMutationBatch.self, from: backend.drainEncodedBatchJSON())
    return try unwrapped(batch.mutations.first?.widget)
}
