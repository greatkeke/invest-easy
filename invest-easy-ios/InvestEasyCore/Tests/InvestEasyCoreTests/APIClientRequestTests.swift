import Foundation
import Testing
@testable import InvestEasyCore

@Suite("API client request construction")
struct APIClientRequestTests {
    @Test func loginBuildsFormEncodedRequestWithoutAuthHeader() async throws {
        let (client, transport, _) = makeClient(
            token: "should-not-be-sent",
            stubs: [.init(json: #"{"access_token":"new-token","token_type":"bearer"}"#)]
        )

        let token = try await client.login(email: "user@example.com", password: "p&ss word")

        #expect(token.accessToken == "new-token")
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.pathWithTrailingSlash == "/api/auth/jwt/login")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(String(data: try #require(request.httpBody), encoding: .utf8) == "username=user%40example.com&password=p%26ss+word")
    }

    @Test func registerBuildsJSONRequestWithoutAuthHeader() async throws {
        let (client, transport, _) = makeClient(
            token: "should-not-be-sent",
            stubs: [.init(json: #"{"id":"u-1","email":"user@example.com","username":"alice","is_active":true,"is_superuser":false,"is_verified":false}"#)]
        )

        let user = try await client.register(email: "user@example.com", username: "alice", password: "secret")

        #expect(user.id == "u-1")
        #expect(user.username == "alice")
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.pathWithTrailingSlash == "/api/auth/register")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = jsonObject(request.httpBody)
        #expect(body["email"] as? String == "user@example.com")
        #expect(body["username"] as? String == "alice")
        #expect(body["password"] as? String == "secret")
    }

    @Test func authenticatedGetSendsBearerTokenAndPath() async throws {
        let (client, transport, _) = makeClient(
            token: "jwt-token",
            stubs: [.init(json: #"{"id":"u-1","email":"user@example.com","username":"alice","is_active":true}"#)]
        )

        let user = try await client.currentUser()

        #expect(user.email == "user@example.com")
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.pathWithTrailingSlash == "/api/users/me")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer jwt-token")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func accountsAndBalancesRequests() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"[{"id":"acc-1","name":"HKD Cash","ccy":"HKD"}]"#),
            .init(json: "[]"),
            .init(json: "[]")
        ])

        let accounts = try await client.accounts()
        #expect(accounts.count == 1)
        let balances = try await client.accountBalances(isOverview: false)
        #expect(balances.isEmpty)
        let overview = try await client.accountBalances(isOverview: true)
        #expect(overview.isEmpty)

        #expect(transport.requests[0].pathWithTrailingSlash == "/api/accounts/")
        #expect(transport.requests[0].httpMethod == "GET")

        #expect(transport.requests[1].pathWithTrailingSlash == "/api/accounts/balances")
        #expect(queryItems(of: transport.requests[1].url).isEmpty)

        #expect(transport.requests[2].pathWithTrailingSlash == "/api/accounts/balances")
        #expect(queryItems(of: transport.requests[2].url)["is_overview"] == "true")
    }

    @Test func positionsAndBalanceRequests() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: "[]"),
            .init(json: #"{"balances":[]}"#),
            .init(json: #"{"status":true,"message":"Transfer completed"}"#),
            .init(json: #"{"status":true,"message":"Transfer completed"}"#),
            .init(json: #"{"records":[],"pagination":{"pageSize":3,"pageIndex":0}}"#)
        ])

        _ = try await client.positions()
        _ = try await client.balanceDetail(accountId: "acc-1")
        _ = try await client.transferIn(accountId: "acc-1", amount: 100)
        _ = try await client.transferOut(accountId: "acc-1", amount: 50, password: "pwd")
        _ = try await client.transferRecords(pageSize: 3, pageIndex: 2)

        #expect(transport.requests[0].pathWithTrailingSlash == "/api/positions/")
        #expect(transport.requests[1].pathWithTrailingSlash == "/api/balance/detail")
        #expect(queryItems(of: transport.requests[1].url)["account_id"] == "acc-1")

        let transferIn = transport.requests[2]
        #expect(transferIn.pathWithTrailingSlash == "/api/balance/transfer/in")
        #expect(transferIn.httpMethod == "POST")
        #expect(transferIn.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let inBody = jsonObject(transferIn.httpBody)
        #expect(inBody["account_id"] as? String == "acc-1")
        #expect(inBody["amount"] as? Double == 100)
        #expect(inBody["transfer_in"] as? Bool == true)
        #expect(inBody["password"] == nil)

        let transferOut = transport.requests[3]
        #expect(transferOut.pathWithTrailingSlash == "/api/balance/transfer/out")
        let outBody = jsonObject(transferOut.httpBody)
        #expect(outBody["account_id"] as? String == "acc-1")
        #expect(outBody["amount"] as? Double == 50)
        #expect(outBody["password"] as? String == "pwd")
        #expect(outBody["transfer_in"] == nil)

        let records = transport.requests[4]
        #expect(records.pathWithTrailingSlash == "/api/balance/transfer/records")
        let recordsQuery = queryItems(of: records.url)
        #expect(recordsQuery["pageSize"] == "3")
        #expect(recordsQuery["pageIndex"] == "2")
    }

    @Test func marketRequests() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: "[]"),
            .init(json: "[]"),
            .init(json: "[]"),
            .init(json: "[]"),
            .init(json: #"{"code":"HK.00700","name":"Tencent","market":"HK","ccy":"HKD"}"#)
        ])

        _ = try await client.marketSnapshot(codes: ["HK.00700", "US.AAPL"])
        _ = try await client.rtData(code: "HK.00700")
        _ = try await client.search(query: "腾讯 00700")
        _ = try await client.instrumentsByUser()
        let instrument = try await client.instrument(code: "HK.00700")
        #expect(instrument.ccy == "HKD")

        let snapshot = transport.requests[0]
        #expect(snapshot.httpMethod == "POST")
        #expect(snapshot.pathWithTrailingSlash == "/api/market/snapshot")
        #expect(snapshot.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let snapshotBody = jsonArray(snapshot.httpBody).compactMap { $0 as? String }
        #expect(snapshotBody == ["HK.00700", "US.AAPL"])

        let rt = transport.requests[1]
        #expect(rt.pathWithTrailingSlash == "/api/market/rt-data")
        #expect(queryItems(of: rt.url)["code"] == "HK.00700")

        let search = transport.requests[2]
        #expect(search.pathWithTrailingSlash == "/api/market/search")
        #expect(queryItems(of: search.url)["query"] == "腾讯 00700")

        #expect(transport.requests[3].pathWithTrailingSlash == "/api/market/instruments-by-user")
        #expect(transport.requests[4].pathWithTrailingSlash == "/api/market/instrument/HK.00700")
    }

