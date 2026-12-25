import Foundation

public struct DefinedItem: Codable, Equatable, Sendable, Identifiable {
    public let itemId: Int
    public let name: String
    public let itemValue: String?
    public let type: String
    public let editable: Bool
    public let secret: Bool
    public let note: String?
    public let userDefinedValue: String?

    public var id: Int { itemId }

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id"
        case name
        case itemValue = "item_value"
        case type
        case editable
        case secret
        case note
        case userDefinedValue = "user_defined_value"
    }

    public init(
        itemId: Int,
        name: String,
        itemValue: String? = nil,
        type: String = "",
        editable: Bool = true,
        secret: Bool = false,
        note: String? = nil,
        userDefinedValue: String? = nil
    ) {
        self.itemId = itemId
        self.name = name
        self.itemValue = itemValue
        self.type = type
        self.editable = editable
        self.secret = secret
        self.note = note
        self.userDefinedValue = userDefinedValue
    }
}
