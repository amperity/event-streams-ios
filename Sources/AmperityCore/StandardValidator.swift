package struct StandardValidator: Validator {
    private let serializer: Serializer
    private let warn: @Sendable (String) -> Void

    public init(serializer: Serializer, warn: @escaping @Sendable (String) -> Void = { _ in }) {
        self.serializer = serializer
        self.warn = warn
    }

    public func reject(_ event: Event, settings: Settings) -> DeliveryFailure? {
        if let problem = nameProblem(event) {
            warn("Rejected event: \(problem)")
            return DeliveryFailure(reason: DeliveryFailure.invalid)
        }

        if isBlank(event.anonymousId) && isBlank(event.userId) {
            warn("Rejected event: no identity — neither anonymousId nor userId is set")
            return DeliveryFailure(reason: DeliveryFailure.invalid)
        }

        if let problem = unrepresentableValue(event) {
            warn("Rejected event: \(problem)")
            return DeliveryFailure(reason: DeliveryFailure.invalid)
        }

        if serializer.sizeOf(event) > settings.maxEventBytes {
            warn("Rejected event '\(event.name ?? event.type)': over the "
                + "\(settings.maxEventBytes)-byte limit. Not truncated — send fewer properties.")
            return DeliveryFailure(reason: DeliveryFailure.oversized)
        }

        for leaked in leakedInternalIds(event) {
            warn("Property '\(leaked)' looks like an Amperity-internal identifier. "
                + "It is sent as an ordinary property; it will not resolve identity.")
        }

        return nil
    }

    private func isBlank(_ s: String?) -> Bool {
        guard let s else { return true }
        return s.allSatisfy(\.isWhitespace)
    }

    private func nameProblem(_ event: Event) -> String? {
        if isBlank(event.type) { return "event type is blank" }
        if Self.namedTypes.contains(event.type), isBlank(event.name) {
            return "a '\(event.type)' event needs a name"
        }
        if let name = event.name, name != trimmed(name) {
            return "event name '\(name)' has leading or trailing whitespace"
        }
        return nil
    }

    private func trimmed(_ s: String) -> String {
        var chars = Array(s)
        while let f = chars.first, f.isWhitespace { chars.removeFirst() }
        while let l = chars.last, l.isWhitespace { chars.removeLast() }
        return String(chars)
    }

    private func unrepresentableValue(_ event: Event) -> String? {
        for (label, map) in [("property", event.properties), ("trait", event.traits ?? [:])] {
            for key in map.keys.sorted() {
                if let found = describe(map[key]!, path: key) { return "\(label) \(found)" }
            }
        }
        return nil
    }

    private func describe(_ value: JSONValue, path: String) -> String? {
        switch value {
        case .null, .string, .bool, .int:
            return nil
        case .double(let d):
            return d.isFinite ? nil
                : "'\(path)' is \(d), which JSON cannot represent — "
                    + "the SDK will not send it and will not substitute a value"
        case .array(let items):
            for (i, item) in items.enumerated() {
                if let found = describe(item, path: "\(path)[\(i)]") { return found }
            }
            return nil
        case .object(let fields):
            for key in fields.keys.sorted() {
                if let found = describe(fields[key]!, path: "\(path).\(key)") { return found }
            }
            return nil
        }
    }

    private func leakedInternalIds(_ event: Event) -> [String] {
        let keys = Set(event.properties.keys).union(event.traits?.keys ?? [:].keys)
        return keys.filter { Self.internalIds.contains($0.lowercased()) }.sorted()
    }

    public static let namedTypes: Set<String> = ["track", "screen"]

    public static let internalIds: Set<String> = ["amperity_id", "amperityid"]
}
