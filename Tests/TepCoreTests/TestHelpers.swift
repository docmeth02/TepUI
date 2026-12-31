import Testing

/// `#require` in a function of its own. In a function inside of a test, the compiler takes the macro for one that
/// doesn't throw, and warns of its `try`.
func unwrapped<T>(_ value: T?, sourceLocation: SourceLocation = #_sourceLocation) throws -> T {
    try #require(value, sourceLocation: sourceLocation)
}
