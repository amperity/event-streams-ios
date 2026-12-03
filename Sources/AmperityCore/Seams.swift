
package protocol EventQueue: Sendable {
    func enqueue(_ event: Event)

    func peekBatch(settings: Settings) -> [Event]

    func acknowledge(eventIds: [String])

    func depth() -> Int

    func takeDroppedCount() -> Int
}

package protocol Serializer: Sendable {
    func sizeOf(_ event: Event) -> Int

    func envelope(writeKey: String, events: [Event], sentAtMillis: Int64) -> String

    func request(endpoint: String, writeKey: String, events: [Event], sentAtMillis: Int64) -> TransportRequest

    func size(of event: Event) -> Int
}

package protocol RetryPolicy: Sendable {
    func nextDelayMillis(response: TransportResponse, attempt: Int) -> Int64?
}

package protocol FlushPolicy: Sendable {
    func shouldFlush(queueDepth: Int, nowMillis: Int64) -> Bool
    func onFlushed(nowMillis: Int64)
}

package protocol ConsentGate: Sendable {
    func state() -> ConsentState?
    func update(_ state: ConsentState)
    func admits() -> GateDecision
}

package enum GateDecision: Sendable { case pass, hold, drop }

package protocol IdentityStore: Sendable {
    func anonymousId() -> String
    func setAnonymousId(_ id: String)
    func userId() -> String?
    func traits() -> [String: JSONValue]?
    func identify(userId: String?, traits: [String: JSONValue]?)
    func reset()

    func sessionId(extend: Bool) -> Int64
}

package protocol ContextAssembler: Sendable {
    func assemble(consent: ConsentState?) -> [String: JSONValue]
}

package protocol Validator: Sendable {
    func reject(_ event: Event, settings: Settings) -> DeliveryFailure?
}

public enum LoadState: Sendable { case created, loading, ready, failed }

package protocol Stage: Sendable {
    var order: StageOrder { get }
    func process(_ event: Event) -> Event?
}

package enum StageOrder: Sendable { case before, enrich, validate, queue, after }
