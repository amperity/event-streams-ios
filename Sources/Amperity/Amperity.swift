import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@_exported import AmperityCore

package struct SystemClock: Clock {
    public init() {}
    public func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}

package struct SystemIdGenerator: IdGenerator {
    public init() {}
    public func newId() -> String { UUID().uuidString.lowercased() }
    public func randomLong(bound: Int64) -> Int64 {
        bound <= 0 ? 0 : Int64.random(in: 0..<bound)
    }
}

package struct IOSStorage: Storage {
    public init() {}
    public var visitorScope: StorageScope {
        FileStorageScope(file: Self.root.appendingPathComponent("visitor"))
    }

    public func keyScope(_ writeKey: String) -> StorageScope {
        FileStorageScope(file: Self.root.appendingPathComponent(Self.safeName(writeKey)))
    }

    public func eventStream(_ writeKey: String) -> EventStream {
        FileEventStream(file: Self.root.appendingPathComponent(Self.safeName(writeKey) + ".queue"))
    }

    static let root: URL = {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory,
                                                 in: .userDomainMask,
                                                 appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        var directory = base.appendingPathComponent("com.amperity.events", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        return directory
    }()

    static func safeName(_ writeKey: String) -> String {
        let safe = String(writeKey.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" })
        return "\(safe)-\(stableHash(writeKey))"
    }

    private static func stableHash(_ s: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in s.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

package struct IOSTransport: Transport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: TransportRequest) async -> TransportResponse {
        guard let url = URL(string: request.url),
              let scheme = url.scheme, !scheme.isEmpty,
              let host = url.host, !host.isEmpty
        else {
            return TransportResponse(status: nil)
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        urlRequest.setValue(request.contentType, forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = Data(request.body.utf8)

        do {
            let (_, response) = try await session.data(for: urlRequest)
            let http = response as? HTTPURLResponse
            return TransportResponse(
                status: http?.statusCode,
                retryAfterSeconds: http
                    .flatMap { $0.value(forHTTPHeaderField: "Retry-After") }
                    .flatMap { Int64($0) }
            )
        } catch {
            return TransportResponse(status: nil)
        }
    }
}

package struct IOSPlatform: Platform {
    public let storage: Storage
    public let transport: Transport
    public let clock: Clock
    public let ids: IdGenerator
    public let context: ContextProvider
    public let lifecycle: LifecycleSignals
    public let reachability: Reachability

    @MainActor
    public init(
        storage: Storage = IOSStorage(),
        transport: Transport = IOSTransport(),
        clock: Clock = SystemClock(),
        ids: IdGenerator = SystemIdGenerator(),
        context: ContextProvider? = nil,
        lifecycle: LifecycleSignals = IOSLifecycleSignals(),
        reachability: Reachability = makeDefaultReachability()
    ) {
        self.storage = storage
        self.transport = transport
        self.clock = clock
        self.ids = ids
        self.context = context ?? IOSContextProvider()
        self.lifecycle = lifecycle
        self.reachability = reachability
    }
}


package final class IOSLifecycleSignals: LifecycleSignals, @unchecked Sendable {
    private let lock = NSLock()
    private var foregroundListeners: [@Sendable () async -> Void] = []
    private var backgroundListeners: [@Sendable () async -> Void] = []
    private var tokens: [NSObjectProtocol] = []

    public init() {
        #if canImport(UIKit)
        let center = NotificationCenter.default
        tokens.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil
        ) { [weak self] _ in self?.fire(foreground: true) })
        tokens.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil
        ) { [weak self] _ in self?.fire(foreground: false) })
        #endif
    }

    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }

    public func onForeground(_ listener: @escaping @Sendable () async -> Void) {
        lock.lock(); foregroundListeners.append(listener); lock.unlock()
    }

    public func onBackground(_ listener: @escaping @Sendable () async -> Void) {
        lock.lock(); backgroundListeners.append(listener); lock.unlock()
    }

    func fire(foreground: Bool) {
        lock.lock()
        let listeners = foreground ? foregroundListeners : backgroundListeners
        lock.unlock()
        guard !listeners.isEmpty else { return }

        #if canImport(UIKit)
        if !foreground {
            Task { @MainActor in
                let application = UIApplication.shared
                var task = UIBackgroundTaskIdentifier.invalid
                task = application.beginBackgroundTask(withName: "com.amperity.events.drain") {
                    application.endBackgroundTask(task)
                    task = .invalid
                }
                for listener in listeners { await listener() }
                if task != .invalid { application.endBackgroundTask(task) }
            }
            return
        }
        #endif
        Task { for listener in listeners { await listener() } }
    }
}
