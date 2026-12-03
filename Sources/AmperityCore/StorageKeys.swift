package enum StorageKeys {
    public static let prefix = "amperity"

    public static func visitor(_ name: String) -> String { "\(prefix)_\(name)" }

    public static func keyScoped(writeKey: String, name: String) -> String {
        "\(prefix)_\(writeKey)_\(name)"
    }

    public static let anonymousId = "anonymous_id"
    public static let session = "session"
    public static let userId = "user_id"
    public static let traits = "traits"
    public static let lastSeen = "last_seen"

    public static let retryState = "retry_state"
    public static let droppedCount = "dropped_count"
    public static let lastAppVersion = "last_app_version"

    public static let purgeableKeyScoped = [retryState, droppedCount, lastAppVersion]
}
