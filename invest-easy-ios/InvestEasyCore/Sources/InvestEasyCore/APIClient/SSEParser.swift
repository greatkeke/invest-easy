import Foundation

public struct SSEEvent: Equatable, Sendable {
    public let event: String?
    public let data: String
    public let id: String?
    public let retry: Int?

    public init(event: String? = nil, data: String, id: String? = nil, retry: Int? = nil) {
        self.event = event
        self.data = data
        self.id = id
        self.retry = retry
    }
}

/// Incremental parser for `text/event-stream` responses.
///
/// Handles `data:` / `event:` / `id:` / `retry:` fields, comment lines (`:`),
/// CRLF line endings and multi-line `data:` payloads (joined with `\n`).
public struct SSEParser: Sendable {
    private var dataLines: [String] = []
    private var eventType: String?
    private var eventID: String?
    private var retry: Int?

    public init() {}

    /// Feeds a single line (without trailing newline). Returns an event when a
    /// blank line terminates the current event.
    public mutating func consume(line rawLine: String) -> SSEEvent? {
        var line = rawLine
        if line.hasSuffix("\r") {
            line.removeLast()
        }

        if line.isEmpty {
            return flush()
        }

        if line.hasPrefix(":") {
            return nil
        }

        let field: String
        let value: String
        if let colon = line.firstIndex(of: ":") {
            field = String(line[..<colon])
            var rawValue = String(line[line.index(after: colon)...])
            if rawValue.hasPrefix(" ") {
                rawValue.removeFirst()
            }
            value = rawValue
        } else {
            field = line
            value = ""
        }

        switch field {
        case "data":
            dataLines.append(value)
        case "event":
            eventType = value
        case "id":
            eventID = value
        case "retry":
            if let parsed = Int(value) {
                retry = parsed
            }
        default:
            break
        }
        return nil
    }

    /// Flushes the current buffered event, if any. Call at end of stream.
    public mutating func finish() -> SSEEvent? {
        flush()
    }

    private mutating func flush() -> SSEEvent? {
        defer {
            dataLines.removeAll(keepingCapacity: true)
            eventType = nil
            eventID = nil
            retry = nil
        }
        guard !dataLines.isEmpty else { return nil }
        return SSEEvent(
            event: eventType,
            data: dataLines.joined(separator: "\n"),
            id: eventID,
            retry: retry
        )
    }

    /// Convenience parser for a complete SSE payload in tests or cached bodies.
    public static func parse(_ text: String) -> [SSEEvent] {
        var parser = SSEParser()
        var events: [SSEEvent] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let event = parser.consume(line: String(line)) {
                events.append(event)
            }
        }
        if let event = parser.finish() {
            events.append(event)
        }
        return events
    }
}
