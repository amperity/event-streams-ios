package struct StoredIdentity: IdentityStore {
    private let scope: StorageScope
    private let ids: IdGenerator
    private let clock: Clock
    private let sessionTimeoutMillis: Int64

    public init(scope: StorageScope, ids: IdGenerator, clock: Clock,
                sessionTimeoutMillis: Int64 = StoredIdentity.fiveMinutes) {
        self.scope = scope
        self.ids = ids
        self.clock = clock
        self.sessionTimeoutMillis = sessionTimeoutMillis
    }

    public func anonymousId() -> String {
        if let existing = scope.getString(Keys.anonymousId) { return existing }
        let id = ids.newId()
        scope.putString(Keys.anonymousId, value: id)
        return id
    }

    public func setAnonymousId(_ id: String) {
        guard !id.allSatisfy(\.isWhitespace) else { return }
        scope.putString(Keys.anonymousId, value: id)
    }

    public func userId() -> String? { scope.getString(Keys.userId) }

    public func traits() -> [String: JSONValue]? {
        scope.getString(Keys.traits).flatMap(TraitsCodec.decode)
    }

    public func identify(userId: String?, traits: [String: JSONValue]?) {
        if let userId { scope.putString(Keys.userId, value: userId) }
        if let traits { scope.putString(Keys.traits, value: TraitsCodec.encode(traits)) }
    }

    public func reset() {
        scope.remove(Keys.userId)
        scope.remove(Keys.traits)
        scope.remove(Keys.sessionId)
        scope.remove(Keys.lastSeen)
        scope.putString(Keys.anonymousId, value: ids.newId())
    }

    public func sessionId(extend: Bool) -> Int64 {
        let now = clock.nowMillis()
        let lastSeen = scope.getString(Keys.lastSeen).flatMap { Int64($0) }
        let current = scope.getString(Keys.sessionId).flatMap { Int64($0) }

        let session: Int64
        if current == nil || lastSeen == nil {
            session = now
        } else if now - lastSeen! >= sessionTimeoutMillis {
            session = now
        } else {
            session = current!
        }

        if session != current { scope.putString(Keys.sessionId, value: String(session)) }
        if extend { scope.putString(Keys.lastSeen, value: String(now)) }
        return session
    }

    public static let fiveMinutes: Int64 = 5 * 60 * 1000

    private enum Keys {
        static let anonymousId = StorageKeys.visitor(StorageKeys.anonymousId)
        static let userId = StorageKeys.visitor(StorageKeys.userId)
        static let traits = StorageKeys.visitor(StorageKeys.traits)
        static let sessionId = StorageKeys.visitor(StorageKeys.session)
        static let lastSeen = StorageKeys.visitor(StorageKeys.lastSeen)
    }
}
