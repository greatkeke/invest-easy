import Foundation
import Observation

@MainActor
@Observable
public final class OrdersViewModel {
    public private(set) var orders: [OrderListItem] = []
    public private(set) var page = 1
    public private(set) var isLoading = false
    public private(set) var hasMore = true
    public var errorMessage: String?
    public private(set) var requiresLogin = false
    public let pageSize: Int

    public init(pageSize: Int = 5) {
        self.pageSize = pageSize
    }

    public func loadNextPage(api: APIClient) async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        errorMessage = nil
        requiresLogin = false
        defer { isLoading = false }
        do {
            let newOrders = try await api.orders(page: page, pageSize: pageSize)
            if newOrders.isEmpty {
                hasMore = false
            } else {
                orders.append(contentsOf: newOrders)
                page += 1
                if newOrders.count < pageSize {
                    hasMore = false
                }
            }
        } catch {
            handle(error)
        }
    }

    public func refresh(api: APIClient) async {
        orders = []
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
