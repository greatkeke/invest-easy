import Foundation
import Observation

@MainActor
@Observable
public final class HomeViewModel {
    public private(set) var accounts: [AccountBalance] = []
    public private(set) var overviewBalance: AccountBalance?
    public private(set) var positions: [Position] = []
    public private(set) var isLoading = false
    public var errorMessage: String?
    public private(set) var requiresLogin = false

    public init() {}

    public func load(api: APIClient) async {
        isLoading = true
        errorMessage = nil
        requiresLogin = false
        defer { isLoading = false }
        do {
            accounts = try await api.accountBalances(isOverview: false)
            let overviews = try await api.accountBalances(isOverview: true)
            overviewBalance = overviews.first
            positions = try await api.positions()
        } catch {
            handle(error)
        }
    }

    public var totalMarketValue: Double {
        positions.reduce(0) { $0 + $1.marketValue }
    }

    public var totalProfitLoss: Double {
        positions.reduce(0) { $0 + $1.pl }
    }

    public var totalTodayProfitLoss: Double {
        positions.reduce(0) { $0 + $1.todayPl }
    }

    private func handle(_ error: Error) {
        if let apiError = error as? APIError, apiError.isUnauthorized {
            requiresLogin = true
        }
        errorMessage = error.localizedDescription
    }
}
