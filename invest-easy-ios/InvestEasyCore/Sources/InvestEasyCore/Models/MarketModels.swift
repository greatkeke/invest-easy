import Foundation

public struct MarketSnapshot: Codable, Equatable, Sendable {
    public let code: String
    public let name: String
    public let updateTime: String?
    public let lastPrice: Double
    public let openPrice: Double?
    public let highPrice: Double?
    public let lowPrice: Double?
    public let prevClosePrice: Double
    public let volume: Double?
    public let turnover: Double?
    public let turnoverRate: Double?
    public let lotSize: Double?
    public let priceSpread: Double?
    public let amplitude: Double?
    public let avgPrice: Double?
    public let peRatio: Double?
    public let pbRatio: Double?
    public let peTtmRatio: Double?
    public let suspension: Bool?

    enum CodingKeys: String, CodingKey {
        case code
        case name
        case updateTime = "update_time"
        case lastPrice = "last_price"
        case openPrice = "open_price"
        case highPrice = "high_price"
        case lowPrice = "low_price"
        case prevClosePrice = "prev_close_price"
        case volume
        case turnover
        case turnoverRate = "turnover_rate"
        case lotSize = "lot_size"
        case priceSpread = "price_spread"
        case amplitude
        case avgPrice = "avg_price"
        case peRatio = "pe_ratio"
        case pbRatio = "pb_ratio"
        case peTtmRatio = "pe_ttm_ratio"
        case suspension
    }

    public init(
        code: String,
        name: String,
        updateTime: String? = nil,
        lastPrice: Double = 0,
        openPrice: Double? = nil,
        highPrice: Double? = nil,
        lowPrice: Double? = nil,
        prevClosePrice: Double = 0,
        volume: Double? = nil,
        turnover: Double? = nil,
        turnoverRate: Double? = nil,
        lotSize: Double? = nil,
        priceSpread: Double? = nil,
        amplitude: Double? = nil,
        avgPrice: Double? = nil,
        peRatio: Double? = nil,
        pbRatio: Double? = nil,
        peTtmRatio: Double? = nil,
        suspension: Bool? = nil
    ) {
        self.code = code
        self.name = name
        self.updateTime = updateTime
        self.lastPrice = lastPrice
        self.openPrice = openPrice
        self.highPrice = highPrice
        self.lowPrice = lowPrice
        self.prevClosePrice = prevClosePrice
        self.volume = volume
        self.turnover = turnover
        self.turnoverRate = turnoverRate
        self.lotSize = lotSize
        self.priceSpread = priceSpread
        self.amplitude = amplitude
        self.avgPrice = avgPrice
        self.peRatio = peRatio
        self.pbRatio = pbRatio
        self.peTtmRatio = peTtmRatio
        self.suspension = suspension
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? container.decode(String.self, forKey: .code)) ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        updateTime = try container.decodeFlexibleStringIfPresent(forKey: .updateTime)
        lastPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .lastPrice) ?? 0
        openPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .openPrice)
        highPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .highPrice)
        lowPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .lowPrice)
        prevClosePrice = try container.decodeFlexibleDoubleIfPresent(forKey: .prevClosePrice) ?? 0
        volume = try container.decodeFlexibleDoubleIfPresent(forKey: .volume)
        turnover = try container.decodeFlexibleDoubleIfPresent(forKey: .turnover)
        turnoverRate = try container.decodeFlexibleDoubleIfPresent(forKey: .turnoverRate)
        lotSize = try container.decodeFlexibleDoubleIfPresent(forKey: .lotSize)
        priceSpread = try container.decodeFlexibleDoubleIfPresent(forKey: .priceSpread)
        amplitude = try container.decodeFlexibleDoubleIfPresent(forKey: .amplitude)
        avgPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .avgPrice)
        peRatio = try container.decodeFlexibleDoubleIfPresent(forKey: .peRatio)
        pbRatio = try container.decodeFlexibleDoubleIfPresent(forKey: .pbRatio)
        peTtmRatio = try container.decodeFlexibleDoubleIfPresent(forKey: .peTtmRatio)
        suspension = try? container.decodeIfPresent(Bool.self, forKey: .suspension)
    }

    public var priceChange: Double { lastPrice - prevClosePrice }

    public var priceChangePercent: Double {
        prevClosePrice == 0 ? 0 : (lastPrice - prevClosePrice) / prevClosePrice * 100
    }
}

