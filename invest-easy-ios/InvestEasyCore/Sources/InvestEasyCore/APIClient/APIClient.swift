import Foundation

/// HTTP client for the invest-easy FastAPI backend.
///
/// All endpoints live under `<baseURL>/api/...` (matching the Angular
/// interceptor in `invest-easy/src/app/shared/api-interceptor.ts`).
public struct APIClient: Sendable {
    public let baseURL: URL
    public let tokenStore: any TokenStore
    public let transport: any HTTPTransport

    public init(baseURL: URL, tokenStore: any TokenStore, transport: any HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.tokenStore = tokenStore
        self.transport = transport
    }

    public init?(baseURLString: String, tokenStore: any TokenStore, transport: any HTTPTransport = URLSessionTransport()) {
        guard let url = APIBaseURL.normalize(baseURLString) else { return nil }
        self.init(baseURL: url, tokenStore: tokenStore, transport: transport)
    }

    // MARK: - Auth

    public func login(email: String, password: String) async throws -> AuthToken {
        let form = LoginForm(username: email, password: password)
        let body = Data(form.urlEncodedBody.utf8)
        let request = try makeRequest(
            path: "/api/auth/jwt/login",
            method: "POST",
            body: body,
            contentType: "application/x-www-form-urlencoded",
            requiresAuth: false
        )
        return try await send(request, as: AuthToken.self)
    }

    public func register(email: String, username: String, password: String) async throws -> User {
        let request = try makeJSONRequest(
            path: "/api/auth/register",
            method: "POST",
            body: RegisterRequest(email: email, username: username, password: password),
            requiresAuth: false
        )
        return try await send(request, as: User.self)
    }

    public func currentUser() async throws -> User {
        try await get("/api/users/me", as: User.self)
    }

    // MARK: - Accounts & balances

    public func accounts() async throws -> [Account] {
        try await get("/api/accounts/", as: [Account].self)
    }

    public func accountBalances(isOverview: Bool = false) async throws -> [AccountBalance] {
        let query = isOverview ? [URLQueryItem(name: "is_overview", value: "true")] : []
        return try await get("/api/accounts/balances", query: query, as: [AccountBalance].self)
    }

    public func balanceDetail(accountId: String? = nil) async throws -> BalanceDetail {
        let query = accountId.map { [URLQueryItem(name: "account_id", value: $0)] } ?? []
        return try await get("/api/balance/detail", query: query, as: BalanceDetail.self)
    }

    public func transferIn(accountId: String, amount: Double) async throws -> TransferResponse {
        let body = TransferRequest(accountId: accountId, amount: amount, transferIn: true, password: nil)
        return try await postJSON("/api/balance/transfer/in", body: body, as: TransferResponse.self)
    }

    public func transferOut(accountId: String, amount: Double, password: String) async throws -> TransferResponse {
        let body = TransferRequest(accountId: accountId, amount: amount, transferIn: nil, password: password)
        return try await postJSON("/api/balance/transfer/out", body: body, as: TransferResponse.self)
    }

    public func transferRecords(pageSize: Int = 3, pageIndex: Int = 0) async throws -> TransferRecordsResponse {
        let query = [
            URLQueryItem(name: "pageSize", value: String(pageSize)),
            URLQueryItem(name: "pageIndex", value: String(pageIndex))
        ]
        return try await get("/api/balance/transfer/records", query: query, as: TransferRecordsResponse.self)
    }

    // MARK: - Positions

    public func positions() async throws -> [Position] {
        try await get("/api/positions/", as: [Position].self)
    }

    // MARK: - Market

    public func marketSnapshot(codes: [String]) async throws -> [MarketSnapshot] {
        let request = try makeJSONRequest(path: "/api/market/snapshot", method: "POST", body: codes)
        return try await send(request, as: [MarketSnapshot].self)
    }

    public func rtData(code: String) async throws -> [RTData] {
        try await get("/api/market/rt-data", query: [URLQueryItem(name: "code", value: code)], as: [RTData].self)
    }

    public func search(query: String) async throws -> [SearchResult] {
        try await get("/api/market/search", query: [URLQueryItem(name: "query", value: query)], as: [SearchResult].self)
    }

    public func instrumentsByUser() async throws -> [InstrumentSummary] {
        try await get("/api/market/instruments-by-user", as: [InstrumentSummary].self)
    }

    public func instrument(code: String) async throws -> InstrumentInfo {
        try await get("/api/market/instrument/\(encodedPathSegment(code))", as: InstrumentInfo.self)
    }

    // MARK: - Watchlist

    public func watchlist() async throws -> [WatchlistItem] {
        try await get("/api/watchlist/list", as: [WatchlistItem].self)
    }

    public func addToWatchlist(code: String, tags: String? = nil, notes: String? = nil) async throws -> WatchlistRecord {
        let body = WatchlistAddRequest(code: code, tags: tags, notes: notes)
        return try await postJSON("/api/watchlist/add", body: body, as: WatchlistRecord.self)
    }

    public func removeFromWatchlist(code: String) async throws {
        let request = try makeRequest(
            path: "/api/watchlist/remove/\(encodedPathSegment(code))",
            method: "DELETE"
        )
        _ = try await perform(request)
    }

    public func isWatched(code: String) async throws -> Bool {
        try await get("/api/watchlist/is-watched/\(encodedPathSegment(code))", as: Bool.self)
    }

    // MARK: - News

