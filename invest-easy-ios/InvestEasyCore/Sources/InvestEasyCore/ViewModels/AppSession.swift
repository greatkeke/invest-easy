import Foundation
import Observation

public protocol ReportStreaming: Sendable {
    func streamReport(reportCode: String) -> AsyncThrowingStream<ReportStreamEvent, Error>
}

extension APIClient: ReportStreaming {}

/// Owns authentication state, token persistence and the configured API base URL.
@MainActor
@Observable
public final class AppSession {
    public enum State: Equatable, Sendable {
        case loading
        case unauthenticated
        case authenticated(User?)
    }

    public private(set) var state: State = .loading
    public private(set) var baseURLString: String
    public var lastError: String?

    public static let baseURLPreferenceKey = "investeasy.apiBaseURL"

    @ObservationIgnored private let tokenStore: any TokenStore
    @ObservationIgnored private let preferences: any KeyValueStore
    @ObservationIgnored private let transport: any HTTPTransport

    public init(
        tokenStore: any TokenStore,
        preferences: any KeyValueStore,
        transport: any HTTPTransport = URLSessionTransport(),
        defaultBaseURL: String = APIBaseURL.defaultString
    ) {
        self.tokenStore = tokenStore
        self.preferences = preferences
        self.transport = transport
        let fallback = APIBaseURL.normalize(defaultBaseURL)?.absoluteString ?? APIBaseURL.defaultString
        if let saved = preferences.string(forKey: Self.baseURLPreferenceKey),
           let normalized = APIBaseURL.normalize(saved) {
            self.baseURLString = normalized.absoluteString
        } else {
            self.baseURLString = fallback
        }
    }

    public var api: APIClient {
        let url = APIBaseURL.normalize(baseURLString) ?? URL(string: APIBaseURL.defaultString)!
        return APIClient(baseURL: url, tokenStore: tokenStore, transport: transport)
    }

    public var isAuthenticated: Bool {
        if case .authenticated = state { return true }
        return false
    }

    /// Restores a persisted session on launch by validating the stored token.
    public func restoreSession() async {
        guard tokenStore.loadToken() != nil else {
            state = .unauthenticated
            return
        }
        do {
            let user = try await api.currentUser()
            state = .authenticated(user)
        } catch let error as APIError where error.isUnauthorized {
            try? tokenStore.clearToken()
            state = .unauthenticated
        } catch {
            // Keep the token on transient network failures; the user can retry.
            lastError = error.localizedDescription
            state = .unauthenticated
        }
    }

    public func login(email: String, password: String) async throws {
        let token = try await api.login(email: email, password: password)
        try tokenStore.saveToken(token.accessToken)
        let user = try? await api.currentUser()
        state = .authenticated(user)
    }

    @discardableResult
    public func register(email: String, username: String, password: String) async throws -> User {
        try await api.register(email: email, username: username, password: password)
    }

    public func logout() {
        try? tokenStore.clearToken()
        state = .unauthenticated
    }

    /// Called by feature view models when any request returns HTTP 401.
    public func handleUnauthorized() {
        try? tokenStore.clearToken()
        state = .unauthenticated
    }

    /// Persists a new API base URL. Changing servers clears the token and logs out.
    @discardableResult
    public func updateBaseURL(_ raw: String) -> Bool {
        guard let normalized = APIBaseURL.normalize(raw) else {
            lastError = "API 地址格式不正确"
            return false
        }
        baseURLString = normalized.absoluteString
        preferences.setString(normalized.absoluteString, forKey: Self.baseURLPreferenceKey)
        lastError = nil
        logout()
        return true
    }
}
