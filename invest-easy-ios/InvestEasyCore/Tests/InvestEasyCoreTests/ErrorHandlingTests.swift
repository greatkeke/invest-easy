import Foundation
import Testing
@testable import InvestEasyCore

@Suite("Error handling")
struct ErrorHandlingTests {
    @Test func unauthorizedResponseMapsToUnauthorizedError() async {
        let (client, _, _) = makeClient(stubs: [
            .init(statusCode: 401, json: #"{"detail":"Unauthorized"}"#)
        ])

        do {
            _ = try await client.positions()
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .unauthorized(message: "Unauthorized"))
            #expect(error.isUnauthorized)
            #expect(error.statusCode == 401)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func businessErrorDetailStringIsPreserved() async {
        let (client, _, _) = makeClient(stubs: [
            .init(statusCode: 400, json: #"{"detail":"Insufficient position quantity"}"#)
        ])

        do {
            _ = try await client.tradeOut(request: TradeRequest(accountId: "a", code: "HK.00700", price: 10, quantity: 100))
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .http(statusCode: 400, message: "Insufficient position quantity"))
            #expect(error.errorDescription == "Insufficient position quantity")
            #expect(!error.isUnauthorized)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func validationErrorArrayIsJoined() async {
        let (client, _, _) = makeClient(stubs: [
            .init(statusCode: 422, json: #"{"detail":[{"loc":["body","price"],"msg":"Input should be greater than 0","type":"greater_than"},{"loc":["body","quantity"],"msg":"Field required","type":"missing"}]}"#)
        ])

        do {
            _ = try await client.tradeIn(request: TradeRequest(accountId: "a", code: "HK.00700", price: 0, quantity: 0))
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .http(statusCode: 422, message: "Input should be greater than 0; Field required"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func nonJSONServerErrorFallsBackToStatusCode() async {
        let (client, _, _) = makeClient(stubs: [
            .init(statusCode: 500, data: Data("Internal Server Error".utf8), headers: ["Content-Type": "text/plain"])
        ])

        do {
            _ = try await client.accounts()
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .http(statusCode: 500, message: "HTTP 500"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func decodingFailureMapsToDecodingError() async {
        let (client, _, _) = makeClient(stubs: [
            .init(statusCode: 200, json: #"{"unexpected":true}"#)
        ])

        do {
            _ = try await client.accounts()
            Issue.record("Expected error")
        } catch let error as APIError {
            guard case .decoding = error else {
                Issue.record("Expected decoding error, got \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func transportFailureMapsToTransportError() async {
        let (client, transport, _) = makeClient(stubs: [])
        transport.setSendError(URLError(.notConnectedToInternet))

        do {
            _ = try await client.positions()
            Issue.record("Expected error")
        } catch let error as APIError {
            guard case .transport = error else {
                Issue.record("Expected transport error, got \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func friendlyLoginErrorMessages() {
        #expect(APIError.http(statusCode: 400, message: "LOGIN_BAD_CREDENTIALS").errorDescription == "邮箱或密码不正确")
        #expect(APIError.http(statusCode: 400, message: "REGISTER_USER_ALREADY_EXISTS").errorDescription == "该邮箱已注册")
        #expect(APIError.unauthorized(message: nil).errorDescription == "登录已过期，请重新登录")
    }

    @Test func streamReportParsesSSEAndEmitsEvents() async throws {
        let (client, transport, _) = makeClient(token: "jwt-token")
        let lines = [
            "data: thinking",
            "",
            "data: [[Final Answer Start]]",
            "",
            "data: Hello ",
            "",
            "data: world",
            "",
            "data: [[Final Answer End]]",
            "",
            "data: [[final output start]]",
            "",
            #"data: {"watch": true, "advantage": "Moat", "risk": "Risk", "current_price": 10, "price_range": [8, 9], "max_price": 7}"#,
            "",
            "data: [[final output end]]",
            "",
            ""
        ]
        transport.setStreamHandler { request in
            let response = makeHTTPResponse(url: request.url!, statusCode: 200)
            return (response, lineStream(lines))
        }

        var events: [ReportStreamEvent] = []
        for try await event in client.streamReport(reportCode: "HK.00700") {
            events.append(event)
        }

        #expect(events.first == .verbose("thinking"))
        #expect(events.contains(.finalAnswerStart))
        #expect(events.contains(.finalAnswerDelta("Hello ")))
        #expect(events.contains(.finalAnswerDelta("world")))
        #expect(events.contains(.finalAnswerEnd("Hello world")))
        guard case .summary(let summary) = try #require(events.last) else {
            Issue.record("Expected summary last")
            return
        }
        #expect(summary.watch)
        #expect(summary.currentPrice == 10)

        let request = try #require(transport.requests.first)
        #expect(request.pathWithTrailingSlash == "/api/reports/generate/HK.00700")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer jwt-token")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
    }

    @Test func streamReportUnauthorizedThrowsUnauthorized() async {
        let (client, transport, _) = makeClient()
        transport.setStreamHandler { request in
            let response = makeHTTPResponse(url: request.url!, statusCode: 401)
            return (response, lineStream([#"{"detail":"Not authenticated"}"#]))
        }

        do {
            for try await _ in client.streamReport(reportCode: "HK.00700") {
                Issue.record("Should not emit events")
            }
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .unauthorized(message: "Not authenticated"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func streamReportBusinessErrorThrowsHTTPError() async {
        let (client, transport, _) = makeClient()
        transport.setStreamHandler { request in
            let response = makeHTTPResponse(url: request.url!, statusCode: 400)
            return (response, lineStream([#"{"detail":"Invalid report code"}"#]))
        }

        do {
            for try await _ in client.streamReport(reportCode: "BAD") {
                Issue.record("Should not emit events")
            }
            Issue.record("Expected error")
        } catch let error as APIError {
            #expect(error == .http(statusCode: 400, message: "Invalid report code"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
