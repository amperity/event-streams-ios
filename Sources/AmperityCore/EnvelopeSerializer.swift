package struct EnvelopeSerializer: Serializer {
    private let sdkName: String
    private let sdkVersion: String

    public init(sdkName: String = AmperityCore.sdkName,
                sdkVersion: String = AmperityCore.sdkVersion) {
        self.sdkName = sdkName
        self.sdkVersion = sdkVersion
    }

    public func envelope(writeKey: String, events: [Event], sentAtMillis: Int64) -> String {
        CanonicalJSON.write([
            "sentAt": .string(ISO8601.format(millisSinceEpoch: sentAtMillis)),
            "sdk": .object(["name": .string(sdkName), "version": .string(sdkVersion)]),
            "events": .array(events.map(wire)),
        ])
    }

    public func request(endpoint: String, writeKey: String, events: [Event],
                        sentAtMillis: Int64) -> TransportRequest {
        TransportRequest(
            url: "\(CollectEndpoint(endpoint).base)/api/collect/v1/\(writeKey)/events",
            contentType: "application/json",
            body: envelope(writeKey: writeKey, events: events, sentAtMillis: sentAtMillis)
        )
    }

    public func size(of event: Event) -> Int {
        CanonicalJSON.write(wire(event)).utf8.count
    }

    public func sizeOf(_ event: Event) -> Int {
        CanonicalJSON.write(wire(event)).utf8.count
    }

    private func wire(_ event: Event) -> JSONValue {
        var fields: [String: JSONValue] = [
            "type": .string(event.type),
            "eventId": .string(event.eventId),
            "occurredAt": .string(ISO8601.format(millisSinceEpoch: event.occurredAtMillis)),
        ]
        if event.type == "screen" {
            fields["event"] = .string(AmperityCore.screenView)
            if let name = event.name { fields["name"] = .string(name) }
        } else if let name = event.name {
            fields["event"] = .string(name)
        }
        if !event.properties.isEmpty { fields["properties"] = .object(event.properties) }
        if let anonymousId = event.anonymousId { fields["anonymousId"] = .string(anonymousId) }
        var context = event.context
        if let userId = event.userId { context["userId"] = .string(userId) }
        if let traits = event.traits, !traits.isEmpty { context["traits"] = .object(traits) }
        if !context.isEmpty { fields["context"] = .object(context) }
        return .object(fields)
    }
}
