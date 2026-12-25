import Foundation
import Testing
@testable import InvestEasyCore

@Suite("Report stream parser")
struct ReportStreamParserTests {
    @Test func fullReportSequence() throws {
        var parser = ReportStreamParser()

        #expect(parser.consume(eventData: "thinking...") == [.verbose("thinking...")])
        #expect(
            parser.consume(eventData: "[工具调用] QueryStockSpotData with {'code': 'HK.00700'}")
                == [.toolCall("[工具调用] QueryStockSpotData with {'code': 'HK.00700'}")]
        )
        #expect(parser.consume(eventData: "[[Final Answer Start]]") == [.finalAnswerStart])
        #expect(parser.consume(eventData: "Hello ") == [.finalAnswerDelta("Hello ")])
        #expect(parser.consume(eventData: "world") == [.finalAnswerDelta("world")])
        #expect(parser.consume(eventData: "[[Final Answer End]]") == [.finalAnswerEnd("Hello world")])
        #expect(parser.consume(eventData: "[[final output start]]") == [])
        #expect(
            parser.consume(eventData: #"{"watch": true, "advantage": "Moat", "risk": "Valuation", "current_price": 350.0, "price_range": [300, 330], "max_price": 280}"#)
                == []
        )
        let events = parser.consume(eventData: "[[final output end]]")
        #expect(events.count == 1)
        guard case .summary(let summary) = try #require(events.first) else {
            Issue.record("Expected summary event")
            return
        }
        #expect(summary.watch)
        #expect(summary.advantage == "Moat")
        #expect(summary.currentPrice == 350.0)
        #expect(summary.priceRange == [300, 330])
        #expect(summary.maxPrice == 280)

        #expect(parser.finalAnswer == "Hello world")
        #expect(parser.summary == summary)
        #expect(parser.verboseText.contains("thinking..."))
        #expect(parser.verboseText.contains("[工具调用]"))
    }

    @Test func markersAllowSurroundingWhitespace() {
        var parser = ReportStreamParser()
        #expect(parser.consume(eventData: "  [[Final Answer Start]]\n") == [.finalAnswerStart])
        #expect(parser.consume(eventData: "content") == [.finalAnswerDelta("content")])
        #expect(parser.consume(eventData: "\n[[Final Answer End]]  ") == [.finalAnswerEnd("content")])
    }

    @Test func summaryJSONSplitAcrossEvents() throws {
        var parser = ReportStreamParser()
        #expect(parser.consume(eventData: "[[final output start]]") == [])
        #expect(parser.consume(eventData: #"{"watch": false, "advantage": "", "risk": "报告生成失败: timeout", "#) == [])
        #expect(parser.consume(eventData: #""current_price": null, "price_range": [], "max_price": null}"#) == [])
        let events = parser.consume(eventData: "[[final output end]]")
        guard case .summary(let summary) = try #require(events.first) else {
            Issue.record("Expected summary event")
            return
        }
        #expect(!summary.watch)
        #expect(summary.currentPrice == nil)
        #expect(summary.maxPrice == nil)
        #expect(summary.risk == "报告生成失败: timeout")
    }

    @Test func invalidSummaryJSONEmitsDecodingError() throws {
        var parser = ReportStreamParser()
        _ = parser.consume(eventData: "[[final output start]]")
        _ = parser.consume(eventData: "not-json")
        let events = parser.consume(eventData: "[[final output end]]")
        #expect(events.count == 1)
        guard case .summaryDecodingError = try #require(events.first) else {
            Issue.record("Expected summaryDecodingError")
            return
        }
        #expect(parser.summary == nil)
    }

    @Test func finishFlushesPendingSummary() throws {
        var parser = ReportStreamParser()
        _ = parser.consume(eventData: "[[final output start]]")
        _ = parser.consume(eventData: #"{"watch": true, "advantage": "a", "risk": "r", "current_price": 1, "price_range": [1, 2], "max_price": 0.5}"#)
        let events = parser.finish()
        #expect(events.count == 1)
        guard case .summary(let summary) = try #require(events.first) else {
            Issue.record("Expected summary")
            return
        }
        #expect(summary.currentPrice == 1)
    }

    @Test func verboseTextAccumulatesChunks() {
        var parser = ReportStreamParser()
        _ = parser.consume(eventData: "a")
        _ = parser.consume(eventData: "b")
        _ = parser.consume(eventData: "\n\n")
        #expect(parser.verboseText == "ab\n\n")
        #expect(parser.finalAnswer == "")
    }
}
