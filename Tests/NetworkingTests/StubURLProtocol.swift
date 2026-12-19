import Foundation

/// Answers requests in-process so the service tests don't depend on a live API.
///
/// Routing is fixed and stateless, which keeps it safe when tests run in parallel:
/// `volumes/<id>` returns that volume as JSON, except for ids starting with
/// `DOES_NOT_EXIST`, which return a 404.
final class StubURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let id = url.lastPathComponent
        let isMissing = id.hasPrefix("DOES_NOT_EXIST")
        let body = isMissing ? #"{"error":"not found"}"# : #"{"id":"\#(id)"}"#
        let response = HTTPURLResponse(
            url: url,
            statusCode: isMissing ? 404 : 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension URLSession {
    /// A session whose requests are answered by `StubURLProtocol`.
    static var stubbed: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }
}
