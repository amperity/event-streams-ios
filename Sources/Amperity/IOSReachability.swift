import Foundation
import AmperityCore
#if canImport(Network)
import Network

package final class IOSReachability: Reachability, @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var online: Bool?
    private var listeners: [UUID: @Sendable (Bool) -> Void] = [:]

    public init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.update(path.status != .unsatisfied)
        }
        monitor.start(queue: DispatchQueue(label: "com.amperity.events.reachability", qos: .utility))
    }

    deinit { monitor.cancel() }

    public func isOnline() -> Bool? {
        lock.lock(); defer { lock.unlock() }
        return online
    }

    public func onChange(_ listener: @escaping @Sendable (Bool) -> Void) -> @Sendable () -> Void {
        let token = UUID()
        lock.lock(); listeners[token] = listener; lock.unlock()
        return { [weak self] in
            guard let self else { return }
            self.lock.lock(); self.listeners.removeValue(forKey: token); self.lock.unlock()
        }
    }

    private func update(_ now: Bool) {
        lock.lock()
        let changed = online != now
        online = now
        let snapshot = Array(listeners.values)
        lock.unlock()
        if changed { snapshot.forEach { $0(now) } }
    }
}
#endif

package func makeDefaultReachability() -> Reachability {
    #if canImport(Network)
    return IOSReachability()
    #else
    return UnknownReachability()
    #endif
}
