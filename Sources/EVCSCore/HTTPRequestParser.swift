import Foundation

public enum HTTPParseResult: Equatable {
    case incomplete
    /// Headers are in and the client sent `Expect: 100-continue`: answer `100 Continue`, then keep reading.
    case needsContinue
    case request(method: String, path: String, body: Data)
    case invalid
    case tooLarge
}

/// A tiny HTTP/1.1 request reader: enough for curl posting one JSON body.
public enum HTTPRequestParser {
    public static let maxBody = 16 * 1024 * 1024
    public static let maxHeader = 64 * 1024
    private static let headerEnd = Data("\r\n\r\n".utf8)

    public static func parse(_ data: Data) -> HTTPParseResult {
        guard let end = data.range(of: headerEnd) else {
            return data.count > maxHeader ? .tooLarge : .incomplete
        }
        guard end.lowerBound <= maxHeader,
              let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else {
            return end.lowerBound > maxHeader ? .tooLarge : .invalid
        }
        let lines = head.components(separatedBy: "\r\n")
        let parts = lines[0].split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count == 3,
              parts[0].allSatisfy({ $0.isASCII && $0.isUppercase }),
              parts[1].hasPrefix("/"),
              parts[2].hasPrefix("HTTP/") else { return .invalid }

        var length = 0
        var expectsContinue = false
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if name == "expect" { expectsContinue = value.lowercased() == "100-continue"; continue }
            guard name == "content-length" else { continue }
            guard let n = Int(value), n >= 0 else { return .invalid }
            length = n
        }
        if length > maxBody { return .tooLarge }

        let bodyStart = end.upperBound
        guard data.endIndex - bodyStart >= length else { return expectsContinue ? .needsContinue : .incomplete }
        let body = Data(data[bodyStart..<(bodyStart + length)])
        return .request(method: String(parts[0]), path: String(parts[1]), body: body)
    }
}
