import Foundation

public enum APIBaseURL {
    /// Default server origin used when no user override has been saved.
    public static let defaultString = "http://localhost:8000"

    /// Normalizes user input into a server origin URL.
    ///
    /// - Trims whitespace.
    /// - Adds `http://` when the scheme is missing (useful for LAN sandbox hosts).
    /// - Strips trailing slashes.
    /// - Strips a trailing `/api` because `APIClient` always appends `/api/...`.
    public static func normalize(_ raw: String) -> URL? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if !value.contains("://") {
            value = "http://" + value
        }
        while value.hasSuffix("/") {
            value.removeLast()
        }
        if value.lowercased().hasSuffix("/api") {
            value = String(value.dropLast(4))
        }
        while value.hasSuffix("/") {
            value.removeLast()
        }
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }
}