public struct RTData: Codable, Equatable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let time: String
    public let isBlank: Bool
    public let openedMins: Double?
    public let curPrice: Double
    public let lastClose: Double
    public let avgPrice: Double?
    public let volume: Double?
    public let turnover: Double?

    enum CodingKeys: String, CodingKey {
        case code
        case name
        case time
        case isBlank = "is_blank"
        case openedMins = "opened_mins"
        case curPrice = "cur_price"
        case lastClose = "last_close"
        case avgPrice = "avg_price"
        case volume
        case turnover
    }

    public var id: String { "\(code)-\(time)" }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? container.decode(String.self, forKey: .code)) ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        time = try container.decodeFlexibleStringIfPresent(forKey: .time) ?? ""
        isBlank = (try? container.decode(Bool.self, forKey: .isBlank)) ?? false
        openedMins = try container.decodeFlexibleDoubleIfPresent(forKey: .openedMins)
        curPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .curPrice) ?? 0
        lastClose = try container.decodeFlexibleDoubleIfPresent(forKey: .lastClose) ?? 0
        avgPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .avgPrice)
        volume = try container.decodeFlexibleDoubleIfPresent(forKey: .volume)
        turnover = try container.decodeFlexibleDoubleIfPresent(forKey: .turnover)
    }

    /// Extracts `HH:mm` from the backend timestamp, e.g. `"2026-01-02 09:30:00"`.
    public var timeLabel: String {
        guard let timePart = time.split(separator: " ").last else { return time }
        let text = String(timePart)
        return text.count >= 5 ? String(text.prefix(5)) : text
    }
}

public struct SearchResult: Codable, Equatable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let type: String?
    public let exchange: String?

    public var id: String { code }

    enum CodingKeys: String, CodingKey {
        case code
        case name
        case type
        case exchange
    }

    public init(code: String, name: String, type: String? = nil, exchange: String? = nil) {
        self.code = code
        self.name = name
        self.type = type
        self.exchange = exchange
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? container.decode(String.self, forKey: .code)) ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        type = try? container.decodeIfPresent(String.self, forKey: .type)
        exchange = try? container.decodeIfPresent(String.self, forKey: .exchange)
    }
}

public struct InstrumentSummary: Codable, Equatable, Sendable, Identifiable {
    public let code: String
    public let name: String

    public var id: String { code }

    public init(code: String, name: String) {
        self.code = code
        self.name = name
    }
}

