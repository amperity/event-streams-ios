package struct Settings: Sendable, Equatable {
    public let requestTimeoutMillis: Int64
    public let maxEventBytes: Int

    public let maxEventAgeMillis: Int64

    public let maxQueueBytes: Int64

    public init(
        requestTimeoutMillis: Int64,
        maxEventBytes: Int,
        maxEventAgeMillis: Int64,
        maxQueueBytes: Int64
    ) {
        self.maxEventAgeMillis = maxEventAgeMillis
        self.maxQueueBytes = maxQueueBytes
        self.requestTimeoutMillis = requestTimeoutMillis
        self.maxEventBytes = maxEventBytes
    }

    public static let defaults = Settings(
        requestTimeoutMillis: 30_000,
        maxEventBytes: 64 * 1024,
        maxEventAgeMillis: 7 * 24 * 60 * 60 * 1_000,
        maxQueueBytes: 5 * 1024 * 1024
    )
}

package protocol SettingsSource: Sendable {
    func overrides() -> [String: Int64]
}

package struct SettingsResolver: Sendable {
    private let sources: [SettingsSource]
    private let warn: @Sendable (String) -> Void

    public init(sources: [SettingsSource] = [],
                warn: @escaping @Sendable (String) -> Void = { _ in }) {
        self.sources = sources
        self.warn = warn
    }

    static let removedBatchKeys = ["maxBatchItems", "maxBatchBytes"]

    public func resolve(defaults: Settings = .defaults) -> Settings {
        var merged: [String: Int64] = [:]
        for source in sources {
            merged.merge(source.overrides()) { _, new in new }
        }

        func positive(_ key: String, _ fallback: Int64) -> Int64 {
            guard let candidate = merged[key], candidate > 0 else { return fallback }
            return candidate
        }

        for struck in Self.removedBatchKeys where merged[struck] != nil {
            warn("Setting '\(struck)' no longer exists: the SDK sends one event "
                + "per request, so there is no batch to size. The value is ignored.")
        }

        return Settings(
            requestTimeoutMillis: positive("requestTimeoutMillis", defaults.requestTimeoutMillis),
            maxEventBytes: defaults.maxEventBytes,
            maxEventAgeMillis: positive("maxEventAgeMillis", defaults.maxEventAgeMillis),
            maxQueueBytes: positive("maxQueueBytes", defaults.maxQueueBytes)
        )
    }
}
