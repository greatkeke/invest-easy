import Foundation

public struct Position: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let quantity: Double
    public let price: Double
    public let avgPrice: Double
    public let marketValue: Double
    public let pl: Double
    public let todayPl: Double
    public let percentage: Double
    public let instrumentCode: String
    public let instrumentName: String
    public let instrumentMarket: String
    public let ccy: String

    enum CodingKeys: String, CodingKey {
        case id
        case quantity
        case price
        case avgPrice = "avg_price"
        case marketValue = "market_value"
        case pl
        case todayPl = "today_pl"
        case percentage
        case instrumentCode = "instrument_code"
        case instrumentName = "instrument_name"
        case instrumentMarket = "instrument_market"
        case ccy
    }

    public init(
        id: String,
        quantity: Double,
        price: Double,
        avgPrice: Double,
        marketValue: Double,
        pl: Double,
        todayPl: Double,
        percentage: Double,
        instrumentCode: String,
        instrumentName: String,
        instrumentMarket: String,
        ccy: String
    ) {
        self.id = id
        self.quantity = quantity
        self.price = price
        self.avgPrice = avgPrice
        self.marketValue = marketValue
        self.pl = pl
        self.todayPl = todayPl
        self.percentage = percentage
        self.instrumentCode = instrumentCode
        self.instrumentName = instrumentName
        self.instrumentMarket = instrumentMarket
        self.ccy = ccy
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id) ?? ""
        quantity = try container.decodeFlexibleDoubleIfPresent(forKey: .quantity) ?? 0
        price = try container.decodeFlexibleDoubleIfPresent(forKey: .price) ?? 0
        avgPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .avgPrice) ?? 0
        marketValue = try container.decodeFlexibleDoubleIfPresent(forKey: .marketValue) ?? 0
        pl = try container.decodeFlexibleDoubleIfPresent(forKey: .pl) ?? 0
        todayPl = try container.decodeFlexibleDoubleIfPresent(forKey: .todayPl) ?? 0
        percentage = try container.decodeFlexibleDoubleIfPresent(forKey: .percentage) ?? 0
        instrumentCode = (try? container.decode(String.self, forKey: .instrumentCode)) ?? ""
        instrumentName = (try? container.decode(String.self, forKey: .instrumentName)) ?? ""
        instrumentMarket = (try? container.decode(String.self, forKey: .instrumentMarket)) ?? ""
        ccy = (try? container.decode(String.self, forKey: .ccy)) ?? ""
    }

    /// Profit/loss ratio relative to market value, matching the existing web client.
    public var plPercent: Double {
        marketValue == 0 ? 0 : pl / marketValue
    }

    public var todayPlPercent: Double {
        marketValue == 0 ? 0 : todayPl / marketValue
    }
}
