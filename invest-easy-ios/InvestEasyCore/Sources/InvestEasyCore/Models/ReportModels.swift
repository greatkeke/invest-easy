import Foundation

/// Structured result emitted by `GET /api/reports/generate/{report_code}` between
/// `[[final output start]]` and `[[final output end]]`.
public struct ReportSummary: Codable, Equatable, Sendable {
    public let watch: Bool
    public let advantage: String
    public let risk: String
    public let currentPrice: Double?
    public let priceRange: [Double]
    public let maxPrice: Double?

    enum CodingKeys: String, CodingKey {
        case watch
        case advantage
        case risk
        case currentPrice = "current_price"
        case priceRange = "price_range"
        case maxPrice = "max_price"
    }

    public init(
        watch: Bool = false,
        advantage: String = "",
        risk: String = "",
        currentPrice: Double? = nil,
        priceRange: [Double] = [],
        maxPrice: Double? = nil
    ) {
        self.watch = watch
        self.advantage = advantage
        self.risk = risk
        self.currentPrice = currentPrice
        self.priceRange = priceRange
        self.maxPrice = maxPrice
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        watch = (try? container.decode(Bool.self, forKey: .watch)) ?? false
        advantage = (try? container.decode(String.self, forKey: .advantage)) ?? ""
        risk = (try? container.decode(String.self, forKey: .risk)) ?? ""
        currentPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .currentPrice)
        maxPrice = try container.decodeFlexibleDoubleIfPresent(forKey: .maxPrice)
        if let values = try? container.decode([Double].self, forKey: .priceRange) {
            priceRange = values
        } else if let values = try? container.decode([FlexibleDouble].self, forKey: .priceRange) {
            priceRange = values.compactMap(\.value)
        } else {
            priceRange = []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(watch, forKey: .watch)
        try container.encode(advantage, forKey: .advantage)
        try container.encode(risk, forKey: .risk)
        try container.encodeIfPresent(currentPrice, forKey: .currentPrice)
        try container.encode(priceRange, forKey: .priceRange)
        try container.encodeIfPresent(maxPrice, forKey: .maxPrice)
    }
}

private struct FlexibleDouble: Decodable {
    let value: Double?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let double = try? container.decode(Double.self) {
            value = double
        } else if let int = try? container.decode(Int.self) {
            value = Double(int)
        } else if let string = try? container.decode(String.self) {
            value = Double(string)
        } else {
            value = nil
        }
    }
}
