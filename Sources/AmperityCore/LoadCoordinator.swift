actor LoadCoordinator {
    private(set) var state: LoadState = .created
    private var waiters: [@Sendable () -> Void] = []

    func begin() -> Bool {
        guard state == .created else { return false }
        state = .loading
        return true
    }

    func finish(_ settled: LoadState) -> [@Sendable () -> Void] {
        state = settled
        let pending = waiters
        waiters = []
        return pending
    }

    func onReady(_ callback: @escaping @Sendable () -> Void) -> Bool {
        if state == .ready || state == .failed { return true }
        waiters.append(callback)
        return false
    }
}
