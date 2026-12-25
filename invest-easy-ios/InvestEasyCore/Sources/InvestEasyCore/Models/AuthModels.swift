import Foundation

public struct AuthToken: Codable, Equatable, Sendable {
    public let accessToken: String
    public let tokenType: String

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
    }

    public init(accessToken: String, tokenType: String = "bearer") {
        self.accessToken = accessToken
        self.tokenType = tokenType
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try container.decode(String.self, forKey: .accessToken)
        tokenType = (try? container.decode(String.self, forKey: .tokenType)) ?? "bearer"
    }
}

public struct User: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let email: String
    public let username: String?
    public let isActive: Bool?
    public let isSuperuser: Bool?
    public let isVerified: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case username
        case isActive = "is_active"
        case isSuperuser = "is_superuser"
        case isVerified = "is_verified"
    }

    public init(
        id: String,
        email: String,
        username: String? = nil,
        isActive: Bool? = nil,
        isSuperuser: Bool? = nil,
        isVerified: Bool? = nil
    ) {
        self.id = id
        self.email = email
        self.username = username
        self.isActive = isActive
        self.isSuperuser = isSuperuser
        self.isVerified = isVerified
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id) ?? ""
        email = (try? container.decode(String.self, forKey: .email)) ?? ""
        username = try? container.decodeIfPresent(String.self, forKey: .username)
        isActive = try? container.decodeIfPresent(Bool.self, forKey: .isActive)
        isSuperuser = try? container.decodeIfPresent(Bool.self, forKey: .isSuperuser)
        isVerified = try? container.decodeIfPresent(Bool.self, forKey: .isVerified)
    }
}

public struct RegisterRequest: Encodable, Equatable, Sendable {
    public let email: String
    public let username: String
    public let password: String

    public init(email: String, username: String, password: String) {
        self.email = email
        self.username = username
        self.password = password
    }
}

public struct LoginForm: Equatable, Sendable {
    public let username: String
    public let password: String

    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }

    /// Encodes the form using `application/x-www-form-urlencoded` rules.
    public var urlEncodedBody: String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._*")
        func encode(_ value: String) -> String {
            value.addingPercentEncoding(withAllowedCharacters: allowed)?
                .replacingOccurrences(of: "%20", with: "+") ?? value
        }
        return "username=\(encode(username))&password=\(encode(password))"
    }
}
