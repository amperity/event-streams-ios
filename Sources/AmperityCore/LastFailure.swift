actor LastFailure {
    private(set) var last: DeliveryFailure?

    func record(_ failure: DeliveryFailure?) { last = failure }
}
