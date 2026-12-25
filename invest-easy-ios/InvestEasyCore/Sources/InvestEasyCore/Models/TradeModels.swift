import Foundation

public struct TradeRequest: Codable, Equatable, Sendable {
    public let accountId: String
    public let code: String
    public let price: Double
    public let quantity: Double

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case code
        case price
        case quantity
    }

    public init(accountId: String, code: String, price: Double, quantity: Double) {
        self.accountId = accountId
        self.code = code
        self.price = price
        self.quantity = quantity
    }
}

public struct Order: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let userAccountId: String?
    public let instrumentId: String?
    public let positionId: String?
    public let quantity: Double?
    public let price: Double?
    public let tradeIn: Bool?
    public let status: String?
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case userAccountId = "user_account_id"
        case instrumentId = "instrument_id"
        case positionId = "position_id"
        case quantity
        case price
        case tradeIn = "trade_in"
        case status
        case createdAt = "created_at"
    }

    public init(
        id: String,
        userAccountId: String? = nil,
        instrumentId: String? = nil,
        positionId: String? = nil,
        quantity: Double? = nil,
        price: Double? = nil,
        tradeIn: Bool? = nil,
        status: String? = nil,
        createdAt: String? = nil
    ) {
        self.id = id
        self.userAccountId = userAccountId
        self.instrumentId = instrumentId
        self.positionId = positionId
        self.quantity = quantity
        self.price = price
        self.tradeIn = tradeIn
        self.status = status
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id) ?? ""
        userAccountId = try container.decodeFlexibleStringIfPresent(forKey: .userAccountId)
        instrumentId = try container.decodeFlexibleStringIfPresent(forKey: .instrumentId)
        positionId = try container.decodeFlexibleStringIfPresent(forKey: .positionId)
        quantity = try container.decodeFlexibleDoubleIfPresent(forKey: .quantity)
        price = try container.decodeFlexibleDoubleIfPresent(forKey: .price)
        tradeIn = try? container.decodeIfPresent(Bool.self, forKey: .tradeIn)
        createdAt = try container.decodeFlexibleStringIfPresent(forKey: .createdAt)
        status = Self.decodeStatus(from: container)
    }

    private static func decodeStatus(from container: KeyedDecodingContainer<CodingKeys>) -> String? {
        guard container.contains(.status), (try? container.decodeNil(forKey: .status)) == false else {
            return nil
        }
        if let text = try? container.decode(String.self, forKey: .status) {
            return text
        }
        if let number = try? container.decode(Int.self, forKey: .status) {
            switch number {
            case 1: return "QUEUED"
            case 2: return "WORKING"
            case 3: return "FILLED"
            case 4: return "DEACTIVATED"
            default: return String(number)
            }
        }
        return nil
    }
}

public struct TradeResponse: Codable, Equatable, Sendable {
    public let success: Bool
    public let order: Order?

    public init(success: Bool, order: Order? = nil) {
        self.success = success
        self.order = order
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = (try? container.decode(Bool.self, forKey: .success)) ?? false
        order = try? container.decodeIfPresent(Order.self, forKey: .order)
    }

    enum CodingKeys: String, CodingKey {
        case success
        case order
    }
}

public struct OrderListItem: Codable, Equatable, Sendable {
    public let order: Order
    public let instrument: InstrumentInfo?

    public init(order: Order, instrument: InstrumentInfo? = nil) {
        self.order = order
        self.instrument = instrument
    }
}

public struct OrderDetail: Codable, Equatable, Sendable {
    public let order: Order?
    public let instrument: InstrumentInfo?
    public let account: Account?
    public let balance: Balance?

    public init(order: Order? = nil, instrument: InstrumentInfo? = nil, account: Account? = nil, balance: Balance? = nil) {
        self.order = order
        self.instrument = instrument
        self.account = account
        self.balance = balance
    }

    public var isEmpty: Bool { order == nil }
}

public struct ExchangeRequest: Encodable, Equatable, Sendable {
    public let fromAccountId: String
    public let toAccountId: String
    public let amount: Double

    enum CodingKeys: String, CodingKey {
        case fromAccountId = "from_account_id"
        case toAccountId = "to_account_id"
        case amount
    }

    public init(fromAccountId: String, toAccountId: String, amount: Double) {
        self.fromAccountId = fromAccountId
        self.toAccountId = toAccountId
        self.amount = amount
    }
}

public struct ExchangeResponse: Codable, Equatable, Sendable {
    public let success: Bool

    public init(success: Bool) {
        self.success = success
    }
}
