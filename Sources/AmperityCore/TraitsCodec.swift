enum TraitsCodec {

    static func encode(_ traits: [String: JSONValue]) -> String {
        CanonicalJSON.write(traits)
    }

    static func decode(_ text: String) -> [String: JSONValue]? {
        var parser = Parser(text)
        guard let value = parser.value(), parser.atEnd,
              case .object(let fields) = value else { return nil }
        return fields
    }

    private struct Parser {
        private let scalars: [Character]
        private var i = 0

        init(_ text: String) { scalars = Array(text) }

        var atEnd: Bool {
            var j = i
            while j < scalars.count, scalars[j].isWhitespace { j += 1 }
            return j >= scalars.count
        }

        mutating func value() -> JSONValue? {
            skipWhitespace()
            guard i < scalars.count else { return nil }
            switch scalars[i] {
            case "{": return object()
            case "[": return array()
            case "\"": return string().map(JSONValue.string)
            case "t": return literal("true").map { _ in .bool(true) }
            case "f": return literal("false").map { _ in .bool(false) }
            case "n": return literal("null").map { _ in .null }
            default: return number()
            }
        }

        private mutating func object() -> JSONValue? {
            i += 1
            var fields: [String: JSONValue] = [:]
            skipWhitespace()
            if i < scalars.count, scalars[i] == "}" { i += 1; return .object(fields) }
            while true {
                skipWhitespace()
                guard let key = string() else { return nil }
                skipWhitespace()
                guard i < scalars.count, scalars[i] == ":" else { return nil }
                i += 1
                guard let v = value() else { return nil }
                fields[key] = v
                skipWhitespace()
                guard i < scalars.count else { return nil }
                if scalars[i] == "," { i += 1; continue }
                if scalars[i] == "}" { i += 1; return .object(fields) }
                return nil
            }
        }

        private mutating func array() -> JSONValue? {
            i += 1
            var items: [JSONValue] = []
            skipWhitespace()
            if i < scalars.count, scalars[i] == "]" { i += 1; return .array(items) }
            while true {
                guard let v = value() else { return nil }
                items.append(v)
                skipWhitespace()
                guard i < scalars.count else { return nil }
                if scalars[i] == "," { i += 1; continue }
                if scalars[i] == "]" { i += 1; return .array(items) }
                return nil
            }
        }

        private mutating func string() -> String? {
            guard i < scalars.count, scalars[i] == "\"" else { return nil }
            i += 1
            var out = ""
            while i < scalars.count {
                let ch = scalars[i]
                if ch == "\"" { i += 1; return out }
                if ch == "\\" {
                    i += 1
                    guard i < scalars.count else { return nil }
                    switch scalars[i] {
                    case "n": out.append("\n")
                    case "r": out.append("\r")
                    case "t": out.append("\t")
                    case "b": out.append("\u{08}")
                    case "u":
                        guard i + 4 < scalars.count,
                              let code = UInt32(String(scalars[(i + 1)...(i + 4)]), radix: 16),
                              let scalar = Unicode.Scalar(code) else { return nil }
                        out.append(Character(scalar))
                        i += 4
                    default: out.append(scalars[i])
                    }
                    i += 1
                } else {
                    out.append(ch)
                    i += 1
                }
            }
            return nil
        }

        private mutating func number() -> JSONValue? {
            let start = i
            while i < scalars.count,
                  scalars[i].isNumber || "+-.eE".contains(scalars[i]) { i += 1 }
            guard start < i else { return nil }
            let text = String(scalars[start..<i])
            if let whole = Int64(text) { return .int(whole) }
            return Double(text).map(JSONValue.double)
        }

        private mutating func literal(_ word: String) -> String? {
            let chars = Array(word)
            guard i + chars.count <= scalars.count,
                  Array(scalars[i..<(i + chars.count)]) == chars else { return nil }
            i += chars.count
            return word
        }

        private mutating func skipWhitespace() {
            while i < scalars.count, scalars[i].isWhitespace { i += 1 }
        }
    }
}
