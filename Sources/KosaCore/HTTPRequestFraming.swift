import Foundation

public enum HTTPRequestFramingError: Error, Equatable, Sendable {
    case malformed
    case tooLarge
}

/// Minimal framing for the local HTTP server. Chunked transfer is deliberately
/// rejected; a request may contain one decimal Content-Length or none.
public enum HTTPRequestFraming {
    public static func bodyLength(header: String, maximumBodyBytes: Int = 65_536) throws -> Int {
        var length: Int?
        for line in header.components(separatedBy: "\r\n").dropFirst() {
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex else { throw HTTPRequestFramingError.malformed }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if name == "transfer-encoding" { throw HTTPRequestFramingError.malformed }
            guard name == "content-length" else { continue }
            guard length == nil, !value.isEmpty,
                  value.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
                  let parsed = Int(value) else { throw HTTPRequestFramingError.malformed }
            guard parsed <= maximumBodyBytes else { throw HTTPRequestFramingError.tooLarge }
            length = parsed
        }
        return length ?? 0
    }
}
