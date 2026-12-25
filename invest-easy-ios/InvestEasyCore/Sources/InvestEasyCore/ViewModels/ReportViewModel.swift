import Foundation
import Observation

@MainActor
@Observable
public final class ReportViewModel {
    public private(set) var isStreaming = false
    public private(set) var verboseText = ""
    public private(set) var finalAnswer = ""
    public private(set) var summary: ReportSummary?
    public private(set) var toolCalls: [String] = []
    public var errorMessage: String?
    public private(set) var requiresLogin = false

    public init() {}

    public func generate(code: String, streamer: any ReportStreaming) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请输入报告代码"
            return
        }
        isStreaming = true
        errorMessage = nil
        requiresLogin = false
        verboseText = ""
        finalAnswer = ""
        summary = nil
        toolCalls = []
        defer { isStreaming = false }

        do {
            for try await event in streamer.streamReport(reportCode: trimmed) {
                switch event {
                case .verbose(let text):
                    verboseText += text
                case .toolCall(let text):
                    toolCalls.append(text)
                    verboseText += text
                case .finalAnswerStart:
                    finalAnswer = ""
                case .finalAnswerDelta(let text):
                    finalAnswer += text
                case .finalAnswerEnd(let text):
                    finalAnswer = text
                case .summary(let summary):
                    self.summary = summary
                case .summaryDecodingError(let message):
                    errorMessage = "报告结果解析失败: \(message)"
                }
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
