import Foundation

public enum ReportStreamEvent: Equatable, Sendable {
    /// Intermediate model output or reasoning text.
    case verbose(String)
    /// A `[工具调用] ...` line emitted by the backend.
    case toolCall(String)
    case finalAnswerStart
    /// Incremental chunk of the final answer.
    case finalAnswerDelta(String)
    /// Emitted with the complete final answer when `[[Final Answer End]]` arrives.
    case finalAnswerEnd(String)
    /// Structured summary decoded between `[[final output start]]` and `[[final output end]]`.
    case summary(ReportSummary)
    /// The final output block could not be decoded.
    case summaryDecodingError(String)
}

/// State machine translating SSE event payloads from
/// `GET /api/reports/generate/{report_code}` into UI-friendly events.
///
/// Marker contract (see `invest-easy-webapi/app/services/report_service.py`):
/// - `[[Final Answer Start]]` / `[[Final Answer End]]` wrap the final markdown answer.
/// - `[[final output start]]` / `[[final output end]]` wrap a JSON `ReportSummary`.
/// - Lines starting with `[工具调用]` are tool-call traces.
public struct ReportStreamParser: Sendable {
    public private(set) var verboseText: String = ""
    public private(set) var finalAnswer: String = ""
    public private(set) var summary: ReportSummary?

    private var inFinalAnswer = false
    private var inFinalOutput = false
    private var finalOutputBuffer = ""

    public init() {}

    public mutating func consume(eventData: String) -> [ReportStreamEvent] {
        let trimmed = eventData.trimmingCharacters(in: .whitespacesAndNewlines)

        switch trimmed {
        case "[[Final Answer Start]]":
            inFinalAnswer = true
            finalAnswer = ""
            return [.finalAnswerStart]
        case "[[Final Answer End]]":
            inFinalAnswer = false
            return [.finalAnswerEnd(finalAnswer)]
        case "[[final output start]]":
            inFinalOutput = true
            finalOutputBuffer = ""
            return []
        case "[[final output end]]":
            inFinalOutput = false
            let payload = finalOutputBuffer
            finalOutputBuffer = ""
            return decodeSummary(payload)
        default:
            break
        }

        if inFinalOutput {
            finalOutputBuffer += eventData
            return []
        }

        if inFinalAnswer {
            finalAnswer += eventData
            return [.finalAnswerDelta(eventData)]
        }

        if trimmed.hasPrefix("[工具调用]") {
            verboseText += eventData
            return [.toolCall(eventData)]
        }

        verboseText += eventData
        return [.verbose(eventData)]
    }

    /// Flushes any buffered final output when the stream ends without an end marker.
    public mutating func finish() -> [ReportStreamEvent] {
        guard inFinalOutput else { return [] }
        inFinalOutput = false
        let payload = finalOutputBuffer
        finalOutputBuffer = ""
        return decodeSummary(payload)
    }

    private mutating func decodeSummary(_ payload: String) -> [ReportStreamEvent] {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return [.summaryDecodingError("empty summary payload")]
        }
        do {
            let decoded = try JSONDecoder().decode(ReportSummary.self, from: Data(trimmed.utf8))
            summary = decoded
            return [.summary(decoded)]
        } catch {
            return [.summaryDecodingError(error.localizedDescription)]
        }
    }
}
