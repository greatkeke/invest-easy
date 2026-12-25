import Foundation
import Testing
@testable import InvestEasyCore

final class MockTransport: HTTPTransport, @unchecked Sendable {
    struct Stub {
        var statusCode: Int
        var data: Data
        var headers: [String: String]

        init(statusCode: Int = 200, data: Data = Data(), headers: [String: String] = ["Content-Type": "application/json"]) {
            self.statusCode = statusCode
            self.data = data
            self.headers = headers
        }

        init(statusCode: Int = 200, json: String, headers: [String: String] = ["Content-Type": "application/json"]) {
            self.statusCode = statusCode
            self.data = Data(json.utf8)
            self.headers = headers
        }
    }

    private let lock = NSLock()
    private var stubs: [Stub]
    private var recordedRequests: [URLRequest] = []
    private var streamHandler: (@Sendable (URLRequest) -> (HTTPURLResponse, AsyncThrowingStream<String, Error>))?
    private var sendError: Error?

    init(stubs: [Stub] = []) {
        self.stubs = stubs
    }

    func setSendError(_ error: Error?) {
        lock.lock()
        defer { lock.unlock() }
        sendError = error
    }

    func setStreamHandler(_ handler: @escaping @Sendable (URLRequest) -> (HTTPURLResponse, AsyncThrowingStream<String, Error>)) {
        lock.lock()
        defer { lock.unlock() }
        streamHandler = handler
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    private func record(_ request: URLRequest) {
        lock.lock()
        defer { lock.unlock() }
        recordedRequests.append(request)
    }

    private func nextStub() -> Stub {
        lock.lock()
        defer { lock.unlock() }
        if stubs.isEmpty {
            return Stub(json: "{}")
        }
        return stubs.removeFirst()
    }

    private func currentSendError() -> Error? {
        lock.lock()
        defer { lock.unlock() }
        return sendError
    }

    private func currentStreamHandler() -> (@Sendable (URLRequest) -> (HTTPURLResponse, AsyncThrowingStream<String, Error>))? {
        lock.lock()
        defer { lock.unlock() }
        return streamHandler
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        record(request)
        if let error = currentSendError() {
            throw error
        }
        let stub = nextStub()
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: stub.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: stub.headers
              ) else {
            throw APIError.invalidResponse
        }
        return (stub.data, response)
    }

    func streamLines(_ request: URLRequest) async throws -> (HTTPURLResponse, AsyncThrowingStream<String, Error>) {
        record(request)
        if let handler = currentStreamHandler() {
            return handler(request)
        }
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream"]
              ) else {
            throw APIError.invalidResponse
        }
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.finish()
        }
        return (response, stream)
    }
}

func makeClient(
    token: String? = "test-token",
    stubs: [MockTransport.Stub] = [],
    baseURL: String = "http://localhost:8000"
) -> (APIClient, MockTransport, InMemoryTokenStore) {
    let transport = MockTransport(stubs: stubs)
    let store = InMemoryTokenStore(token: token)
    let url = URL(string: baseURL)!
    let client = APIClient(baseURL: url, tokenStore: store, transport: transport)
    return (client, transport, store)
}

func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

func jsonObject(_ data: Data?) -> [String: Any] {
    guard let data,
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return [:]
    }
    return object
}

func jsonArray(_ data: Data?) -> [Any] {
    guard let data,
          let object = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
        return []
    }
    return object
}

func queryItems(of url: URL?) -> [String: String] {
    guard let url,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let items = components.queryItems else {
        return [:]
    }
    var result: [String: String] = [:]
    for item in items {
        result[item.name] = item.value ?? ""
    }
    return result
}

extension URLRequest {
    /// Preserves trailing slashes; `URL.path` may strip them on newer Foundation versions.
    var pathWithTrailingSlash: String? {
        url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.percentEncodedPath }
    }
}

func makeHTTPResponse(url: URL, statusCode: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
}

func lineStream(_ lines: [String]) -> AsyncThrowingStream<String, Error> {
    AsyncThrowingStream { continuation in
        for line in lines {
            continuation.yield(line)
        }
        continuation.finish()
    }
}