    @Test func watchlistRequests() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"[{"code":"HK.00700","name":"Tencent","notes":null}]"#),
            .init(json: #"{"id":"w-1","user_id":"u-1","instrument_id":"i-1","notes":"core"}"#),
            .init(json: "null"),
            .init(json: "true")
        ])

        _ = try await client.watchlist()
        let record = try await client.addToWatchlist(code: "HK.00700", notes: "core")
        #expect(record.notes == "core")
        try await client.removeFromWatchlist(code: "HK.00700")
        let watched = try await client.isWatched(code: "HK.00700")
        #expect(watched)

        #expect(transport.requests[0].pathWithTrailingSlash == "/api/watchlist/list")

        let add = transport.requests[1]
        #expect(add.httpMethod == "POST")
        #expect(add.pathWithTrailingSlash == "/api/watchlist/add")
        let addBody = jsonObject(add.httpBody)
        #expect(addBody["code"] as? String == "HK.00700")
        #expect(addBody["notes"] as? String == "core")
        #expect(addBody["tags"] == nil)

        let remove = transport.requests[2]
        #expect(remove.httpMethod == "DELETE")
        #expect(remove.pathWithTrailingSlash == "/api/watchlist/remove/HK.00700")

        let isWatched = transport.requests[3]
        #expect(isWatched.httpMethod == "GET")
        #expect(isWatched.pathWithTrailingSlash == "/api/watchlist/is-watched/HK.00700")
    }

    @Test func newsRequestUsesPageAndPageSize() async throws {
        let (client, transport, _) = makeClient(stubs: [.init(json: "[]")])

        _ = try await client.news(page: 2, pageSize: 20)

        let request = try #require(transport.requests.first)
        #expect(request.pathWithTrailingSlash == "/api/news/")
        let query = queryItems(of: request.url)
        #expect(query["page"] == "2")
        #expect(query["page_size"] == "20")
    }

    @Test func tradeOrdersAndExchangeRequests() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"{"success":true,"order":{"id":"o-1","status":3,"trade_in":true}}"#),
            .init(json: #"{"success":true,"order":{"id":"o-2","status":3,"trade_in":false}}"#),
            .init(json: "[]"),
            .init(json: #"{"order":{"id":"o-1","status":"FILLED"},"instrument":{"code":"HK.00700","name":"Tencent"}}"#),
            .init(json: #"{"success":true}"#)
        ])

        let tradeRequest = TradeRequest(accountId: "acc-1", code: "HK.00700", price: 350, quantity: 100)
        let buy = try await client.tradeIn(request: tradeRequest)
        #expect(buy.order?.status == "FILLED")
        let sell = try await client.tradeOut(request: tradeRequest)
        #expect(sell.order?.id == "o-2")
        _ = try await client.orders(page: 2, pageSize: 5)
        let detail = try await client.orderDetail(id: "o-1")
        #expect(detail.instrument?.code == "HK.00700")
        let exchanged = try await client.exchange(fromAccountId: "acc-1", toAccountId: "acc-2", amount: 1000)
        #expect(exchanged)

        let buyRequest = transport.requests[0]
        #expect(buyRequest.httpMethod == "POST")
        #expect(buyRequest.pathWithTrailingSlash == "/api/trade/in")
        let buyBody = jsonObject(buyRequest.httpBody)
        #expect(buyBody["account_id"] as? String == "acc-1")
        #expect(buyBody["code"] as? String == "HK.00700")
        #expect(buyBody["price"] as? Double == 350)
        #expect(buyBody["quantity"] as? Double == 100)

        #expect(transport.requests[1].pathWithTrailingSlash == "/api/trade/out")

        let orders = transport.requests[2]
        #expect(orders.pathWithTrailingSlash == "/api/orders/")
        let ordersQuery = queryItems(of: orders.url)
        #expect(ordersQuery["page"] == "2")
        #expect(ordersQuery["page_size"] == "5")

        #expect(transport.requests[3].pathWithTrailingSlash == "/api/orders/detail/o-1")

        let exchange = transport.requests[4]
        #expect(exchange.httpMethod == "POST")
        #expect(exchange.pathWithTrailingSlash == "/api/exchange/")
        let exchangeBody = jsonObject(exchange.httpBody)
        #expect(exchangeBody["from_account_id"] as? String == "acc-1")
        #expect(exchangeBody["to_account_id"] as? String == "acc-2")
        #expect(exchangeBody["amount"] as? Double == 1000)
    }

    @Test func settingsRequests() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"[{"item_id":1,"name":"risk","item_value":"medium","type":"TEXT","editable":true,"secret":false,"note":null,"user_defined_value":null}]"#),
            .init(json: "true")
        ])

        let items = try await client.definedItems(groupName: "general")
        #expect(items.first?.name == "risk")
        let updated = try await client.updateSettings(groupName: "general", settings: ["risk": "low"])
        #expect(updated)

        #expect(transport.requests[0].pathWithTrailingSlash == "/api/settings/defined-items/general")

        let update = transport.requests[1]
        #expect(update.httpMethod == "PUT")
        #expect(update.pathWithTrailingSlash == "/api/settings/general")
        let body = jsonObject(update.httpBody)
        #expect(body["risk"] as? String == "low")
    }

    @Test func reportRequestUsesEventStreamAcceptHeader() throws {
        let (client, _, _) = makeClient(token: "jwt-token")

        let request = try client.reportRequest(reportCode: "HK.00700")

        #expect(request.httpMethod == "GET")
        #expect(request.pathWithTrailingSlash == "/api/reports/generate/HK.00700")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer jwt-token")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
    }

    @Test func baseURLNormalization() {
        #expect(APIBaseURL.normalize("http://localhost:8000")?.absoluteString == "http://localhost:8000")
        #expect(APIBaseURL.normalize("http://localhost:8000/")?.absoluteString == "http://localhost:8000")
        #expect(APIBaseURL.normalize("http://192.168.1.5:8000/api/")?.absoluteString == "http://192.168.1.5:8000")
        #expect(APIBaseURL.normalize("192.168.1.5:8000")?.absoluteString == "http://192.168.1.5:8000")
        #expect(APIBaseURL.normalize("  https://invest.example.com/  ")?.absoluteString == "https://invest.example.com")
        #expect(APIBaseURL.normalize("") == nil)
        #expect(APIBaseURL.normalize("   ") == nil)
        #expect(APIBaseURL.normalize("ftp://example.com") == nil)
    }

    @Test func baseURLWithPrefixPathKeepsPrefix() async throws {
        let transport = MockTransport(stubs: [.init(json: "[]")])
        let client = APIClient(baseURL: URL(string: "http://example.com/invest")!, tokenStore: InMemoryTokenStore(token: "t"), transport: transport)

        _ = try await client.positions()

        #expect(transport.requests.first?.pathWithTrailingSlash == "/invest/api/positions/")
    }
}
