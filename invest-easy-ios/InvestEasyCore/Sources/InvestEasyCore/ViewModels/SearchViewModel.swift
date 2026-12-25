import Foundation
import Observation

@MainActor
@Observable
public final class SearchViewModel {
    public var query: String = ""
    public private(set) var results: [SearchResult] = []
    public private(set) var recentInstruments: [InstrumentSummary] = []
    public private(set) var watchedCodes: Set<String> = []
    public private(set) var isLoading = false
    public var errorMessage: String?
    public private(set) var requiresLogin = false

    public init() {}

    public func loadRecent(api: APIClient) async {
        errorMessage = nil
        requiresLogin = false
        do {
            recentInstruments = try await api.instrumentsByUser()
        } catch {
            handle(error)
        }
    }

    public func search(api: APIClient) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            return
        }
        isLoading = true
        errorMessage = nil
        requiresLogin = false
        defer { isLoading = false }
        do {
            results = try await api.search(query: trimmed)
        } catch {
            handle(error)
        }
    }

    public func isWatched(code: String, api: APIClient) async -> Bool {
        do {
            let watched = try await api.isWatched(code: code)
            if watched {
                watchedCodes.insert(code)
            } else {
                watchedCodes.remove(code)
            }
            return watched
        } catch {
            handle(error)
            return false
        }
    }

    /// Returns `true` if added, `false` if removed, and `nil` on failure.
    public func toggleWatchlist(code: String, api: APIClient) async -> Bool? {
        errorMessage = nil
        requiresLogin = false
        let currentlyWatched = watchedCodes.contains(code)
        do {
            if currentlyWatched {
                try await api.removeFromWatchlist(code: code)
                watchedCodes.remove(code)
                return false
            } else {
                _ = try await api.addToWatchlist(code: code)
                watchedCodes.insert(code)
                return true
            }
        } catch {
            handle(error)
            return nil
        }
    }

    private func handle(_ error: Error) {
        if let apiError = error as? APIError, apiError.isUnauthorized {
            requiresLogin = true
        }
        errorMessage = error.localizedDescription
    }
}
