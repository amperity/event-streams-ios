actor Deliverer {

    private final class Delivery {
        var failures = 0
        var answered = 0
        var notBefore: Int64 = 0
        var lastHadNoAnswer = false
    }

    private let queue: EventQueue
    private let transport: Transport
    private let serializer: Serializer
    private let retry: RetryPolicy
    private let clock: Clock
    private let settings: Settings
    private let configuration: AmperityConfiguration
    private let warn: @Sendable (String) -> Void
    private let reachability: Reachability
    private let failures: LastFailure?
    private let mayDeliver: @Sendable () -> Bool
    private let offlinePollMillis: Int64

    private var deliveries: [String: Delivery] = [:]
    private var inFlight: Set<String> = []
    private var retryTimer: Task<Void, Never>?
    private var foreground = true
    private var closed = false

    private var stopped = false

    private var holdUntilMillis: Int64 = 0

    private var wasOffline = false
    private var skippedWhileOffline = false
    private var reachabilityCancel: (@Sendable () -> Void)?

    private var awaiting: Set<String> = []
    private var outcomes: [String: DeliveryFailure?] = [:]

    init(queue: EventQueue, transport: Transport, serializer: Serializer,
         retry: RetryPolicy, clock: Clock, settings: Settings,
         configuration: AmperityConfiguration,
         reachability: Reachability = UnknownReachability(),
         failures: LastFailure? = nil,
         mayDeliver: @escaping @Sendable () -> Bool = { true },
         offlinePollMillis: Int64 = Deliverer.offlinePoll,
         warn: @escaping @Sendable (String) -> Void = { _ in }) {
        self.queue = queue
        self.transport = transport
        self.serializer = serializer
        self.retry = retry
        self.clock = clock
        self.settings = settings
        self.configuration = configuration
        self.reachability = reachability
        self.failures = failures
        self.mayDeliver = mayDeliver
        self.offlinePollMillis = offlinePollMillis
        self.warn = warn
    }

    var isClosed: Bool { closed }

    var isStopped: Bool { stopped }

    var isForeground: Bool { foreground }

    var hasPendingTimer: Bool { retryTimer != nil }

    var isListeningForNetwork: Bool { reachabilityCancel != nil }

    @discardableResult
    func drain(refill: Bool = true, force: Bool = false, awaiting id: String? = nil) async -> DeliveryFailure? {
        if let id { awaiting.insert(id) }
        defer { if let id { awaiting.remove(id) } }

        guard !closed, mayDeliver() else { return nil }
        ensureReachabilitySubscription()
        await pass(refill: refill, force: force)
        rearmTimer()
        if let id, let outcome = outcomes.removeValue(forKey: id) { return outcome }
        return nil
    }

    private func pass(refill: Bool, force: Bool) async {
        var sent = 0
        var triedThisCall: Set<String> = []

        while sent < Self.maxSendsPerCall {
            if closed || stopped { break }

            if isOffline() {
                wasOffline = true
                if !force {
                    skippedWhileOffline = queue.depth() > 0
                    break
                }
            } else {
                skippedWhileOffline = false
                if wasOffline { backOnline() }
            }

            let now = clock.nowMillis()
            if now < holdUntilMillis { break }
            let room = Self.maxInFlight - inFlight.count
            if room <= 0 { break }

            let wave = due(now: now, limit: room, tried: triedThisCall)
            if wave.isEmpty { break }

            let settledBefore = queue.depth()
            for event in wave {
                inFlight.insert(event.eventId)
                triedThisCall.insert(event.eventId)
            }

            await withTaskGroup(of: Void.self) { group in
                for event in wave {
                    group.addTask { [weak self] in await self?.sendOne(event, now: now) }
                }
            }

            sent += wave.count

            if stopped { break }

            if !refill { break }

            if queue.depth() == settledBefore { break }
        }

        if sent >= Self.maxSendsPerCall {
            warn("Amperity stopped sending after \(Self.maxSendsPerCall) requests in one pass; "
                + "the rest stays queued.")
        }
    }

    private func due(now: Int64, limit: Int, tried: Set<String>) -> [Event] {
        var chosen: [Event] = []
        for event in queue.peekBatch(settings: settings) {
            if chosen.count >= limit { break }
            let id = event.eventId
            if inFlight.contains(id) { continue }
            if tried.contains(id) { continue }
            if let waiting = deliveries[id]?.notBefore, waiting > now { continue }
            chosen.append(event)
        }
        return chosen
    }

    private func sendOne(_ event: Event, now: Int64) async {
        let id = event.eventId
        defer { inFlight.remove(id) }

        let request = serializer.request(
            endpoint: configuration.endpoint,
            writeKey: configuration.writeKey,
            events: [event],
            sentAtMillis: clock.nowMillis()
        )
        let response = await transport.send(request)
        let failure = settle(event, response)
        await failures?.record(failure)
        if awaiting.contains(id) { outcomes[id] = failure }
    }

    private func settle(_ event: Event, _ response: TransportResponse) -> DeliveryFailure? {
        let id = event.eventId

        if let status = response.status, (200..<300).contains(status) {
            queue.acknowledge(eventIds: [id])
            deliveries[id] = nil
            return nil
        }

        if Self.stopsSending(response.status) { stopped = true }

        if response.status == PermanentFailures.blocked {
            warn("Amperity stopped sending: the collector refused the write key with a 403. "
                + "Queued events are kept and the next launch will try once.")
            return nil
        }

        if let reason = Self.permanentReason(response.status) {
            queue.acknowledge(eventIds: [id])
            deliveries[id] = nil
            if response.status == PermanentFailures.unknownWriteKey {
                warn("Amperity stopped sending: the collector does not know this write key "
                    + "(404). Check `writeKey` against the one in your Amperity tenant.")
            } else {
                warn("Amperity dropped an event the collector refused permanently (\(reason)).")
            }
            return DeliveryFailure(reason: reason)
        }

        let delivery = deliveries[id] ?? Delivery()
        deliveries[id] = delivery
        delivery.failures += 1
        delivery.lastHadNoAnswer = response.status == nil
        if response.status != nil { delivery.answered += 1 }

        let attempt = response.status == nil ? delivery.failures : delivery.answered
        guard let delay = retry.nextDelayMillis(response: response, attempt: attempt) else {
            queue.acknowledge(eventIds: [id])
            deliveries[id] = nil
            warn("Amperity gave up on an event after \(delivery.answered) refused attempts.")
            return DeliveryFailure(reason: DeliveryFailure.dropped)
        }
        delivery.notBefore = clock.nowMillis() + delay
        if let status = response.status, StandardRetryPolicy.coolDownStatuses.contains(status) {
            holdUntilMillis = max(holdUntilMillis, delivery.notBefore)
        }
        return nil
    }

    static func stopsSending(_ status: Int?) -> Bool { PermanentFailures.shouldStopSending(status) }

    static func permanentReason(_ status: Int?) -> String? {
        guard let status else { return nil }
        switch status {
        case 200..<300: return nil
        case 400: return DeliveryFailure.invalid
        case 404: return DeliveryFailure.permanent
        case 401, PermanentFailures.blocked, 408, 429, 500...599: return nil
        case 411, 413: return DeliveryFailure.oversized
        default: return DeliveryFailure.permanent
        }
    }

    private func isOffline() -> Bool { reachability.isOnline() == false }

    private func backOnline() {
        wasOffline = false
        for delivery in deliveries.values where delivery.lastHadNoAnswer {
            delivery.notBefore = 0
            delivery.failures = delivery.answered
            delivery.lastHadNoAnswer = false
        }
    }

    private func ensureReachabilitySubscription() {
        guard reachabilityCancel == nil, !closed, foreground else { return }
        reachabilityCancel = reachability.onChange { [weak self] online in
            Task { await self?.networkChanged(online: online) }
        }
    }

    private func cancelReachabilitySubscription() {
        reachabilityCancel?()
        reachabilityCancel = nil
    }

    func networkChanged(online: Bool) async {
        if !online || isOffline() {
            rearmTimer()
            return
        }
        backOnline()
        await drain()
    }

    private func rearmTimer() {
        retryTimer?.cancel()
        retryTimer = nil
        guard !closed, !stopped, foreground else { return }

        let now = clock.nowMillis()

        if isOffline() {
            if skippedWhileOffline || !deliveries.isEmpty {
                schedule(after: offlinePollMillis)
            }
            return
        }

        var earliest = Int64.max
        for delivery in deliveries.values where delivery.notBefore > now {
            earliest = min(earliest, delivery.notBefore)
        }
        guard earliest != .max else { return }
        schedule(after: earliest - now)
    }

    private func schedule(after wait: Int64) {
        retryTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(wait, 0)) * 1_000_000)
            guard !Task.isCancelled else { return }
            await self?.clearTimerAndDrain()
        }
    }

    private func clearTimerAndDrain() async {
        retryTimer = nil
        await drain()
    }

    func enteredBackground() async {
        foreground = false
        await drain()
        retryTimer?.cancel()
        retryTimer = nil
        cancelReachabilitySubscription()
    }

    func enteredForeground() async {
        foreground = true
        await drain()
    }

    func shutDown() {
        closed = true
        retryTimer?.cancel()
        retryTimer = nil
        cancelReachabilitySubscription()
    }

    func forgetDeliveries() {
        retryTimer?.cancel()
        retryTimer = nil
        deliveries.removeAll()
        wasOffline = false
        skippedWhileOffline = false
        holdUntilMillis = 0
    }

    static let offlinePoll: Int64 = 30_000
    static let maxInFlight = 10
    static let maxSendsPerCall = 1_000
}
