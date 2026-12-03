#if canImport(Foundation)
import Foundation
#endif

package struct StandardRetryPolicy: RetryPolicy {
    private let ids: IdGenerator
    private let maxAttempts: Int
    private let baseDelayMillis: Int64
    private let maxDelayMillis: Int64

    public init(ids: IdGenerator,
                maxAttempts: Int = StandardRetryPolicy.maxAttemptsDefault,
                baseDelayMillis: Int64 = StandardRetryPolicy.baseDelay,
                maxDelayMillis: Int64 = StandardRetryPolicy.maxDelay) {
        self.ids = ids
        self.maxAttempts = maxAttempts
        self.baseDelayMillis = baseDelayMillis
        self.maxDelayMillis = maxDelayMillis
    }

    public func nextDelayMillis(response: TransportResponse, attempt: Int) -> Int64? {
        guard isRetryable(response) else { return nil }

        if let status = response.status, Self.coolDownStatuses.contains(status) {
            if let after = response.retryAfterSeconds {
                return min(max(after * 1_000, 0), maxDelayMillis)
            }
            return Self.coolDownMillis
        }

        if response.status != nil && attempt >= maxAttempts { return nil }

        if let after = response.retryAfterSeconds {
            return min(max(after * 1_000, 0), maxDelayMillis)
        }

        let steps = min(max(attempt - 1, 0), Self.maxSteps)
        var ceiling = Double(baseDelayMillis)
        for _ in 0..<steps { ceiling *= Self.growthFactor }
        let capped = min(Int64(ceiling), maxDelayMillis)
        let jitterPermille = Self.jitterLowPermille + ids.randomLong(bound: Self.jitterSpanPermille + 1)
        return max(capped * jitterPermille / 1_000, Self.minDelayMillis)
    }

    private func isRetryable(_ response: TransportResponse) -> Bool {
        guard let status = response.status else { return true }
        return status == 408 || status == 429 || (500...599).contains(status)
            || Self.coolDownStatuses.contains(status)
    }

    public static let maxAttemptsDefault = 35
    public static let baseDelay: Int64 = 1_000

    public static let maxDelay: Int64 = 540_000

    static let growthFactor = 1.5
    static let maxSteps = 40
    static let jitterLowPermille: Int64 = 800
    static let jitterSpanPermille: Int64 = 400
    static let minDelayMillis: Int64 = 100
    static let coolDownStatuses: Set<Int> = [401]
    static let coolDownMillis: Int64 = 300_000
}

internal enum PermanentFailures {

    static let blocked = 403

    static let unknownWriteKey = 404

    static func shouldStopSending(_ status: Int?) -> Bool {
        status == unknownWriteKey || status == blocked
    }
}
