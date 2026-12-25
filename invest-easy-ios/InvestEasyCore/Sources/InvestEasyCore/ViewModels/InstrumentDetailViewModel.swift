import Foundation
import Observation

@MainActor
@Observable
public final class InstrumentDetailViewModel {
    public private(set) var instrument: InstrumentInfo?
    public private(set) var snapshot: MarketSnapshot?
    public private(set) var rtData: [RTData] = []
    public private(set) var isWatched = false
    public private(set) var isLoading = false
    public var errorMessage: String?
    public private(set) var requiresLogin = false

    public init() {}

    public func load(code: String, api: APIClient) async {
        isLoading = true
        errorMessage = nil
        requiresLogin = false
        defer { isLoading = false }
        do {
            instrument = try? await api.instrument(code: code)
            let snapshots = try await api.marketSnapshot(codes: [code])
            snapshot = snapshots.first
            rtData = try await api.rtData(code: code)
            isWatched = try await api.isWatched(code: code)
        } catch {
            handle(error)
        }
    }

    public func reloadQuote(code: String, api: APIClient) async {
        do {
            let snapshots = try await api.marketSnapshot(codes: [code])
            snapshot = snapshots.first
            rtData = try await api.rtData(code: code)
        } catch {
            handle(error)
        }
    }

    public func toggleWatchlist(code: String, api: APIClient) async {
        errorMessage = nil
        requiresLogin = false
        do {
            if isWatched {
                try await api.removeFromWatchlist(code: code)
                isWatched = false
            } else {
                _ = try await api.addToWatchlist(code: code)
                isWatched = true
            }
        } catch {
            handle(error)
        }
    }

    private func handle(_ error: Error) {
        if let apiError = error as? APIError, apiError.isUnauthorized {
            requiresLogin = true
        }
        errorMessage = error.localizedDescription
    }
}
