package protocol Platform: Sendable {
    var storage: Storage { get }
    var transport: Transport { get }
    var clock: Clock { get }
    var ids: IdGenerator { get }
    var context: ContextProvider { get }
    var lifecycle: LifecycleSignals { get }

    var reachability: Reachability { get }
}

extension Platform {
    package var reachability: Reachability { UnknownReachability() }
}

package protocol Reachability: Sendable {
    func isOnline() -> Bool?

    func onChange(_ listener: @escaping @Sendable (Bool) -> Void) -> @Sendable () -> Void
}

package struct UnknownReachability: Reachability {
    public init() {}
    public func isOnline() -> Bool? { nil }
    public func onChange(_ listener: @escaping @Sendable (Bool) -> Void) -> @Sendable () -> Void { {} }
}

package protocol Clock: Sendable {
    func nowMillis() -> Int64
}

package protocol IdGenerator: Sendable {
    func newId() -> String
    func randomLong(bound: Int64) -> Int64
}

package protocol Storage: Sendable {
    var visitorScope: StorageScope { get }

    func keyScope(_ writeKey: String) -> StorageScope

    func eventStream(_ writeKey: String) -> EventStream
}

package protocol StorageScope: AnyObject, Sendable {
    func getString(_ key: String) -> String?
    func putString(_ key: String, value: String)
    func remove(_ key: String)
}

package struct TransportResponse: Sendable, Equatable {
    public let status: Int?
    public let retryAfterSeconds: Int64?

    public init(status: Int?, retryAfterSeconds: Int64? = nil) {
        self.status = status
        self.retryAfterSeconds = retryAfterSeconds
    }
}

package struct TransportRequest: Sendable, Equatable {
    public let url: String
    public let contentType: String
    public let body: String
    public let method: String

    public init(url: String, contentType: String, body: String, method: String = "POST") {
        self.url = url
        self.contentType = contentType
        self.body = body
        self.method = method
    }
}

package protocol Transport: Sendable {
    func send(_ request: TransportRequest) async -> TransportResponse
}

package protocol ContextProvider: Sendable {
    func collect() -> [String: JSONValue]
}

package protocol LifecycleSignals: Sendable {
    func onForeground(_ listener: @escaping @Sendable () async -> Void)
    func onBackground(_ listener: @escaping @Sendable () async -> Void)
}
