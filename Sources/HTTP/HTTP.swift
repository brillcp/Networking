import Foundation

/// A name space for all things HTTP
public enum HTTP {
    /// Request parameters. The values are `Sendable` because requests cross into the service actor.
    public typealias Parameters = [String: any Sendable]
    public typealias Header = [String: String]
    public typealias ContentType = String

    /// The HTTP methods available for requests
    public enum Method: String, Sendable {
        case get
        case post
        case delete
        case put
        case patch
        case head
    }
}
