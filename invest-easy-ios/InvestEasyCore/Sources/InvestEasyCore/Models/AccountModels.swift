import Foundation

public struct Account: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let ccy: String

    public init(id: String, name: String, ccy: String) {
        self.id = id
        self.name = name
        self.ccy = ccy
    }
}

public struct AccountBalance: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let ccy: String?
    public let balanceId: String?
    public let balance: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case ccy
        case balanceId = "balance_id"
        case balance
    }

    public init(
        id: String,
        name: String,
        ccy: String? = nil,
        balanceId: String? = nil,
        balance: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.ccy = ccy
        self.balanceId = balanceId
        self.balance = balance
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id) ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        ccy = try container.decodeIfPresent(String.self, forKey: .ccy)
        balanceId = try container.decodeFlexibleStringIfPresent(forKey: .balanceId)
        balance = try container.decodeFlexibleDoubleIfPresent(forKey: .balance)
    }

    public var displayCurrency: String { ccy ?? "" }
}

public struct Balance: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let userAccountId: String?
    public let balance: Double
    public let ccy: String
    public let isOverview: Bool?
    public let isActive: Bool?
    public let createdAt: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case userAccountId = "user_account_id"
        case balance
        case ccy
        case isOverview = "is_overview"
        case isActive = "is_active"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id) ?? ""
        userAccountId = try container.decodeFlexibleStringIfPresent(forKey: .userAccountId)
        balance = try container.decodeFlexibleDoubleIfPresent(forKey: .balance) ?? 0
        ccy = (try? container.decode(String.self, forKey: .ccy)) ?? ""
        isOverview = try? container.decodeIfPresent(Bool.self, forKey: .isOverview)
        isActive = try? container.decodeIfPresent(Bool.self, forKey: .isActive)
        createdAt = try container.decodeFlexibleStringIfPresent(forKey: .createdAt)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
    }
}

public struct BalanceDetail: Codable, Equatable, Sendable {
    public let balances: [Balance]

    public init(balances: [Balance]) {
        self.balances = balances
    }
}

public struct TransferRequest: Encodable, Equatable, Sendable {
    public let accountId: String
    public let amount: Double
    public let transferIn: Bool?
    public let password: String?

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case amount
        case transferIn = "transfer_in"
        case password
    }

    public init(accountId: String, amount: Double, transferIn: Bool? = nil, password: String? = nil) {
        self.accountId = accountId
        self.amount = amount
        self.transferIn = transferIn
        self.password = password
    }
}

public struct TransferResponse: Codable, Equatable, Sendable {
    public let status: Bool?
    public let message: String?

    public init(status: Bool? = nil, message: String? = nil) {
        self.status = status
        self.message = message
    }
}

public struct TransferRecord: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let balanceId: String?
    public let amount: Double
    public let ccy: String
    public let type: String
    public let isIncrement: Bool?
    public let accountName: String?
    public let createdAt: String?
    public let updatedAt: String?
    public let isActive: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case balanceId = "balance_id"
        case amount
        case ccy
        case type
        case isIncrement = "is_increment"
        case accountName = "account_name"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case isActive = "is_active"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id) ?? ""
        balanceId = try container.decodeFlexibleStringIfPresent(forKey: .balanceId)
        amount = try container.decodeFlexibleDoubleIfPresent(forKey: .amount) ?? 0
        ccy = (try? container.decode(String.self, forKey: .ccy)) ?? ""
        type = try container.decodeFlexibleStringIfPresent(forKey: .type) ?? ""
        isIncrement = try? container.decodeIfPresent(Bool.self, forKey: .isIncrement)
        accountName = try container.decodeFlexibleStringIfPresent(forKey: .accountName)
        createdAt = try container.decodeFlexibleStringIfPresent(forKey: .createdAt)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        isActive = try? container.decodeIfPresent(Bool.self, forKey: .isActive)
    }
}

public struct TransferPagination: Codable, Equatable, Sendable {
    public let pageSize: Int
    public let pageIndex: Int

    enum CodingKeys: String, CodingKey {
        case pageSize
        case pageIndex
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pageSize = (try? container.decode(Int.self, forKey: .pageSize)) ?? 0
        pageIndex = (try? container.decode(Int.self, forKey: .pageIndex)) ?? 0
    }
}

public struct TransferRecordsResponse: Codable, Equatable, Sendable {
    public let records: [TransferRecord]
    public let pagination: TransferPagination?
}
