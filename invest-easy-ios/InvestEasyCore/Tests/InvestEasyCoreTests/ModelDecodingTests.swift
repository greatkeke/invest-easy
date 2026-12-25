import Foundation
import Testing
@testable import InvestEasyCore

@Suite("Model decoding")
struct ModelDecodingTests {
    @Test func authTokenDecoding() throws {
        let token = try decode(AuthToken.self, #"{"access_token":"jwt-123","token_type":"bearer"}"#)
        #expect(token.accessToken == "jwt-123")
        #expect(token.tokenType == "bearer")
    }

    @Test func userDecoding() throws {
        let user = try decode(User.self, """
        {
          "id": "0f1e2d3c-0000-0000-0000-000000000001",
          "email": "user@example.com",
          "is_active": true,
          "is_superuser": false,
          "is_verified": true,
          "username": "greatkeke"
        }
        """)
        #expect(user.id == "0f1e2d3c-0000-0000-0000-000000000001")
        #expect(user.email == "user@example.com")
        #expect(user.username == "greatkeke")
        #expect(user.isActive == true)
        #expect(user.isSuperuser == false)
        #expect(user.isVerified == true)
    }

    @Test func accountAndAccountBalanceDecoding() throws {
        let accounts = try decode([Account].self, #"[{"id":"acc-1","name":"HKD Cash","ccy":"HKD"}]"#)
        #expect(accounts.first?.name == "HKD Cash")
        #expect(accounts.first?.ccy == "HKD")

        let balances = try decode([AccountBalance].self, """
        [
          {"id":"acc-1","name":"HKD Cash","balance_id":"bal-1","balance":12345.67,"ccy":"HKD"},
          {"id":"acc-2","name":"USD Cash","balance_id":null,"balance":null,"ccy":null}
        ]
        """)
        #expect(balances.count == 2)
        #expect(balances[0].balanceId == "bal-1")
        #expect(balances[0].balance == 12345.67)
        #expect(balances[1].balanceId == nil)
        #expect(balances[1].balance == nil)
        #expect(balances[1].ccy == nil)
    }

    @Test func balanceDetailDecoding() throws {
        let detail = try decode(BalanceDetail.self, """
        {"balances":[{"id":"bal-1","user_account_id":"ua-1","balance":100.5,"ccy":"HKD","is_overview":false,"is_active":true,"created_at":"2026-01-01T10:00:00","updated_at":"2026-01-01T10:00:00"}]}
        """)
        #expect(detail.balances.count == 1)
        #expect(detail.balances[0].balance == 100.5)
        #expect(detail.balances[0].userAccountId == "ua-1")
        #expect(detail.balances[0].isActive == true)
    }

    @Test func transferRecordsDecoding() throws {
        let response = try decode(TransferRecordsResponse.self, """
        {
          "records": [
            {
              "id": "rec-1",
              "balance_id": "bal-1",
              "amount": 500.0,
              "ccy": "HKD",
              "type": "transfer_in",
              "is_increment": true,
              "created_at": "2026-01-02T09:30:00",
              "updated_at": "2026-01-02T09:30:00",
              "is_active": true,
              "account_name": "HKD Cash"
            }
          ],
          "pagination": {"pageSize": 3, "pageIndex": 0}
        }
        """)
        #expect(response.records.count == 1)
        #expect(response.records[0].accountName == "HKD Cash")
        #expect(response.records[0].type == "transfer_in")
        #expect(response.records[0].amount == 500.0)
        #expect(response.pagination?.pageSize == 3)
        #expect(response.pagination?.pageIndex == 0)
    }

    @Test func positionDecodingMatchesBackendPositionResponse() throws {
        let positions = try decode([Position].self, """
        [{
          "id": "pos-1",
          "quantity": 100.0,
          "price": 350.5,
          "avg_price": 300.0,
          "market_value": 35050.0,
          "pl": 5050.0,
          "today_pl": 200.0,
          "percentage": 0.42,
          "instrument_code": "HK.00700",
          "instrument_name": "Tencent",
          "instrument_market": "HK",
          "ccy": "HKD"
        }]
        """)
        #expect(positions.count == 1)
        let position = positions[0]
        #expect(position.instrumentCode == "HK.00700")
        #expect(position.avgPrice == 300.0)
        #expect(position.marketValue == 35050.0)
        #expect(position.todayPl == 200.0)
        #expect(abs(position.plPercent - 5050.0 / 35050.0) < 0.0001)
    }

    @Test func marketSnapshotDecoding() throws {
        let snapshots = try decode([MarketSnapshot].self, """
        [
          {
            "code": "HK.00700",
            "name": "Tencent",
            "update_time": "2026-01-02 10:00:00",
            "last_price": 350.0,
            "open_price": 345.0,
            "high_price": 352.0,
            "low_price": 344.0,
            "prev_close_price": 340.0,
            "volume": 1000000,
            "turnover": 350000000.0,
            "turnover_rate": 0.12,
            "lot_size": 100,
            "pe_ratio": 20.5,
            "suspension": false
          },
          {"code": "US.AAPL", "name": "Apple", "last_price": null, "prev_close_price": null}
        ]
        """)
        #expect(snapshots.count == 2)
        let tencent = snapshots[0]
        #expect(tencent.code == "HK.00700")
        #expect(tencent.lastPrice == 350.0)
        #expect(tencent.prevClosePrice == 340.0)
        #expect(tencent.priceChange == 10.0)
        #expect(abs(tencent.priceChangePercent - 10.0 / 340.0 * 100) < 0.0001)
        #expect(tencent.updateTime == "2026-01-02 10:00:00")
        #expect(tencent.lotSize == 100)
        #expect(tencent.peRatio == 20.5)
        #expect(snapshots[1].lastPrice == 0)
        #expect(snapshots[1].prevClosePrice == 0)
    }

    @Test func rtDataDecodingAndTimeLabel() throws {
        let data = try decode([RTData].self, """
        [{
          "code": "HK.00700",
          "name": "Tencent",
          "time": "2026-01-02 09:30:00",
          "is_blank": false,
          "opened_mins": 0,
          "cur_price": 350.0,
          "last_close": 340.0,
          "avg_price": 348.0,
          "volume": 2000,
          "turnover": 700000.0
        }]
        """)
        #expect(data.count == 1)
        #expect(data[0].curPrice == 350.0)
        #expect(data[0].isBlank == false)
        #expect(data[0].timeLabel == "09:30")
    }

    @Test func searchInstrumentAndWatchlistDecoding() throws {
        let results = try decode([SearchResult].self, #"[{"code":"HK.00700","name":"Tencent","type":"STOCK","exchange":"HK"}]"#)
        #expect(results.first?.type == "STOCK")

        let instruments = try decode([InstrumentSummary].self, #"[{"code":"HK.00700","name":"Tencent"}]"#)
        #expect(instruments.first?.code == "HK.00700")

        let info = try decode(InstrumentInfo.self, """
        {
          "id": "ins-1",
          "code": "HK.00700",
          "name": "Tencent",
          "market": "HK",
          "ccy": "HKD",
          "lot_size": 100,
          "stock_type": "STOCK",
          "exchange_type": "HK",
          "listing_date": "2004-06-16T00:00:00",
          "suspension": false,
          "delisting": false,
          "updated_at": "2026-01-01T00:00:00"
        }
        """)
        #expect(info.code == "HK.00700")
        #expect(info.ccy == "HKD")
        #expect(info.lotSize == 100)
        #expect(info.listingDate == "2004-06-16T00:00:00")

        let watchlist = try decode([WatchlistItem].self, #"[{"code":"HK.00700","name":"Tencent","notes":"long term"}]"#)
        #expect(watchlist.first?.notes == "long term")

        let record = try decode(WatchlistRecord.self, #"{"id":"w-1","user_id":"u-1","instrument_id":"i-1","tags":null,"notes":"core","is_active":true,"created_at":"2026-01-01T00:00:00","updated_at":"2026-01-01T00:00:00"}"#)
        #expect(record.instrumentId == "i-1")
        #expect(record.notes == "core")
        #expect(record.isActive == true)
    }

    @Test func newsDecoding() throws {
        let news = try decode([NewsItem].self, """
        [{
          "id": "news-1",
          "title": "Market rallies",
          "description": "Stocks moved higher",
          "content": "Full article",
          "author": "Reporter",
          "published_at": "2026-01-02T08:00:00",
          "source": "Example News",
          "image_url": "https://example.com/a.jpg",
          "url": "https://example.com/a",
          "created_at": "2026-01-02T08:01:00",
          "updated_at": "2026-01-02T08:01:00",
          "is_active": true
        }]
        """)
        #expect(news.count == 1)
        #expect(news[0].title == "Market rallies")
        #expect(news[0].imageUrl == "https://example.com/a.jpg")
        #expect(news[0].publishedAt == "2026-01-02T08:00:00")
        #expect(news[0].source == "Example News")
    }

    @Test func tradeResponseAndOrderDecoding() throws {
        // `POST /api/trade/in` returns the SQLAlchemy order where status may be
        // serialized as the integer enum value (3 == FILLED).
        let response = try decode(TradeResponse.self, """
        {
          "success": true,
          "order": {
            "id": "order-1",
            "user_account_id": "ua-1",
            "instrument_id": "ins-1",
            "position_id": "pos-1",
            "quantity": 100.0,
            "price": 350.0,
            "trade_in": true,
            "status": 3,
            "created_at": "2026-01-02T10:00:00",
            "updated_at": "2026-01-02T10:00:00",
            "is_active": true
          }
        }
        """)
        #expect(response.success)
        #expect(response.order?.id == "order-1")
        #expect(response.order?.status == "FILLED")
        #expect(response.order?.tradeIn == true)
        #expect(response.order?.price == 350.0)

        let list = try decode([OrderListItem].self, """
        [{
          "order": {
            "id": "order-2",
            "user_account_id": "ua-1",
            "instrument_id": "ins-1",
            "position_id": "pos-1",
            "quantity": 100.0,
            "price": 350.0,
            "trade_in": false,
            "status": "FILLED",
            "created_at": "2026-01-02T10:00:00"
          },
          "instrument": {
            "id": "ins-1",
            "code": "HK.00700",
            "name": "Tencent",
            "market": "HK",
            "is_active": true
          }
        }]
        """)
        #expect(list.count == 1)
        #expect(list[0].order.status == "FILLED")
        #expect(list[0].instrument?.code == "HK.00700")
        #expect(list[0].instrument?.name == "Tencent")

        let emptyDetail = try decode(OrderDetail.self, "{}")
        #expect(emptyDetail.isEmpty)

        let detail = try decode(OrderDetail.self, """
        {
          "order": {"id":"order-2","quantity":100,"price":350,"trade_in":true,"status":"FILLED"},
          "instrument": {"id":"ins-1","code":"HK.00700","name":"Tencent"},
          "account": {"id":"acc-1","name":"HKD Cash","ccy":"HKD"},
          "balance": {"id":"bal-1","balance":1000.0,"ccy":"HKD"}
        }
        """)
        #expect(!detail.isEmpty)
        #expect(detail.account?.name == "HKD Cash")
        #expect(detail.balance?.balance == 1000.0)
    }

    @Test func exchangeAndSettingsDecoding() throws {
        let exchange = try decode(ExchangeResponse.self, #"{"success":true}"#)
        #expect(exchange.success)

        let items = try decode([DefinedItem].self, """
        [{
          "item_id": 1,
          "name": "risk_level",
          "item_value": "medium",
          "type": "TEXT",
          "editable": true,
          "secret": false,
          "note": "Risk preference",
          "user_defined_value": "low"
        }]
        """)
        #expect(items.count == 1)
        #expect(items[0].itemId == 1)
        #expect(items[0].userDefinedValue == "low")
        #expect(items[0].type == "TEXT")
    }

    @Test func reportSummaryDecoding() throws {
        let summary = try decode(ReportSummary.self, """
        {
          "watch": true,
          "advantage": "Strong moat",
          "risk": "Valuation",
          "current_price": 350.0,
          "price_range": [300, 330.5],
          "max_price": 280
        }
        """)
        #expect(summary.watch)
        #expect(summary.advantage == "Strong moat")
        #expect(summary.risk == "Valuation")
        #expect(summary.currentPrice == 350.0)
        #expect(summary.priceRange == [300, 330.5])
        #expect(summary.maxPrice == 280)

        // Backend fallback summary uses null for numeric fields.
        let fallback = try decode(ReportSummary.self, """
        {"watch": false, "advantage": "", "risk": "报告生成失败: timeout", "current_price": null, "price_range": [], "max_price": null}
        """)
        #expect(!fallback.watch)
        #expect(fallback.currentPrice == nil)
        #expect(fallback.maxPrice == nil)
        #expect(fallback.priceRange == [])
        #expect(fallback.risk == "报告生成失败: timeout")
    }

    @Test func requestEncodingUsesSnakeCaseKeys() throws {
        let trade = try JSONEncoder().encode(TradeRequest(accountId: "acc-1", code: "HK.00700", price: 350, quantity: 100))
        let tradeObject = jsonObject(trade)
        #expect(tradeObject["account_id"] as? String == "acc-1")
        #expect(tradeObject["code"] as? String == "HK.00700")
        #expect(tradeObject["price"] as? Double == 350)
        #expect(tradeObject["quantity"] as? Double == 100)

        let register = try JSONEncoder().encode(RegisterRequest(email: "a@b.com", username: "alice", password: "secret"))
        let registerObject = jsonObject(register)
        #expect(registerObject["email"] as? String == "a@b.com")
        #expect(registerObject["username"] as? String == "alice")
        #expect(registerObject["password"] as? String == "secret")

        let exchange = try JSONEncoder().encode(ExchangeRequest(fromAccountId: "a1", toAccountId: "a2", amount: 10.5))
        let exchangeObject = jsonObject(exchange)
        #expect(exchangeObject["from_account_id"] as? String == "a1")
        #expect(exchangeObject["to_account_id"] as? String == "a2")
        #expect(exchangeObject["amount"] as? Double == 10.5)

        let watch = try JSONEncoder().encode(WatchlistAddRequest(code: "HK.00700"))
        let watchObject = jsonObject(watch)
        #expect(watchObject["code"] as? String == "HK.00700")
        #expect(watchObject["tags"] == nil)
        #expect(watchObject["notes"] == nil)
    }
}
