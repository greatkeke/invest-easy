import Foundation
import Observation

@MainActor
@Observable
public final class NewsViewModel {
    public private(set) var items: [NewsItem] = []
    public private(set) var page = 1
    public private(set) var isLoading = false
    public private(set) var hasMore = true
    public var errorMessage: String?
    public private(set) var requiresLogin = false
    public let pageSize: Int

    public init(pageSize: Int = 10) {
        self.pageSize = pageSize
    }

    public func loadNextPage(api: APIClient) async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        errorMessage = nil
        requiresLogin = false
        defer { isLoading = false }
        do {
            let newItems = try await api.news(page: page, pageSize: pageSize)
            if newItems.isEmpty {
                hasMore = false
            } else {
                items.append(contentsOf: newItems)
                page += 1
            }
        } catch {
            handle(error)
        }
    }

    public func refresh(api: APIClient) async {
        items = []
        page = 1
        hasMore = true
        await loadNextPage(api: api)
    }

    private func handle(_ error: Error) {
        if let apiError = error as? APIError, apiError.isUnauthorized {
            requiresLogin = true
        }
        errorMessage = error.localizedDescription
    }
}
