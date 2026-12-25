import Foundation
import Observation

@MainActor
@Observable
public final class MarketViewModel {
    public private(set) var indices: [MarketIndex] = []
    public private(set) var watchlist: [WatchlistQuote] = []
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
            let indexSnapshots = try await api.marketSnapshot(codes: MarketIndex.defaultCodes)
            indices = indexSnapshots.map { snapshot in
                MarketIndex(
                    name: snapshot.name,
                    code: snapshot.code,
                    price: snapshot.lastPrice,
                    change: snapshot.priceChange,
                    percent: String(format: "%.2f", snapshot.priceChangePercent)
                )
            }
            let items = try await api.watchlist()
            let codes = items.map(\.code)
            let snapshots: [MarketSnapshot]
            if codes.isEmpty {
                snapshots = []
            } else {
                snapshots = try await api.marketSnapshot(codes: codes)
            }
            watchlist = Self.enrich(items: items, snapshots: snapshots)
        } catch {
            handle(error)
        }
    }

    public func refreshWatchlist(api: APIClient) async {
        errorMessage = nil
        requiresLogin = false
        do {
            let items = try await api.watchlist()
            let codes = items.map(\.code)
            let snapshots: [MarketSnapshot]
            if codes.isEmpty {
                snapshots = []
            } else {
                snapshots = try await api.marketSnapshot(codes: codes)
            }
            watchlist = Self.enrich(items: items, snapshots: snapshots)
        } catch {
            handle(error)
        }
    }

    public func addToWatchlist(code: String, api: APIClient) async -> Bool {
        do {
            _ = try await api.addToWatchlist(code: code)
            await refreshWatchlist(api: api)
            return true
        } catch {
            handle(error)
            return false
        }
    }

    public func removeFromWatchlist(code: String, api: APIClient) async -> Bool {
        do {
            try await api.removeFromWatchlist(code: code)
            watchlist.removeAll { $0.code == code }
            return true
        } catch {
            handle(error)
            return false
        }
    }

    public static func enrich(items: [WatchlistItem], snapshots: [MarketSnapshot]) -> [WatchlistQuote] {
        let byCode = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.code, $0) })
        return items.map { item in
            guard let snapshot = byCode[item.code] else {
                return WatchlistQuote(code: item.code, name: item.name, notes: item.notes)
            }
            return WatchlistQuote(
                code: item.code,
                name: item.name,
                notes: item.notes,
                price: snapshot.lastPrice,
                change: snapshot.priceChange,
                percent: snapshot.priceChangePercent,
                turnover: snapshot.turnover
            )
        }
    }

    private func handle(_ error: Error) {
        if let apiError = error as? APIError, apiError.isUnauthorized {
            requiresLogin = true
        }
        errorMessage = error.localizedDescription
    }
}