    public func news(page: Int = 1, pageSize: Int = 10) async throws -> [NewsItem] {
        let query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize))
        ]
        return try await get("/api/news/", query: query, as: [NewsItem].self)
    }

    // MARK: - Trade & orders

    public func tradeIn(request body: TradeRequest) async throws -> TradeResponse {
        try await postJSON("/api/trade/in", body: body, as: TradeResponse.self)
    }

    public func tradeOut(request body: TradeRequest) async throws -> TradeResponse {
        try await postJSON("/api/trade/out", body: body, as: TradeResponse.self)
    }

    public func orders(page: Int = 1, pageSize: Int = 5) async throws -> [OrderListItem] {
        let query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize))
        ]
        return try await get("/api/orders/", query: query, as: [OrderListItem].self)
    }

    public func orderDetail(id: String) async throws -> OrderDetail {
        try await get("/api/orders/detail/\(encodedPathSegment(id))", as: OrderDetail.self)
    }

    // MARK: - Exchange

    public func exchange(fromAccountId: String, toAccountId: String, amount: Double) async throws -> Bool {
        let body = ExchangeRequest(fromAccountId: fromAccountId, toAccountId: toAccountId, amount: amount)
        let response = try await postJSON("/api/exchange/", body: body, as: ExchangeResponse.self)
        return response.success
    }

    // MARK: - Settings

    public func definedItems(groupName: String) async throws -> [DefinedItem] {
        try await get("/api/settings/defined-items/\(encodedPathSegment(groupName))", as: [DefinedItem].self)
    }

    public func updateSettings(groupName: String, settings: [String: String]) async throws -> Bool {
        let request = try makeJSONRequest(
            path: "/api/settings/\(encodedPathSegment(groupName))",
            method: "PUT",
            body: settings
        )
        return try await send(request, as: Bool.self)
    }

    // MARK: - Report streaming

    public func reportRequest(reportCode: String) throws -> URLRequest {
        try makeRequest(
            path: "/api/reports/generate/\(encodedPathSegment(reportCode))",
            method: "GET",
            accept: "text/event-stream"
        )
    }

    public func streamReport(reportCode: String) -> AsyncThrowingStream<ReportStreamEvent, Error> {
        let request: URLRequest
        do {
            request = try reportRequest(reportCode: reportCode)
        } catch {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: error)
            }
        }

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (response, lines) = try await transport.streamLines(request)
                    guard (200..<300).contains(response.statusCode) else {
                        var bodyLines: [String] = []
                        for try await line in lines {
                            bodyLines.append(line)
                        }
                        let data = Data(bodyLines.joined(separator: "\n").utf8)
                        throw Self.mapError(statusCode: response.statusCode, data: data)
                    }

                    var sseParser = SSEParser()
                    var reportParser = ReportStreamParser()

                    for try await line in lines {
                        if let event = sseParser.consume(line: line) {
                            for output in reportParser.consume(eventData: event.data) {
                                continuation.yield(output)
                            }
                        }
                    }
                    if let event = sseParser.finish() {
                        for output in reportParser.consume(eventData: event.data) {
                            continuation.yield(output)
                        }
                    }
                    for output in reportParser.finish() {
                        continuation.yield(output)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let error as APIError {
                    continuation.finish(throwing: error)
                } catch let error as URLError where error.code == .cancelled {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: APIError.transport(error.localizedDescription))
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Request building

    private func encodedPathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    func makeRequest(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil,
        contentType: String? = nil,
        accept: String? = "application/json",
        requiresAuth: Bool = true
    ) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        var basePath = components.percentEncodedPath
        if basePath == "/" {
            basePath = ""
        } else if basePath.hasSuffix("/") {
            basePath.removeLast()
        }
        components.percentEncodedPath = basePath + path
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body {
            request.httpBody = body
        }
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if let accept {
            request.setValue(accept, forHTTPHeaderField: "Accept")
        }
        if requiresAuth, let token = tokenStore.loadToken(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func makeJSONRequest<Body: Encodable>(
        path: String,
        method: String,
        body: Body,
        requiresAuth: Bool = true
    ) throws -> URLRequest {
        let data: Data
        do {
            data = try JSONEncoder().encode(body)
        } catch {
            throw APIError.decoding("无法编码请求体: \(error.localizedDescription)")
        }
        return try makeRequest(
            path: path,
            method: method,
            body: data,
            contentType: "application/json",
            requiresAuth: requiresAuth
        )
    }

    // MARK: - Sending & decoding

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = [], as type: T.Type) async throws -> T {
        let request = try makeRequest(path: path, method: "GET", queryItems: query)
        return try await send(request, as: type)
    }

    private func postJSON<Body: Encodable, T: Decodable>(_ path: String, body: Body, as type: T.Type) async throws -> T {
        let request = try makeJSONRequest(path: path, method: "POST", body: body)
        return try await send(request, as: type)
    }

    private func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let data = try await perform(request)
        return try decode(data, as: type)
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch let error as APIError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        guard (200..<300).contains(response.statusCode) else {
            throw Self.mapError(statusCode: response.statusCode, data: data)
        }
        return data
    }

    private func decode<T: Decodable>(_ data: Data, as type: T.Type) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw APIError.decoding("\(type): \(error.localizedDescription)")
        }
    }

    static func mapError(statusCode: Int, data: Data) -> APIError {
        let detail = errorDetail(from: data)
        if statusCode == 401 {
            return .unauthorized(message: detail)
        }
        return .http(statusCode: statusCode, message: detail ?? "HTTP \(statusCode)")
    }

    static func errorDetail(from data: Data) -> String? {
        guard !data.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let detail = object["detail"] as? String {
            return detail
        }
        if let list = object["detail"] as? [[String: Any]] {
            let messages = list.compactMap { $0["msg"] as? String }
            return messages.isEmpty ? nil : messages.joined(separator: "; ")
        }
        if let detail = object["detail"] as? [String: Any], let message = detail["msg"] as? String {
            return message
        }
        if let message = object["message"] as? String {
            return message
        }
        return nil
    }
}
