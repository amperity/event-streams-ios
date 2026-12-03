package protocol EventStream: Sendable {
    func append(_ record: String)

    func readAll() -> [String]

    func removeFirst(_ count: Int)

    func remove(_ records: Set<String>)

    func clear()

    var size: Int { get }
}

package enum EventCodec {

    public static func encode(_ event: Event) -> String {
        var fields: [String: JSONValue] = [:]
        fields["type"] = .string(event.type)
        if let name = event.name { fields["name"] = .string(name) }
        fields["properties"] = .object(event.properties)
        fields["eventId"] = .string(event.eventId)
        fields["occurredAtMillis"] = .int(event.occurredAtMillis)
        if let anonymousId = event.anonymousId { fields["anonymousId"] = .string(anonymousId) }
        if let userId = event.userId { fields["userId"] = .string(userId) }
        if let traits = event.traits { fields["traits"] = .object(traits) }
        fields["context"] = .object(event.context)
        return CanonicalJSON.write(.object(fields))
    }

    public static func decode(_ record: String) -> Event? {
        guard let map = TraitsCodec.decode(record),
              case .string(let type)? = map["type"],
              case .string(let eventId)? = map["eventId"],
              case .int(let occurredAt)? = map["occurredAtMillis"]
        else { return nil }

        var name: String?
        if case .string(let value)? = map["name"] { name = value }
        var anonymousId: String?
        if case .string(let value)? = map["anonymousId"] { anonymousId = value }
        var userId: String?
        if case .string(let value)? = map["userId"] { userId = value }
        var traits: [String: JSONValue]?
        if case .object(let value)? = map["traits"] { traits = value }
        var properties: [String: JSONValue] = [:]
        if case .object(let value)? = map["properties"] { properties = value }
        var context: [String: JSONValue] = [:]
        if case .object(let value)? = map["context"] { context = value }

        return Event(
            type: type, name: name, properties: properties,
            eventId: eventId, occurredAtMillis: occurredAt,
            anonymousId: anonymousId, userId: userId, traits: traits,
            context: context
        )
    }

    public static func occurredAtOf(_ record: String) -> Int64? {
        scalar(after: "\"occurredAtMillis\":", in: record).flatMap(Int64.init)
    }

    public static func eventIdOf(_ record: String) -> String? {
        guard let start = range(after: "\"eventId\":\"", in: record) else { return nil }
        guard let end = record[start...].firstIndex(of: "\"") else { return nil }
        return String(record[start..<end])
    }

    private static func range(after marker: String, in record: String) -> String.Index? {
        guard let r = record.range(of: marker) else { return nil }
        return r.upperBound
    }

    private static func scalar(after marker: String, in record: String) -> String? {
        guard let start = range(after: marker, in: record) else { return nil }
        var end = start
        while end < record.endIndex, record[end] == "-" || record[end].isNumber {
            end = record.index(after: end)
        }
        return start == end ? nil : String(record[start..<end])
    }
}

private extension String {
    func range(of needle: String) -> Range<String.Index>? {
        guard !needle.isEmpty, count >= needle.count else { return nil }
        var start = startIndex
        while start < endIndex {
            if self[start...].hasPrefix(needle) {
                return start..<index(start, offsetBy: needle.count)
            }
            start = index(after: start)
        }
        return nil
    }
}
