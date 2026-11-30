import Foundation
import Testing
@testable import EVCSCore

@Suite struct HTTPRequestParserTests {
    func req(_ s: String) -> Data { Data(s.utf8) }

    @Test func incompleteHeaders() {
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nHost: x\r\n")) == .incomplete)
        #expect(HTTPRequestParser.parse(Data()) == .incomplete)
    }

    @Test func incompleteBody() {
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nContent-Length: 10\r\n\r\n{\"a\":")) == .incomplete)
    }

    @Test func completePost() {
        let body = #"{"session_id":"s1"}"#
        let r = HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nHost: 127.0.0.1:47823\r\ncontent-length: \(body.utf8.count)\r\n\r\n\(body)"))
        #expect(r == .request(method: "POST", path: "/event", body: Data(body.utf8)))
    }

    @Test func missingContentLengthIsEmptyBody() {
        #expect(HTTPRequestParser.parse(req("GET / HTTP/1.1\r\nHost: x\r\n\r\n")) == .request(method: "GET", path: "/", body: Data()))
    }

    @Test func garbageIsInvalid() {
        #expect(HTTPRequestParser.parse(req("hello there\r\n\r\n")) == .invalid)
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nContent-Length: abc\r\n\r\n")) == .invalid)
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nContent-Length: -5\r\n\r\n")) == .invalid)
    }

    @Test func overLimitIsTooLarge() {
        let n = HTTPRequestParser.maxBody + 1
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nContent-Length: \(n)\r\n\r\n")) == .tooLarge)
        #expect(HTTPRequestParser.maxBody == 16 * 1024 * 1024)
    }

    @Test func exactlyAtLimitIsStillIncomplete() {
        let n = HTTPRequestParser.maxBody
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nContent-Length: \(n)\r\n\r\n")) == .incomplete)
    }

    @Test func endlessHeadersAreTooLarge() {
        let junk = String(repeating: "X-Pad: aaaaaaaaaaaaaaaa\r\n", count: 5000)
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\n" + junk)) == .tooLarge)
    }

    @Test func expectContinueAsksForBody() {
        let head = "POST /event HTTP/1.1\r\nContent-Length: 2000000\r\nExpect: 100-continue\r\n\r\n"
        #expect(HTTPRequestParser.parse(req(head)) == .needsContinue)
        #expect(HTTPRequestParser.parse(req(head + "partial")) == .needsContinue)
    }

    @Test func expectContinueCompleteBodyIsRequest() {
        let head = "POST /event HTTP/1.1\r\nContent-Length: 2\r\nexpect: 100-Continue\r\n\r\n"
        #expect(HTTPRequestParser.parse(req(head + "{}")) == .request(method: "POST", path: "/event", body: Data("{}".utf8)))
    }

    @Test func expectContinueOverLimitIsTooLarge() {
        let n = HTTPRequestParser.maxBody + 1
        #expect(HTTPRequestParser.parse(req("POST /event HTTP/1.1\r\nContent-Length: \(n)\r\nExpect: 100-continue\r\n\r\n")) == .tooLarge)
    }
}
