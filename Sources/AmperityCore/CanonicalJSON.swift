package enum CanonicalJSON {

    public static func write(_ value: JSONValue) -> String {
        var out = ""
        append(value, to: &out)
        return out
    }

    public static func write(_ object: [String: JSONValue]) -> String {
        write(.object(object))
    }

    private static func append(_ value: JSONValue, to out: inout String) {
        switch value {
        case .null:
            out += "null"
        case .bool(let b):
            out += b ? "true" : "false"
        case .int(let i):
            out += String(i)
        case .double(let d):
            appendDouble(d, to: &out)
        case .string(let s):
            appendString(s, to: &out)
        case .array(let items):
            out += "["
            for (i, item) in items.enumerated() {
                if i > 0 { out += "," }
                append(item, to: &out)
            }
            out += "]"
        case .object(let fields):
            out += "{"
            for (i, key) in fields.keys.sorted().enumerated() {
                if i > 0 { out += "," }
                appendString(key, to: &out)
                out += ":"
                append(fields[key]!, to: &out)
            }
            out += "}"
        }
    }

    private static func appendDouble(_ value: Double, to out: inout String) {
        precondition(value.isFinite, "JSON cannot represent \(value)")
        if value == value.rounded(.down) && abs(value) < 1e15 {
            out += String(Int64(value))
        } else {
            out += String(value)
        }
    }

    private static func appendString(_ value: String, to out: inout String) {
        out += "\""
        for ch in value.unicodeScalars {
            switch ch {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            default:
                if ch.value < 0x20 {
                    let hex = "0123456789abcdef"
                    let d = Array(hex)
                    let v = Int(ch.value)
                    out += "\\u00"
                    out.append(d[(v >> 4) & 0xF])
                    out.append(d[v & 0xF])
                } else {
                    out.unicodeScalars.append(ch)
                }
            }
        }
        out += "\""
    }
}
