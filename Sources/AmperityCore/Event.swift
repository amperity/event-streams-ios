public struct Event: Sendable, Equatable {
    public let type: String
    public let name: String?
    public let properties: [String: JSONValue]
    public let eventId: String
    public let occurredAtMillis: Int64
    public let anonymousId: String?
    public let userId: String?
    public let traits: [String: JSONValue]?
    public let context: [String: JSONValue]

    package init(
        type: String,
        name: String? = nil,
        properties: [String: JSONValue] = [:],
        eventId: String,
        occurredAtMillis: Int64,
        anonymousId: String? = nil,
        userId: String? = nil,
        traits: [String: JSONValue]? = nil,
        context: [String: JSONValue] = [:]
    ) {
        self.type = type
        self.name = name
        self.properties = properties
        self.eventId = eventId
        self.occurredAtMillis = occurredAtMillis
        self.anonymousId = anonymousId
        self.userId = userId
        self.traits = traits
        self.context = context
    }
}

public struct DeliveryFailure: Sendable, Equatable {
    public let reason: String
    package init(reason: String) { self.reason = reason }

    public static let consent = "consent"
    public static let invalid = "invalid"
    public static let oversized = "oversized"
    public static let dropped = "dropped"
    public static let permanent = "permanent"
    public static let shutdown = "shutdown"
}

public struct SendResult: Sendable {
    public let event: Event
    private let failure: @Sendable () -> DeliveryFailure?

    internal init(event: Event, failure: @escaping @Sendable () -> DeliveryFailure?) {
        self.event = event
        self.failure = failure
    }

    public func failedDelivery() -> DeliveryFailure? { failure() }
}

public struct ConsentState: Sendable, Equatable {
    public let granted: Bool
    public let details: [String: JSONValue]?
    package init(granted: Bool, details: [String: JSONValue]? = nil) {
        self.granted = granted
        self.details = details
    }
}

package enum SdkEvent: Sendable {
    case tracked(Event)
    case screened(Event)
    case identified(Event)
    case reset
    case consentChanged(ConsentState)
    case deliverySuccess(count: Int)
    case deliveryRetry(reason: String, attempt: Int)
    case deliveryFailed(DeliveryFailure)
    case dropped(count: Int, reason: String)
}
