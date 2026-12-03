package struct AmperityConfiguration: Sendable, Equatable {
    public let writeKey: String
    public let endpoint: String

    public let consentConfigured: Bool

    public let logLevel: LogLevel

    package var collectEndpoint: CollectEndpoint { CollectEndpoint(endpoint) }

    public init?(writeKey: String, endpoint: String, consentConfigured: Bool = false,
                 logLevel: LogLevel = .warn) {
        self.consentConfigured = consentConfigured
        func isBlank(_ s: String) -> Bool { s.allSatisfy(\.isWhitespace) }
        guard !isBlank(writeKey), !isBlank(endpoint) else { return nil }
        self.writeKey = writeKey
        self.endpoint = endpoint
        self.logLevel = logLevel
    }
}

package final class AmperityCore: Sendable {
    public let configuration: AmperityConfiguration
    public let settings: Settings
    internal let platform: Platform

    internal let keyScope: StorageScope

    internal let state: SessionState

    internal let gate: ConsentGate

    private let serializer: Serializer = EnvelopeSerializer()
    private let assembler: ContextAssembler
    private let validator: Validator
    private let loader = LoadCoordinator()
    private let failures = LastFailure()

    private let queue: DurableEventQueue

    private let deliverer: Deliverer

    internal init(configuration: AmperityConfiguration, platform: Platform, settings: Settings) {
        self.configuration = configuration
        self.platform = platform
        self.settings = settings
        self.keyScope = platform.storage.keyScope(configuration.writeKey)

        let gate = StandardConsentGate(configured: configuration.consentConfigured)
        self.gate = gate
        let state = SessionState(
            ids: platform.ids,
            clock: platform.clock,
            identity: StoredIdentity(
                scope: GatedStorageScope(platform.storage.visitorScope, gate: gate),
                ids: platform.ids,
                clock: platform.clock
            )
        )
        self.state = state
        let queue = DurableEventQueue(
            stream: GatedEventStream(platform.storage.eventStream(configuration.writeKey), gate: gate),
            scope: keyScope,
            clock: platform.clock,
            settings: settings
        )
        self.queue = queue
        let level = configuration.logLevel
        self.deliverer = Deliverer(
            queue: queue,
            transport: platform.transport,
            serializer: serializer,
            retry: StandardRetryPolicy(ids: platform.ids),
            clock: platform.clock,
            settings: settings,
            configuration: configuration,
            reachability: platform.reachability,
            failures: failures,
            mayDeliver: { gate.admits() == .pass },
            warn: { emitWarning($0, level: level) }
        )
        self.validator = StandardValidator(serializer: serializer)
        self.assembler = StandardContextAssembler(
            provider: platform.context,
            libraryName: Self.sdkName,
            libraryVersion: Self.sdkVersion
        )
    }

    @discardableResult
    public func track(_ event: String, properties: [String: JSONValue] = [:]) async -> SendResult {
        await emit("track", name: event, properties: properties)
    }

    @discardableResult
    public func screen(_ name: String, properties: [String: JSONValue] = [:]) async -> SendResult {
        await state.beginScreen()
        return await emit("screen", name: name, properties: properties)
    }

    private func emit(_ type: String, name event: String, properties: [String: JSONValue]) async -> SendResult {
        if await deliverer.isClosed {
            return SendResult(
                event: Event(type: type, name: event, properties: properties,
                             eventId: "", occurredAtMillis: 0)
            ) { DeliveryFailure(reason: DeliveryFailure.shutdown) }
        }

        guard gate.admits() == .pass else {
            await failures.record(DeliveryFailure(reason: DeliveryFailure.consent))
            return SendResult(
                event: Event(type: type, name: event, properties: properties,
                             eventId: "", occurredAtMillis: 0)
            ) { DeliveryFailure(reason: "consent") }
        }

        let eventId = await state.newEventId()
        let occurredAt = await state.nowMillis()
        let anonymousId = await state.anonymousId()
        let sessionId = await state.sessionId()

        var context = assembler.assemble(consent: gate.state())
        context["sessionId"] = .int(sessionId)
        if let screenViewId = await state.screenViewId() { context["screenViewId"] = .string(screenViewId) }

        let userId = await state.userId()
        let traits = await state.traits()

        let built = Event(
            type: type,
            name: event,
            properties: properties,
            eventId: eventId,
            occurredAtMillis: occurredAt,
            anonymousId: anonymousId,
            userId: userId,
            traits: traits,
            context: context
        )

        if let failure = validator.reject(built, settings: settings) {
            await failures.record(failure)
            return SendResult(event: built) { failure }
        }

        queue.enqueue(built)

        if await deliverer.isStopped {
            return SendResult(event: built) { DeliveryFailure(reason: DeliveryFailure.permanent) }
        }

        let failure = await deliverer.drain(refill: false, awaiting: eventId)
        return SendResult(event: built) { failure }
    }

    private func asJSON(_ value: Any) -> JSONValue {
        switch value {
        case let v as JSONValue: return v
        case let v as String: return .string(v)
        case let v as Bool: return .bool(v)
        case let v as Int: return .int(Int64(v))
        case let v as Int64: return .int(v)
        case let v as Double: return .double(v)
        default: return .string("\(value)")
        }
    }

    public func debugState() async -> DebugState {
        DebugState(
            sdkName: Self.sdkName,
            sdkVersion: Self.sdkVersion,
            writeKey: configuration.writeKey,
            endpoint: configuration.endpoint,
            loadState: await loader.state,
            queueDepth: queue.depth(),
            droppedCount: nil,
            lastFailure: await failures.last,
            consent: gate.state(),
            consentConfigured: configuration.consentConfigured
        )
    }

    public func purgeStorage() {
        queue.clear()
        Task { [deliverer] in await deliverer.forgetDeliveries() }
        for name in StorageKeys.purgeableKeyScoped {
            keyScope.remove(StorageKeys.keyScoped(writeKey: configuration.writeKey, name: name))
        }
        warn("Amperity purged this write key's stored events and state.")
    }

    public var loadState: LoadState {
        get async { await loader.state }
    }

    public func load() async {
        guard await loader.begin() else { return }

        let resolved = configuration.collectEndpoint
        if resolved.schemeReplaced {
            warn("Endpoint \(configuration.endpoint) does not use https. Events are only ever sent "
                + "over https, so \(resolved.base) will be used instead. Plain http is honoured "
                + "only for a numeric loopback address (127.x.x.x or [::1]), for a collector on "
                + "the device itself.")
        }

        _ = keyScope.getString("__probe")
        _ = platform.storage.visitorScope.getString("__probe")
        let settled: LoadState = .ready

        for callback in await loader.finish(settled) { callback() }

        platform.lifecycle.onForeground { [weak self] in await self?.onForeground() }
        platform.lifecycle.onBackground { [weak self] in await self?.onBackground() }

        if settled == .ready { await deliverer.drain() }
    }

    package func onForeground() async {
        await state.setForeground(true)
        await deliverer.enteredForeground()
    }

    package func onBackground() async {
        await state.setForeground(false)
        await deliverer.enteredBackground()
    }

    public func flush() async {
        await deliverer.drain(force: true)
    }

    package func shutDown() async {
        await deliverer.shutDown()
    }

    public func onReady(_ callback: @escaping @Sendable () -> Void) async {
        if await loader.onReady(callback) { callback() }
    }

    private func warn(_ message: String) {
        emitWarning(message, level: configuration.logLevel)
    }

    @discardableResult
    public func identify(userId: String? = nil, traits: [String: JSONValue]? = nil) async -> SendResult {
        await state.identify(userId: userId, traits: traits)
        return await emit("identify", name: AmperityCore.identitySet, properties: [:])
    }

    @discardableResult
    public func identify(userId: Int64, traits: [String: JSONValue]? = nil) async -> SendResult {
        await identify(userId: String(userId), traits: traits)
    }

    public func reset() async {
        await state.reset()
    }

    public func anonymousId() async -> String {
        await state.anonymousId()
    }

    public func consent(granted: Bool, details: [String: JSONValue]? = nil) {
        gate.update(ConsentState(granted: granted, details: details))
    }

    public static let identitySet = "identity_set"

    public static let screenView = "screen_view"

    public static let sdkName = "amperity-event-streams-ios"

    public static let sdkVersion = "1.0.0"

    package static func create(
        configuration: AmperityConfiguration,
        platform: Platform,
        settingsSources: [SettingsSource] = []
    ) -> AmperityCore {
        AmperityCore(
            configuration: configuration,
            platform: platform,
            settings: SettingsResolver(sources: settingsSources).resolve()
        )
    }
}

private func emitWarning(_ message: String, level: LogLevel) {
    guard level.admits(.warn) else { return }
    print("[Amperity] \(message)")
}
