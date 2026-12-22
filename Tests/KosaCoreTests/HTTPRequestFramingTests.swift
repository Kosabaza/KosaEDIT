import Testing
import KosaCore

@Suite struct HTTPRequestFramingTests {
    @Test func acceptsAbsentZeroAndDecimalLength() throws {
        #expect(try HTTPRequestFraming.bodyLength(header: "GET / HTTP/1.1\r\nHost: localhost") == 0)
        #expect(try HTTPRequestFraming.bodyLength(header: "POST / HTTP/1.1\r\nContent-Length: 0") == 0)
        #expect(try HTTPRequestFraming.bodyLength(header: "POST / HTTP/1.1\r\ncOnTeNt-LeNgTh:  123  ") == 123)
    }
    @Test(arguments: ["", " ", "-1", "+1", "12a", "1.0", "999999999999999999999999999999"])
    func rejectsMalformedLengths(_ value: String) {
        #expect(throws: HTTPRequestFramingError.malformed) {
            try HTTPRequestFraming.bodyLength(header: "POST / HTTP/1.1\r\nContent-Length:\(value)")
        }
    }
    @Test func rejectsDuplicatesAndChunkedRequests() {
        #expect(throws: HTTPRequestFramingError.malformed) {
            try HTTPRequestFraming.bodyLength(header: "POST / HTTP/1.1\r\nContent-Length: 1\r\nContent-Length: 1")
        }
        #expect(throws: HTTPRequestFramingError.malformed) {
            try HTTPRequestFraming.bodyLength(header: "POST / HTTP/1.1\r\nTransfer-Encoding: chunked")
        }
    }
    @Test func enforcesByteBudgetBeforeReceivingBody() {
        #expect(throws: HTTPRequestFramingError.tooLarge) {
            try HTTPRequestFraming.bodyLength(header: "POST / HTTP/1.1\r\nContent-Length: 51", maximumBodyBytes: 50)
        }
    }
}
