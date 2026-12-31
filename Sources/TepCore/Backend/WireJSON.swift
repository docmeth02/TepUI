import Foundation

/// JSON for the hosts that get their widgets as text.
package enum WireJSON {
    /// Leaves out numbers JSON does not have. A size computed by dividing by zero should lose that
    /// size, not every change made at the same time.
    public static func encode(_ value: some Encodable) throws -> Data {
        try encode(value, using: JSONEncoder())
    }

    public static func encode(_ value: some Encodable, using encoder: JSONEncoder) throws -> Data {
        do {
            return try encoder.encode(value)
        } catch EncodingError.invalidValue {
            let marker = "\u{0}tepui.not.finite"
            let fallback = JSONEncoder()
            fallback.nonConformingFloatEncodingStrategy = .convertToString(
                positiveInfinity: marker, negativeInfinity: marker, nan: marker
            )
            let object = try JSONSerialization.jsonObject(with: fallback.encode(value))
            return try JSONSerialization.data(withJSONObject: without(marker, in: object))
        }
    }

    private static func without(_ marker: String, in object: Any) -> Any {
        if let dictionary = object as? [String: Any] {
            return dictionary.filter { $0.value as? String != marker }.mapValues { without(marker, in: $0) }
        }
        if let array = object as? [Any] {
            return array.map { $0 as? String == marker ? 0 : without(marker, in: $0) }
        }
        return object
    }
}
