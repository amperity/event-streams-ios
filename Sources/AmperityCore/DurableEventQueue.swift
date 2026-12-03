package final class DurableEventQueue: EventQueue, @unchecked Sendable {
    private let stream: EventStream
    private let scope: StorageScope
    private let clock: Clock
    private let settings: Settings
    private let maxEvents: Int

    private var dropped: Int

    public init(stream: EventStream,
                scope: StorageScope,
                clock: Clock,
                settings: Settings = .defaults,
                maxEvents: Int = DurableEventQueue.defaultMaxEvents) {
        self.stream = stream
        self.scope = scope
        self.clock = clock
        self.settings = settings
        self.maxEvents = maxEvents
        self.dropped = scope.getString(StorageKeys.droppedCount).flatMap(Int.init) ?? 0
    }

    public func enqueue(_ event: Event) {
        stream.append(EventCodec.encode(event))
        shed()
    }

    private func shed() {
        let records = stream.readAll()
        let cutoff = clock.nowMillis() - settings.maxEventAgeMillis
        var drop = 0

        while drop < records.count {
            let occurredAt = EventCodec.occurredAtOf(records[drop])
            if let occurredAt, occurredAt >= cutoff { break }
            drop += 1
        }

        let overCount = records.count - drop - maxEvents
        if overCount > 0 { drop += overCount }

        var bytes: Int64 = 0
        var sizes = [Int](repeating: 0, count: records.count)
        for i in drop..<records.count {
            sizes[i] = records[i].utf8.count
            bytes += Int64(sizes[i])
        }
        while bytes > settings.maxQueueBytes && drop < records.count - 1 {
            bytes -= Int64(sizes[drop])
            drop += 1
        }

        if drop > 0 {
            stream.removeFirst(drop)
            addDropped(drop)
        }
    }

    public func peekBatch(settings: Settings) -> [Event] {
        stream.readAll().compactMap(EventCodec.decode)
    }

    public func acknowledge(eventIds: [String]) {
        guard !eventIds.isEmpty else { return }
        let wanted = Set(eventIds)
        let going = stream.readAll().filter { record in
            EventCodec.eventIdOf(record).map(wanted.contains) ?? false
        }
        guard !going.isEmpty else { return }
        stream.remove(Set(going))
    }

    public func depth() -> Int { stream.size }

    public func takeDroppedCount() -> Int {
        let count = dropped
        if count > 0 {
            dropped = 0
            scope.remove(StorageKeys.droppedCount)
        }
        return count
    }

    public func clear() {
        stream.clear()
    }

    private func addDropped(_ count: Int) {
        dropped += count
        scope.putString(StorageKeys.droppedCount,
                        value: String(dropped))
    }

    public static let defaultMaxEvents = 1_000
}
