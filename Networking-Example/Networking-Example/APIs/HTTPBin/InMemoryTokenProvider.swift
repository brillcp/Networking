import Foundation
import Networking

/// A fixed, in-memory token provider for demo purposes.
/// HTTPBin echoes the Authorization header back, so you can see it in the response.
///
/// The demo token never changes, so the provider is immutable and needs no synchronisation.
/// A provider whose token can change must guard it; see the README for one backed by `UserDefaults`.
final class InMemoryTokenProvider: TokenProvidable {
    let token: Result<String, TokenProvidableError>

    init(token: String? = nil) {
        self.token = token.map { .success($0) } ?? .failure(.missing)
    }

    func setToken(_ token: String) {}
    func reset() {}
}
