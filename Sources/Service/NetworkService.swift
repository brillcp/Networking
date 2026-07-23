import Foundation

public enum Package {
    public static let name = "Networking"
    public static let version = "0.10.1"

    public static var description: String {
        "\(name)/\(version)"
    }
}

// MARK: - NetworkServiceProtocol
public protocol NetworkServiceProtocol {
    /// Send a request and decode the response into a data model object
    /// - parameters:
    ///     - request: The request to send over the network
    ///     - printJSONResponse: A boolean value that determines if the json response should be printed to the console. Defaults to false.
    /// - throws: An error if the request fails for any reason
    /// - returns: The decoded data model object
    func request<DataModel: Decodable & Sendable>(_ request: Requestable, printJSONResponse: Bool) async throws -> DataModel
    /// Send a request and return the raw response data
    /// - parameters:
    ///     - request: The request to send over the network
    ///     - printJSONResponse: A boolean value that determines if the json response should be printed to the console. Defaults to false.
    /// - throws: An error if the request fails for any reason
    /// - returns: The raw response data
    func data(_ request: Requestable, printJSONResponse: Bool) async throws -> Data
    /// Send a request and return the HTTP status code
    /// - parameters:
    ///     - request: The request to send over the network
    ///     - printJSONResponse: A boolean value that determines if the json response should be printed to the console. Defaults to false.
    /// - throws: An error if the request fails for any reason
    /// - returns: The HTTP status code
    func response(_ request: Requestable, printJSONResponse: Bool) async throws -> HTTP.StatusCode
    /// Creates a new instance of `Network.Service.Downloader` configured with the specified URL.
    /// - Parameter url: The `URL` from which the downloader will retrieve data.
    /// - Returns: A configured `Network.Service.Downloader` instance for downloading data from the given URL.
    func downloader(url: URL) -> Network.Service.Downloader
    /// Creates a new instance of `Network.Service.Uploader` configured for the specified request.
    /// - Parameter request: The `Requestable` describing the upload endpoint, encoding, and body data.
    /// - Returns: A configured `Network.Service.Uploader` instance ready to upload data with progress tracking.
    func uploader(for request: Requestable) async throws -> Network.Service.Uploader
    /// Send a request and return the full response including the decoded body, status code, and headers.
    /// - parameters:
    ///     - request: The request to send over the network
    ///     - printJSONResponse: A boolean value that determines if the json response should be printed to the console. Defaults to false.
    /// - throws: An error if the request fails for any reason
    /// - returns: An `HTTP.Response` containing the decoded data model, status code, and response headers
    func send<DataModel: Decodable & Sendable>(_ request: Requestable, printJSONResponse: Bool) async throws -> HTTP.Response<DataModel>
    /// Send a request and return the full response including the raw data, status code, and headers.
    /// - parameters:
    ///     - request: The request to send over the network
    ///     - printJSONResponse: A boolean value that determines if the json response should be printed to the console. Defaults to false.
    /// - throws: An error if the request fails for any reason
    /// - returns: An `HTTP.Response` containing the raw response data, status code, and response headers
    func send(_ request: Requestable, printJSONResponse: Bool) async throws -> HTTP.Response<Data>
}

// MARK: - Network service
public enum Network {
    /// A network service object used to make requests to the backend.
    public actor Service {
        // MARK: Private properties
        private let server: ServerConfig
        private let decoder: JSONDecoder
        private let encoder: JSONEncoder
        private let session: URLSession
        private let logger: NetworkLoggerProtocol?
        private let interceptors: [any NetworkInterceptor]
        private let maxRetryCount = 2

        // MARK: - Init
        /// Initialize the network service
        /// - parameters:
        ///     - server: The given server configuration
        ///     - session: The given URLSession object. Defaults to the shared instance.
        ///     - decoder: A default json decoder object
        ///     - encoder: A default json encoder object used for encoding `Encodable` request bodies.
        ///     - dateDecodingStrategy: The strategy used by the JSONDecoder to decode date values from responses. Defaults to `.iso8601`.
        ///     - interceptors: An ordered array of interceptors that can adapt requests and handle retries. Defaults to none.
        ///     - logger: A logger used to record requests and responses. Defaults to a `NetworkLogger`.
        public init(
            server: ServerConfig,
            session: URLSession = .shared,
            decoder: JSONDecoder = JSONDecoder(),
            encoder: JSONEncoder = JSONEncoder(),
            dateDecodingStrategy: JSONDecoder.DateDecodingStrategy = .iso8601,
            interceptors: [any NetworkInterceptor] = [],
            logger: NetworkLoggerProtocol? = NetworkLogger()
        ) {
            let configuredDecoder = decoder
            configuredDecoder.dateDecodingStrategy = dateDecodingStrategy
            self.decoder = configuredDecoder
            self.encoder = encoder
            self.session = session
            self.server = server
            self.interceptors = interceptors
            self.logger = logger
        }
    }
}

// MARK: - Public functions
extension Network.Service: NetworkServiceProtocol {
    public func request<DataModel: Decodable & Sendable>(_ request: Requestable, printJSONResponse: Bool = false) async throws -> DataModel {
        let (data, _) = try await makeRequest(request, printJSONResponse: printJSONResponse)
        do {
            return try decoder.decode(DataModel.self, from: data)
        } catch {
            throw NetworkError.decodingError(error)
        }
    }

