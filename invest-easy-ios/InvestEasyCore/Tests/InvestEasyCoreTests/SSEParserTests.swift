import Foundation
import Testing
@testable import InvestEasyCore

@Suite("SSE parser")
struct SSEParserTests {
    @Test func singleEvent() {
        var parser = SSEParser()
        #expect(parser.consume(line: "data: hello") == nil)
        let event = parser.consume(line: "")
        #expect(event == SSEEvent(data: "hello"))
        #expect(parser.consume(line: "") == nil)
    }

    @Test func parseConvenienceReturnsAllEvents() {
        let text = "data: first\n\ndata: second\n\n"
        let events = SSEParser.parse(text)
        #expect(events.map(\.data) == ["first", "second"])
    }

    @Test func multiLineDataJoinedWithNewline() {
        let events = SSEParser.parse("data: line1\ndata: line2\ndata:\n\n")
        #expect(events.count == 1)
        #expect(events[0].data == "line1\nline2\n")
    }

    @Test func commentsAndUnknownFieldsIgnored() {
        let events = SSEParser.parse(": keep-alive\nfoo: bar\ndata: value\n\n")
        #expect(events.count == 1)
        #expect(events[0].data == "value")
    }

    @Test func eventIdRetryFields() {
        let events = SSEParser.parse("event: message\nid: 42\nretry: 1500\ndata: payload\n\n")
        #expect(events.count == 1)
        #expect(events[0].event == "message")
        #expect(events[0].id == "42")
        #expect(events[0].retry == 1500)
        #expect(events[0].data == "payload")
    }

    @Test func crlfLineEndings() {
        var parser = SSEParser()
        #expect(parser.consume(line: "data: value\r") == nil)
        let event = parser.consume(line: "\r")
        #expect(event?.data == "value")
    }

    @Test func eventWithoutDataIsNotDispatched() {
        let events = SSEParser.parse("event: ping\n\ndata: real\n\n")
        #expect(events.map(\.data) == ["real"])
        #expect(events.first?.event == nil)
    }

    @Test func finishFlushesUnterminatedEvent() {
        var parser = SSEParser()
        #expect(parser.consume(line: "data: tail") == nil)
        let event = parser.finish()
        #expect(event?.data == "tail")
        #expect(parser.finish() == nil)
    }

    @Test func emptyDataLineProducesEmptyStringEvent() {
        let events = SSEParser.parse("data:\n\n")
        #expect(events.count == 1)
        #expect(events[0].data == "")
    }

    @Test func fieldWithoutColonIsTreatedAsEmptyValue() {
        let events = SSEParser.parse("data\n\n")
        #expect(events.count == 1)
        #expect(events[0].data == "")
    }
}
