import Foundation

public extension Encodable {
    /// Convert an encodable object to a `HTTP.Parameters` dictionary
    /// - returns: The object as a HTTP parameter dictionary
    @available(*, deprecated, message: "Use the 'body' property on Requestable instead for type-safe JSON encoding.")
    func asParameters() -> HTTP.Parameters {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object.mapValues(sendableJSONValue)
    }
}

/// Rebuilds a value produced by `JSONSerialization` out of `Sendable` parts.
/// `Sendable` is a marker protocol, so it can't be reached with a conditional cast.
private func sendableJSONValue(_ value: Any) -> any Sendable {
    switch value {
    case let string as String: string
    case let number as NSNumber: number
    case let array as [Any]: array.map(sendableJSONValue)
    case let object as [String: Any]: object.mapValues(sendableJSONValue)
    default: NSNull()
    }
}