    public func data(_ request: Requestable, printJSONResponse: Bool = false) async throws -> Data {
        let (data, _) = try await makeRequest(request, printJSONResponse: printJSONResponse)
        return data
    }

    public func response(_ request: Requestable, printJSONResponse: Bool = false) async throws -> HTTP.StatusCode {
        let (_, response) = try await makeRequest(request, printJSONResponse: printJSONResponse)
        guard let httpResponse = response as? HTTPURLResponse else { return .unknown }
        return HTTP.StatusCode(rawValue: httpResponse.statusCode) ?? .unknown
    }

    public func send<DataModel: Decodable & Sendable>(_ request: Requestable, printJSONResponse: Bool = false) async throws -> HTTP.Response<DataModel> {
        let (data, response) = try await makeRequest(request, printJSONResponse: printJSONResponse)
        let body: DataModel
        do {
            body = try decoder.decode(DataModel.self, from: data)
        } catch {
            throw NetworkError.decodingError(error)
        }
        return buildResponse(body: body, urlResponse: response)
    }

    public func send(_ request: Requestable, printJSONResponse: Bool = false) async throws -> HTTP.Response<Data> {
        let (data, response) = try await makeRequest(request, printJSONResponse: printJSONResponse)
        return buildResponse(body: data, urlResponse: response)
    }

    nonisolated
    public func downloader(url: URL) -> Network.Service.Downloader {
        Network.Service.Downloader(url: url)
    }

    public func uploader(for request: Requestable) async throws -> Network.Service.Uploader {
        // `urlRequest.httpBody` already holds the encoded multipart payload
        // (assigned by `URLRequest.init(withConfig:)`). Reuse it so the
        // Content-Type's boundary matches the uploaded bytes — calling
        // `multipartBody.encode()` again here would generate a new boundary
        // and break server-side parsing.
        let urlRequest = try request.configure(withServer: server, using: logger, encoder: encoder)
        let data = urlRequest.httpBody ?? Data()
        return Network.Service.Uploader(request: urlRequest, data: data)
    }
}

// MARK: - Private functions
private extension Network.Service {
    func makeRequest(_ request: Requestable, printJSONResponse: Bool) async throws -> (Data, URLResponse) {
        for attemptCount in 0...maxRetryCount {
            var urlRequest: URLRequest
            do {
                urlRequest = try request.configure(withServer: server, using: logger, encoder: encoder)
            } catch {
                throw NetworkError.encodingError(error)
            }

            do {
                for interceptor in interceptors {
                    urlRequest = try await interceptor.adapt(urlRequest)
                }
            } catch {
                throw NetworkError.encodingError(error)
            }

            let (data, response): (Data, URLResponse)
            do {
                (data, response) = try await session.data(for: urlRequest)
            } catch {
                let networkError = NetworkError.networkError(error)

                if attemptCount < maxRetryCount {
                    var shouldRetry = false
                    for interceptor in interceptors {
                        if try await interceptor.retry(urlRequest, dueTo: networkError, attemptCount: attemptCount) {
                            shouldRetry = true
                            break
                        }
                    }
                    if shouldRetry { continue }
                }

                throw networkError
            }

            logger?.logResponse(data, response, printJSON: printJSONResponse)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.badServerResponse(.unknown, Data())
            }

            let statusCode = HTTP.StatusCode(rawValue: httpResponse.statusCode) ?? .unknown

            guard (HTTP.StatusCode.ok.rawValue ... HTTP.StatusCode.iMUsed.rawValue).contains(httpResponse.statusCode) else {
                let error = NetworkError.badServerResponse(statusCode, data)

                if attemptCount < maxRetryCount {
                    var shouldRetry = false
                    for interceptor in interceptors {
                        if try await interceptor.retry(urlRequest, dueTo: error, attemptCount: attemptCount) {
                            shouldRetry = true
                            break
                        }
                    }
                    if shouldRetry { continue }
                }

                throw error
            }

            return (data, response)
        }

        // Unreachable — the loop always returns or throws
        throw NetworkError.networkError(URLError(.unknown))
    }

    func buildResponse<Body: Sendable>(body: Body, urlResponse: URLResponse) -> HTTP.Response<Body> {
        guard let httpResponse = urlResponse as? HTTPURLResponse else {
            return HTTP.Response(body: body, statusCode: .unknown, headers: [:])
        }
        let statusCode = HTTP.StatusCode(rawValue: httpResponse.statusCode) ?? .unknown
        let headers = httpResponse.allHeaderFields.reduce(into: [String: String]()) { result, pair in
            result["\(pair.key)"] = "\(pair.value)"
        }
        return HTTP.Response(body: body, statusCode: statusCode, headers: headers)
    }
}

// MARK: - Public network error
public extension Network.Service {
    enum NetworkError: LocalizedError {
        case badServerResponse(HTTP.StatusCode, Data)
        case decodingError(Error)
        case encodingError(Error)
        case networkError(Error)

        public var errorDescription: String? {
            switch self {
            case .badServerResponse(let statusCode, _):
                "Server returned status code: \(statusCode.rawValue)"
            case .decodingError(let error):
                "Failed to decode data: \(error.localizedDescription)"
            case .encodingError(let error):
                "Failed to encode data: \(error.localizedDescription)"
            case .networkError(let error):
                "Network error: \(error.localizedDescription)"
            }
        }
    }
}
