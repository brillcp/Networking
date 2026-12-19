import Foundation

/// An error enum for the token provider
public enum TokenProvidableError: Error {
    case missing
}

// MARK: -
/// A protocol for creating token providable objects. It can be tokens for basic request authentication or bearer tokens.
///
/// `Network.Service` is an actor and reads `token` from its own executor while building each request,
/// typically while the app updates the token from another context (e.g. the main actor after a sign-in
/// or refresh). Conforming types must therefore be safe to use from any thread, which is why the protocol
/// requires `Sendable`: back the token with thread-safe storage, or guard it with a lock.
public protocol TokenProvidable: AnyObject, Sendable {
    /// A result object containing a token used in HTTP Authorization request headers
    var token: Result<String, TokenProvidableError> { get }
    /// Persist the given token to any persistant storage on device. E.g `UserDefaults`, `CoreData`, `Keychain`.
    /// - parameter token: The token to persist
    func setToken(_ token: String)
    /// Remove the token from the persistant storage
    func reset()
}