public struct InstrumentInfo: Codable, Equatable, Sendable {
    public let id: String?
    public let code: String
    public let name: String
    public let market: String?
    public let ccy: String?
    public let lotSize: Double?
    public let stockType: String?
    public let stockChildType: String?
    public let exchangeType: String?
    public let listingDate: String?
    public let suspension: Bool?
    public let delisting: Bool?
    public let updatedAt: String?
    public let isActive: Bool?
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case code
        case name
        case market
        case ccy
        case lotSize = "lot_size"
        case stockType = "stock_type"
        case stockChildType = "stock_child_type"
        case exchangeType = "exchange_type"
        case listingDate = "listing_date"
        case suspension
        case delisting
        case updatedAt = "updated_at"
        case isActive = "is_active"
        case createdAt = "created_at"
    }

    public init(
        id: String? = nil,
        code: String,
        name: String,
        market: String? = nil,
        ccy: String? = nil,
        lotSize: Double? = nil,
        stockType: String? = nil,
        stockChildType: String? = nil,
        exchangeType: String? = nil,
        listingDate: String? = nil,
        suspension: Bool? = nil,
        delisting: Bool? = nil,
        updatedAt: String? = nil,
        isActive: Bool? = nil,
        createdAt: String? = nil
    ) {
        self.id = id
        self.code = code
        self.name = name
        self.market = market
        self.ccy = ccy
        self.lotSize = lotSize
        self.stockType = stockType
        self.stockChildType = stockChildType
        self.exchangeType = exchangeType
        self.listingDate = listingDate
        self.suspension = suspension
        self.delisting = delisting
        self.updatedAt = updatedAt
        self.isActive = isActive
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id)
        code = (try? container.decode(String.self, forKey: .code)) ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        market = try? container.decodeIfPresent(String.self, forKey: .market)
        ccy = try? container.decodeIfPresent(String.self, forKey: .ccy)
        lotSize = try container.decodeFlexibleDoubleIfPresent(forKey: .lotSize)
        stockType = try? container.decodeIfPresent(String.self, forKey: .stockType)
        stockChildType = try? container.decodeIfPresent(String.self, forKey: .stockChildType)
        exchangeType = try? container.decodeIfPresent(String.self, forKey: .exchangeType)
        listingDate = try container.decodeFlexibleStringIfPresent(forKey: .listingDate)
        suspension = try? container.decodeIfPresent(Bool.self, forKey: .suspension)
        delisting = try? container.decodeIfPresent(Bool.self, forKey: .delisting)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        isActive = try? container.decodeIfPresent(Bool.self, forKey: .isActive)
        createdAt = try container.decodeFlexibleStringIfPresent(forKey: .createdAt)
    }
}

public struct WatchlistItem: Codable, Equatable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let notes: String?

    public var id: String { code }

    public init(code: String, name: String, notes: String? = nil) {
        self.code = code
        self.name = name
        self.notes = notes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? container.decode(String.self, forKey: .code)) ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        notes = try? container.decodeIfPresent(String.self, forKey: .notes)
    }
}

public struct WatchlistAddRequest: Encodable, Equatable, Sendable {
    public let code: String
    public let tags: String?
    public let notes: String?

    public init(code: String, tags: String? = nil, notes: String? = nil) {
        self.code = code
        self.tags = tags
        self.notes = notes
    }
}

/// Raw watchlist row returned by `POST /api/watchlist/add`.
public struct WatchlistRecord: Codable, Equatable, Sendable {
    public let id: String?
    public let userId: String?
    public let instrumentId: String?
    public let tags: String?
    public let notes: String?
    public let isActive: Bool?
    public let createdAt: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case instrumentId = "instrument_id"
        case tags
        case notes
        case isActive = "is_active"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id)
        userId = try container.decodeFlexibleStringIfPresent(forKey: .userId)
        instrumentId = try container.decodeFlexibleStringIfPresent(forKey: .instrumentId)
        tags = try? container.decodeIfPresent(String.self, forKey: .tags)
        notes = try? container.decodeIfPresent(String.self, forKey: .notes)
        isActive = try? container.decodeIfPresent(Bool.self, forKey: .isActive)
        createdAt = try container.decodeFlexibleStringIfPresent(forKey: .createdAt)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
    }
}

public struct WatchlistQuote: Equatable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let notes: String?
    public let price: Double?
    public let change: Double?
    public let percent: Double?
    public let turnover: Double?

    public var id: String { code }

    public init(
        code: String,
        name: String,
        notes: String? = nil,
        price: Double? = nil,
        change: Double? = nil,
        percent: Double? = nil,
        turnover: Double? = nil
    ) {
        self.code = code
        self.name = name
        self.notes = notes
        self.price = price
        self.change = change
        self.percent = percent
        self.turnover = turnover
    }
}

public struct MarketIndex: Equatable, Sendable, Identifiable {
    public let name: String
    public let code: String
    public let price: Double
    public let change: Double
    public let percent: String

    public var id: String { code }

    public init(name: String, code: String, price: Double, change: Double, percent: String) {
        self.name = name
        self.code = code
        self.price = price
        self.change = change
        self.percent = percent
    }

    public static let defaultCodes: [String] = [
        "HK.800000",
        "HK.03032",
        "US.QQQ",
        "SH.000001",
        "SH.000300",
        "SZ.399001",
        "SZ.399006"
    ]
}
