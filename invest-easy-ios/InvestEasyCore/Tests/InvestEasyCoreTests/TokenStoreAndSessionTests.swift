import Foundation
import Testing
@testable import InvestEasyCore

@Suite("Token store")
struct TokenStoreTests {
    @Test func inMemoryTokenStoreSaveLoadClear() throws {
        let store = InMemoryTokenStore()
        #expect(store.loadToken() == nil)
        try store.saveToken("abc")
        #expect(store.loadToken() == "abc")
        try store.saveToken("def")
        #expect(store.loadToken() == "def")
        try store.clearToken()
        #expect(store.loadToken() == nil)
    }

    @Test func inMemoryKeyValueStore() {
        let store = InMemoryKeyValueStore()
        #expect(store.string(forKey: "k") == nil)
        store.setString("v", forKey: "k")
        #expect(store.string(forKey: "k") == "v")
        store.setString(nil, forKey: "k")
        #expect(store.string(forKey: "k") == nil)
    }
}

@MainActor
@Suite("App session")
struct AppSessionTests {
    private let userJSON = #"{"id":"u-1","email":"user@example.com","username":"alice","is_active":true,"is_superuser":false,"is_verified":true}"#

    @Test func initialStateUsesDefaultBaseURL() {
        let session = AppSession(tokenStore: InMemoryTokenStore(), preferences: InMemoryKeyValueStore(), transport: MockTransport())
        #expect(session.state == .loading)
        #expect(session.baseURLString == APIBaseURL.defaultString)
        #expect(!session.isAuthenticated)
    }

    @Test func initialStateUsesSavedNormalizedBaseURL() {
        let prefs = InMemoryKeyValueStore(storage: [AppSession.baseURLPreferenceKey: "http://192.168.1.20:8000/api/"])
        let session = AppSession(tokenStore: InMemoryTokenStore(), preferences: prefs, transport: MockTransport())
        #expect(session.baseURLString == "http://192.168.1.20:8000")
        #expect(session.api.baseURL.absoluteString == "http://192.168.1.20:8000")
    }

    @Test func restoreWithoutTokenBecomesUnauthenticated() async {
        let transport = MockTransport()
        let session = AppSession(tokenStore: InMemoryTokenStore(), preferences: InMemoryKeyValueStore(), transport: transport)
        await session.restoreSession()
        #expect(session.state == .unauthenticated)
        #expect(transport.requests.isEmpty)
    }

    @Test func restoreWithValidTokenAuthenticates() async {
        let transport = MockTransport(stubs: [.init(json: userJSON)])
        let store = InMemoryTokenStore(token: "saved-token")
        let session = AppSession(tokenStore: store, preferences: InMemoryKeyValueStore(), transport: transport)

        await session.restoreSession()

        guard case .authenticated(let user) = session.state else {
            Issue.record("Expected authenticated state")
            return
        }
        #expect(user?.email == "user@example.com")
        #expect(transport.requests.first?.pathWithTrailingSlash == "/api/users/me")
        #expect(transport.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer saved-token")
        #expect(store.loadToken() == "saved-token")
    }

    @Test func restoreWith401ClearsTokenAndLogsOut() async {
        let transport = MockTransport(stubs: [.init(statusCode: 401, json: #"{"detail":"Unauthorized"}"#)])
        let store = InMemoryTokenStore(token: "expired-token")
        let session = AppSession(tokenStore: store, preferences: InMemoryKeyValueStore(), transport: transport)

        await session.restoreSession()

        #expect(session.state == .unauthenticated)
        #expect(store.loadToken() == nil)
    }

    @Test func restoreNetworkErrorKeepsTokenButShowsLogin() async {
        let transport = MockTransport()
        transport.setSendError(URLError(.notConnectedToInternet))
        let store = InMemoryTokenStore(token: "still-valid-token")
        let session = AppSession(tokenStore: store, preferences: InMemoryKeyValueStore(), transport: transport)

        await session.restoreSession()

        #expect(session.state == .unauthenticated)
        #expect(store.loadToken() == "still-valid-token")
        #expect(session.lastError != nil)
    }

    @Test func loginStoresTokenAndFetchesUser() async throws {
        let transport = MockTransport(stubs: [
            .init(json: #"{"access_token":"fresh-token","token_type":"bearer"}"#),
            .init(json: userJSON)
        ])
        let store = InMemoryTokenStore()
        let session = AppSession(tokenStore: store, preferences: InMemoryKeyValueStore(), transport: transport)

        try await session.login(email: "user@example.com", password: "secret")

        #expect(store.loadToken() == "fresh-token")
        guard case .authenticated(let user) = session.state else {
            Issue.record("Expected authenticated state")
            return
        }
        #expect(user?.username == "alice")
        #expect(transport.requests.map { $0.pathWithTrailingSlash } == ["/api/auth/jwt/login", "/api/users/me"])
        #expect(transport.requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer fresh-token")
    }

    @Test func loginFailureThrowsAndDoesNotStoreToken() async {
        let transport = MockTransport(stubs: [
            .init(statusCode: 400, json: #"{"detail":"LOGIN_BAD_CREDENTIALS"}"#)
        ])
        let store = InMemoryTokenStore()
        let session = AppSession(tokenStore: store, preferences: InMemoryKeyValueStore(), transport: transport)

        do {
            try await session.login(email: "user@example.com", password: "wrong")
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .http(statusCode: 400, message: "LOGIN_BAD_CREDENTIALS"))
            #expect(error.errorDescription == "邮箱或密码不正确")
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(store.loadToken() == nil)
    }

    @Test func logoutAndHandleUnauthorizedClearToken() async throws {
        let store = InMemoryTokenStore(token: "token")
        let session = AppSession(tokenStore: store, preferences: InMemoryKeyValueStore(), transport: MockTransport(stubs: [.init(json: userJSON)]))

        await session.restoreSession()
        #expect(session.isAuthenticated)

        session.handleUnauthorized()
        #expect(session.state == .unauthenticated)
        #expect(store.loadToken() == nil)

        try store.saveToken("token-2")
        session.logout()
        #expect(session.state == .unauthenticated)
        #expect(store.loadToken() == nil)
    }

    @Test func updateBaseURLPersistsNormalizesAndLogsOut() async {
        let prefs = InMemoryKeyValueStore()
        let store = InMemoryTokenStore(token: "token")
        let session = AppSession(tokenStore: store, preferences: prefs, transport: MockTransport())

        #expect(!session.updateBaseURL("not a url"))
        #expect(session.baseURLString == APIBaseURL.defaultString)
        #expect(session.lastError != nil)

        let ok = session.updateBaseURL("http://192.168.1.9:8000/api/")
        #expect(ok)
        #expect(session.baseURLString == "http://192.168.1.9:8000")
        #expect(prefs.string(forKey: AppSession.baseURLPreferenceKey) == "http://192.168.1.9:8000")
        #expect(session.api.baseURL.absoluteString == "http://192.168.1.9:8000")
        #expect(store.loadToken() == nil)
        #expect(session.state == .unauthenticated)
    }
}
