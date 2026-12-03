package struct CollectEndpoint: Equatable {
    package let base: String
    package let requestedScheme: String?
    package let scheme: String

    package var schemeReplaced: Bool {
        guard let requested = requestedScheme else { return false }
        return requested.lowercased() != scheme
    }

    package init(_ endpoint: String) {
        let trimmed = Self.trimmingWhitespace(endpoint)
        let (requested, host) = Self.splitScheme(trimmed)
        let useHttp = requested?.lowercased() == "http" && Self.isNumericLoopback(host)
        let chosen = useHttp ? "http" : "https"
        var end = host.endIndex
        while end > host.startIndex, host[host.index(before: end)] == "/" { end = host.index(before: end) }
        self.base = "\(chosen)://\(host[host.startIndex..<end])"
        self.requestedScheme = requested
        self.scheme = chosen
    }

    private static func splitScheme(_ s: String) -> (scheme: String?, rest: Substring) {
        if s.hasPrefix("//") { return (nil, s.dropFirst(2)) }
        guard let colon = s.firstIndex(of: ":") else { return (nil, s[...]) }
        let name = s[s.startIndex..<colon]
        let afterColon = s.index(after: colon)
        guard let first = name.first, first.isASCII, first.isLetter,
              name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "+" || $0 == "." || $0 == "-") }),
              s[afterColon...].hasPrefix("//")
        else { return (nil, s[...]) }
        return (String(name), s[afterColon...].dropFirst(2))
    }

    private static func isNumericLoopback(_ host: Substring) -> Bool {
        var rest = host
        if rest.lowercased().hasPrefix("[::1]") {
            rest = rest.dropFirst(5)
        } else {
            guard rest.hasPrefix("127.") else { return false }
            rest = rest.dropFirst(4)
            for index in 0..<3 {
                let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
                guard !digits.isEmpty else { return false }
                rest = rest.dropFirst(digits.count)
                if index < 2 {
                    guard rest.first == "." else { return false }
                    rest = rest.dropFirst()
                }
            }
        }
        if rest.first == ":" {
            let digits = rest.dropFirst().prefix(while: { $0.isASCII && $0.isNumber })
            guard !digits.isEmpty else { return false }
            rest = rest.dropFirst(1 + digits.count)
        }
        return rest.isEmpty || rest.first == "/"
    }

    private static func trimmingWhitespace(_ s: String) -> String {
        var start = s.startIndex
        var end = s.endIndex
        while start < end, s[start].isWhitespace { start = s.index(after: start) }
        while end > start, s[s.index(before: end)].isWhitespace { end = s.index(before: end) }
        return String(s[start..<end])
    }
}
