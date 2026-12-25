import Foundation
import Testing
@testable import InvestEasyCore

@MainActor
@Suite("View models")
struct ViewModelTests {
    private let accountsJSON = #"[{"id":"acc-hkd","name":"HKD Cash","ccy":"HKD","balance_id":"bal-1","balance":10000.0},{"id":"acc-usd","name":"USD Cash","ccy":"USD","balance_id":"bal-2","balance":2000.0}]"#
    private let overviewJSON = #"[{"id":"acc-overview","name":"Overview","ccy":"HKD","balance_id":"bal-0","balance":90000.0}]"#
    private let positionsJSON = #"[{"id":"pos-1","quantity":100,"price":350,"avg_price":300,"market_value":35000,"pl":5000,"today_pl":200,"percentage":0.4,"instrument_code":"HK.00700","instrument_name":"Tencent","instrument_market":"HK","ccy":"HKD"}]"#

    @Test func homeViewModelLoadsAccountsOverviewAndPositions() async {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: accountsJSON),
            .init(json: overviewJSON),
            .init(json: positionsJSON)
        ])
        let viewModel = HomeViewModel()

        await viewModel.load(api: client)

        #expect(viewModel.errorMessage == nil)
        #expect(!viewModel.requiresLogin)
        #expect(viewModel.accounts.count == 2)
        #expect(viewModel.overviewBalance?.balance == 90000)
        #expect(viewModel.positions.count == 1)
        #expect(viewModel.totalMarketValue == 35000)
        #expect(viewModel.totalProfitLoss == 5000)
        #expect(viewModel.totalTodayProfitLoss == 200)
        #expect(transport.requests.count == 3)
        #expect(queryItems(of: transport.requests[1].url)["is_overview"] == "true")
    }

    @Test func homeViewModelMarksRequiresLoginOn401() async {
        let (client, _, _) = makeClient(stubs: [
            .init(statusCode: 401, json: #"{"detail":"Unauthorized"}"#)
        ])
        let viewModel = HomeViewModel()

        await viewModel.load(api: client)

        #expect(viewModel.requiresLogin)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func marketViewModelLoadsIndicesAndEnrichesWatchlist() async {
        let indicesJSON = #"[{"code":"HK.800000","name":"Hang Seng","last_price":20000,"prev_close_price":19800,"turnover":1000}]"#
        let watchlistJSON = #"[{"code":"HK.00700","name":"Tencent","notes":"core"}]"#
        let quotesJSON = #"[{"code":"HK.00700","name":"Tencent","last_price":350,"prev_close_price":340,"turnover":123456}]"#
        let (client, _, _) = makeClient(stubs: [
            .init(json: indicesJSON),
            .init(json: watchlistJSON),
            .init(json: quotesJSON)
        ])
        let viewModel = MarketViewModel()

        await viewModel.load(api: client)

        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.indices.count == 1)
        #expect(viewModel.indices[0].price == 20000)
        #expect(viewModel.indices[0].change == 200)
        #expect(viewModel.indices[0].percent == "1.01")
        #expect(viewModel.watchlist.count == 1)
        #expect(viewModel.watchlist[0].price == 350)
        #expect(viewModel.watchlist[0].change == 10)
        #expect(abs((viewModel.watchlist[0].percent ?? 0) - 10.0 / 340.0 * 100) < 0.001)
        #expect(viewModel.watchlist[0].notes == "core")
    }

    @Test func marketViewModelEnrichWithoutSnapshot() {
        let enriched = MarketViewModel.enrich(
            items: [WatchlistItem(code: "US.AAPL", name: "Apple", notes: nil)],
            snapshots: []
        )
        #expect(enriched.count == 1)
        #expect(enriched[0].price == nil)
    }

    @Test func marketViewModelRemoveWatchlistUpdatesLocalList() async {
        let watchlistJSON = #"[{"code":"HK.00700","name":"Tencent","notes":null}]"#
        let quotesJSON = #"[{"code":"HK.00700","name":"Tencent","last_price":350,"prev_close_price":340}]"#
        let (client, transport, _) = makeClient(stubs: [
            .init(json: watchlistJSON),
            .init(json: quotesJSON),
            .init(json: "null")
        ])
        let viewModel = MarketViewModel()
        await viewModel.refreshWatchlist(api: client)
        #expect(viewModel.watchlist.count == 1)

        let removed = await viewModel.removeFromWatchlist(code: "HK.00700", api: client)

        #expect(removed)
        #expect(viewModel.watchlist.isEmpty)
        #expect(transport.requests.last?.httpMethod == "DELETE")
        #expect(transport.requests.last?.pathWithTrailingSlash == "/api/watchlist/remove/HK.00700")
    }

    @Test func searchViewModelSearchAndToggleWatchlist() async {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"[{"code":"HK.00700","name":"Tencent"}]"#),
            .init(json: #"[{"code":"HK.00700","name":"Tencent","type":"STOCK","exchange":"HK"}]"#),
            .init(json: "false"),
            .init(json: #"{"id":"w-1","instrument_id":"i-1"}"#),
            .init(json: "null")
        ])
        let viewModel = SearchViewModel()
        await viewModel.loadRecent(api: client)
        #expect(viewModel.recentInstruments.first?.code == "HK.00700")

        viewModel.query = "Tencent"
        await viewModel.search(api: client)
        #expect(viewModel.results.first?.name == "Tencent")
        #expect(queryItems(of: transport.requests[1].url)["query"] == "Tencent")

        let watched = await viewModel.isWatched(code: "HK.00700", api: client)
        #expect(!watched)

        let added = await viewModel.toggleWatchlist(code: "HK.00700", api: client)
        #expect(added == true)
        #expect(viewModel.watchedCodes.contains("HK.00700"))
        let addBody = jsonObject(transport.requests[3].httpBody)
        #expect(addBody["code"] as? String == "HK.00700")

        let removed = await viewModel.toggleWatchlist(code: "HK.00700", api: client)
        #expect(removed == false)
        #expect(!viewModel.watchedCodes.contains("HK.00700"))
    }

    @Test func instrumentDetailViewModelLoadsAndTogglesWatchlist() async {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"{"id":"ins-1","code":"HK.00700","name":"Tencent","market":"HK","ccy":"HKD","lot_size":100}"#),
            .init(json: #"[{"code":"HK.00700","name":"Tencent","last_price":350,"prev_close_price":340,"open_price":345,"high_price":352,"low_price":344}]"#),
            .init(json: #"[{"code":"HK.00700","name":"Tencent","time":"2026-01-02 09:30:00","is_blank":false,"cur_price":350,"last_close":340}]"#),
            .init(json: "false"),
            .init(json: #"{"id":"w-1","instrument_id":"i-1"}"#)
        ])
        let viewModel = InstrumentDetailViewModel()

        await viewModel.load(code: "HK.00700", api: client)

        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.instrument?.name == "Tencent")
        #expect(viewModel.snapshot?.lastPrice == 350)
        #expect(viewModel.rtData.count == 1)
        #expect(!viewModel.isWatched)
        #expect(transport.requests[0].pathWithTrailingSlash == "/api/market/instrument/HK.00700")
        #expect(queryItems(of: transport.requests[1].url).isEmpty)

        await viewModel.toggleWatchlist(code: "HK.00700", api: client)
        #expect(viewModel.isWatched)
        #expect(transport.requests.last?.pathWithTrailingSlash == "/api/watchlist/add")
    }

    @Test func newsViewModelPaginationStopsOnEmptyPage() async {
        let page1 = #"[{"id":"n-1","title":"A","description":"d","url":"u1","image_url":null,"published_at":"2026-01-01T00:00:00","source":"S"},{"id":"n-2","title":"B","description":"d","url":"u2","image_url":null,"published_at":"2026-01-01T01:00:00","source":"S"}]"#
        let (client, transport, _) = makeClient(stubs: [
            .init(json: page1),
            .init(json: "[]")
        ])
        let viewModel = NewsViewModel(pageSize: 2)

        await viewModel.loadNextPage(api: client)
        #expect(viewModel.items.count == 2)
        #expect(viewModel.page == 2)
        #expect(viewModel.hasMore)

        await viewModel.loadNextPage(api: client)
        #expect(viewModel.items.count == 2)
        #expect(!viewModel.hasMore)
        #expect(queryItems(of: transport.requests[0].url)["page"] == "1")
        #expect(queryItems(of: transport.requests[1].url)["page"] == "2")
    }

    @Test func tradeViewModelBuyFlow() async throws {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: accountsJSON),
            .init(json: #"[{"code":"HK.00700","name":"Tencent","last_price":350,"prev_close_price":340}]"#),
            .init(json: #"{"id":"ins-1","code":"HK.00700","name":"Tencent","market":"HK","ccy":"HKD","lot_size":100}"#),
            .init(json: #"{"success":true,"order":{"id":"o-1","status":3,"trade_in":true}}"#)
        ])
        let viewModel = TradeViewModel()

        await viewModel.loadAccounts(api: client)
        #expect(viewModel.accounts.count == 2)
        #expect(viewModel.selectedAccountId == "acc-hkd")

        await viewModel.loadQuote(code: "HK.00700", api: client)
        #expect(viewModel.snapshot?.lastPrice == 350)
        #expect(viewModel.priceText == "350")
        #expect(viewModel.instrument?.ccy == "HKD")
        #expect(viewModel.selectedAccountId == "acc-hkd")

        viewModel.quantityText = "100"
        #expect(viewModel.estimatedTotal == 35000)
        #expect(viewModel.validationError == nil)

        let ok = await viewModel.submit(api: client)
        #expect(ok)
        #expect(viewModel.successMessage == "买入委托已提交")
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.lastResponse?.order?.status == "FILLED")

        let tradeRequest = try #require(transport.requests.last)
        #expect(tradeRequest.pathWithTrailingSlash == "/api/trade/in")
        let body = jsonObject(tradeRequest.httpBody)
        #expect(body["account_id"] as? String == "acc-hkd")
        #expect(body["code"] as? String == "HK.00700")
        #expect(body["price"] as? Double == 350)
        #expect(body["quantity"] as? Double == 100)
    }

    @Test func tradeViewModelSellAndValidation() async {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: accountsJSON),
            .init(json: #"{"success":true,"order":{"id":"o-2","status":3,"trade_in":false}}"#)
        ])
        let viewModel = TradeViewModel()
        await viewModel.loadAccounts(api: client)
        viewModel.side = .sell
        viewModel.code = "HK.00700"
        viewModel.priceText = "abc"
        viewModel.quantityText = "100"
        #expect(viewModel.validationError == "请输入有效的价格")
        let invalid = await viewModel.submit(api: client)
        #expect(!invalid)
        #expect(viewModel.errorMessage == "请输入有效的价格")
        #expect(transport.requests.count == 1)

        viewModel.priceText = "350"
        let ok = await viewModel.submit(api: client)
        #expect(ok)
        #expect(viewModel.successMessage == "卖出委托已提交")
        #expect(transport.requests.last?.pathWithTrailingSlash == "/api/trade/out")
    }

    @Test func tradeViewModelBusinessErrorShowsMessage() async {
        let (client, _, _) = makeClient(stubs: [
            .init(json: accountsJSON),
            .init(statusCode: 400, json: #"{"detail":"Insufficient position quantity"}"#)
        ])
        let viewModel = TradeViewModel()
        await viewModel.loadAccounts(api: client)
        viewModel.code = "HK.00700"
        viewModel.priceText = "350"
        viewModel.quantityText = "999"

        let ok = await viewModel.submit(api: client)

        #expect(!ok)
        #expect(viewModel.errorMessage == "Insufficient position quantity")
    }

    @Test func reportViewModelConsumesStreamEvents() async {
        let streamer = FakeReportStreamer(events: [
            .verbose("thinking"),
            .toolCall("[工具调用] QueryStockSpotData with {}"),
            .finalAnswerStart,
            .finalAnswerDelta("Hello "),
            .finalAnswerDelta("world"),
            .finalAnswerEnd("Hello world"),
            .summary(ReportSummary(watch: true, advantage: "Moat", risk: "Valuation", currentPrice: 350, priceRange: [300, 330], maxPrice: 280))
        ])
        let viewModel = ReportViewModel()

        await viewModel.generate(code: "HK.00700", streamer: streamer)

        #expect(!viewModel.isStreaming)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.finalAnswer == "Hello world")
        #expect(viewModel.summary?.watch == true)
        #expect(viewModel.summary?.priceRange == [300, 330])
        #expect(viewModel.toolCalls.count == 1)
        #expect(viewModel.verboseText == "thinking[工具调用] QueryStockSpotData with {}")
    }

    @Test func reportViewModelEmptyCodeAndUnauthorizedError() async {
        let viewModel = ReportViewModel()
        await viewModel.generate(code: "   ", streamer: FakeReportStreamer(events: []))
        #expect(viewModel.errorMessage == "请输入报告代码")

        let failing = FakeReportStreamer(events: [], error: .unauthorized(message: nil))
        await viewModel.generate(code: "HK.00700", streamer: failing)
        #expect(viewModel.requiresLogin)
        #expect(viewModel.errorMessage != nil)
        #expect(!viewModel.isStreaming)
    }

    @Test func ordersViewModelPagination() async {
        let (client, transport, _) = makeClient(stubs: [
            .init(json: #"[{"order":{"id":"o-1","status":"FILLED","price":350,"quantity":100,"trade_in":true},"instrument":{"code":"HK.00700","name":"Tencent"}}]"#),
            .init(json: "[]")
        ])
        let viewModel = OrdersViewModel(pageSize: 1)

        await viewModel.loadNextPage(api: client)
        #expect(viewModel.orders.count == 1)
        #expect(viewModel.hasMore)
        #expect(viewModel.page == 2)

        await viewModel.loadNextPage(api: client)
        #expect(viewModel.orders.count == 1)
        #expect(!viewModel.hasMore)
        #expect(queryItems(of: transport.requests[0].url)["page_size"] == "1")
    }
}

private struct FakeReportStreamer: ReportStreaming {
    let events: [ReportStreamEvent]
    let error: APIError?

    init(events: [ReportStreamEvent], error: APIError? = nil) {
        self.events = events
        self.error = error
    }

    func streamReport(reportCode: String) -> AsyncThrowingStream<ReportStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            for event in events {
                continuation.yield(event)
            }
            if let error {
                continuation.finish(throwing: error)
            } else {
                continuation.finish()
            }
        }
    }
}
