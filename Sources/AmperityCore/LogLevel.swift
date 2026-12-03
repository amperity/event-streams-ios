package enum LogLevel: Int, Sendable, Comparable {
    case none = 0

    case error = 1

    case warn = 2

    case debug = 3

    public func admits(_ level: LogLevel) -> Bool { rawValue >= level.rawValue }

    public static func < (a: LogLevel, b: LogLevel) -> Bool { a.rawValue < b.rawValue }
}

public struct DebugState: Sendable, Equatable {
    public let sdkName: String
    public let sdkVersion: String
    public let writeKey: String
    public let endpoint: String
    public let loadState: LoadState

    public let queueDepth: Int

    public let droppedCount: Int?

    public let lastFailure: DeliveryFailure?

    public let consent: ConsentState?

    public let consentConfigured: Bool
}
