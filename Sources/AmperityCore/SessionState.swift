actor SessionState {
    private let ids: IdGenerator
    private let clock: Clock
    private let identity: IdentityStore

    init(ids: IdGenerator, clock: Clock, identity: IdentityStore) {
        self.ids = ids
        self.clock = clock
        self.identity = identity
    }

    func anonymousId() -> String { identity.anonymousId() }

    func sessionId() -> Int64 { identity.sessionId(extend: foreground) }

    private var foreground = true

    func setForeground(_ value: Bool) { foreground = value }

    private var currentScreenViewId: String?

    func beginScreen() { currentScreenViewId = ids.newId() }
    func screenViewId() -> String? { currentScreenViewId }

    func userId() -> String? { identity.userId() }

    func traits() -> [String: JSONValue]? { identity.traits() }

    func identify(userId: String?, traits: [String: JSONValue]?) {
        identity.identify(userId: userId, traits: traits)
    }

    func reset() { identity.reset() }

    func newEventId() -> String { ids.newId() }

    func nowMillis() -> Int64 { clock.nowMillis() }
}
