package final class StandardConsentGate: ConsentGate, @unchecked Sendable {

    private let configured: Bool
    private var decision: ConsentState?

    public init(configured: Bool) {
        self.configured = configured
    }

    public func state() -> ConsentState? { decision }

    public func update(_ state: ConsentState) {
        decision = state
    }

    public func admits() -> GateDecision {
        if let decision { return decision.granted ? .pass : .drop }
        return configured ? .drop : .pass
    }
}

internal final class GatedStorageScope: StorageScope {
    private let delegate: StorageScope
    private let gate: ConsentGate

    init(_ delegate: StorageScope, gate: ConsentGate) {
        self.delegate = delegate
        self.gate = gate
    }

    func getString(_ key: String) -> String? { delegate.getString(key) }

    func putString(_ key: String, value: String) {
        if gate.admits() == .pass { delegate.putString(key, value: value) }
    }

    func remove(_ key: String) { delegate.remove(key) }
}


internal final class GatedEventStream: EventStream {
    private let delegate: EventStream
    private let gate: ConsentGate

    init(_ delegate: EventStream, gate: ConsentGate) {
        self.delegate = delegate
        self.gate = gate
    }

    func append(_ record: String) { if gate.admits() == .pass { delegate.append(record) } }
    func readAll() -> [String] { delegate.readAll() }
    func removeFirst(_ count: Int) { delegate.removeFirst(count) }
    func remove(_ records: Set<String>) { delegate.remove(records) }
    func clear() { delegate.clear() }
    var size: Int { delegate.size }
}
