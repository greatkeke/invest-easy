import Foundation

public struct NewsItem: Codable, Equatable, Sendable, Identifiable {
    public let id: String?
    public let title: String
    public let description: String?
    public let content: String?
    public let author: String?
    public let publishedAt: String?
    public let source: String?
    public let imageUrl: String?
    public let url: String?
    public let createdAt: String?
    public let isActive: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case content
        case author
        case publishedAt = "published_at"
        case source
        case imageUrl = "image_url"
        case url
        case createdAt = "created_at"
        case isActive = "is_active"
    }

    public init(
        id: String? = nil,
        title: String,
        description: String? = nil,
        content: String? = nil,
        author: String? = nil,
        publishedAt: String? = nil,
        source: String? = nil,
        imageUrl: String? = nil,
        url: String? = nil,
        createdAt: String? = nil,
        isActive: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.content = content
        self.author = author
        self.publishedAt = publishedAt
        self.source = source
        self.imageUrl = imageUrl
        self.url = url
        self.createdAt = createdAt
        self.isActive = isActive
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id)
        title = (try? container.decode(String.self, forKey: .title)) ?? ""
        description = try? container.decodeIfPresent(String.self, forKey: .description)
        content = try? container.decodeIfPresent(String.self, forKey: .content)
        author = try? container.decodeIfPresent(String.self, forKey: .author)
        publishedAt = try container.decodeFlexibleStringIfPresent(forKey: .publishedAt)
        source = try? container.decodeIfPresent(String.self, forKey: .source)
        imageUrl = try? container.decodeIfPresent(String.self, forKey: .imageUrl)
        url = try? container.decodeIfPresent(String.self, forKey: .url)
        createdAt = try container.decodeFlexibleStringIfPresent(forKey: .createdAt)
        isActive = try? container.decodeIfPresent(Bool.self, forKey: .isActive)
    }

    /// Stable identity for SwiftUI lists when the backend omits `id`.
    public var stableID: String {
        id ?? url ?? "\(title)-\(publishedAt ?? "")"
    }
}
