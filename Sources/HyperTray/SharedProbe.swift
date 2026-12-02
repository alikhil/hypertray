import Foundation

/// Shares a probe among automations started in the same scheduling cycle.
/// A short completed-result window keeps timers that fire a fraction apart aligned.
actor SharedProbe<Value: Sendable> {
    struct Result: Sendable {
        let id: UUID
        let value: Value
    }
    private struct Flight {
        let id: UUID
        let task: Task<Value, Never>
        var waiters: Set<UUID>
    }
    private var flights: [String: Flight] = [:]
    private var completed: [String: (result: Result, time: TimeInterval)] = [:]
    private let reuseWindow: TimeInterval

    init(reuseWindow: TimeInterval = 1) { self.reuseWindow = reuseWindow }

    func invalidateCompleted() { completed.removeAll() }

    func value(for key: String, operation: @escaping @Sendable () async -> Value) async -> Result {
        let now = ProcessInfo.processInfo.systemUptime
        completed = completed.filter { now - $0.value.time <= reuseWindow }
        if let cached = completed[key] { return cached.result }
        let waiter = UUID()
        let flight: Flight
        if var existing = flights[key] {
            existing.waiters.insert(waiter)
            flights[key] = existing
            flight = existing
        } else {
            flight = Flight(id: UUID(), task: Task.detached { await operation() }, waiters: [waiter])
            flights[key] = flight
        }
        return await withTaskCancellationHandler(operation: {
            let value = await flight.task.value
            let result = Result(id: flight.id, value: value)
            if let current = flights[key], current.id == flight.id {
                flights.removeValue(forKey: key)
                if !flight.task.isCancelled { completed[key] = (result, ProcessInfo.processInfo.systemUptime) }
            }
            return result
        }, onCancel: {
            Task { await self.cancelWaiter(waiter, key: key, flightID: flight.id) }
        })
    }

    private func cancelWaiter(_ waiter: UUID, key: String, flightID: UUID) {
        guard var flight = flights[key], flight.id == flightID else { return }
        flight.waiters.remove(waiter)
        if flight.waiters.isEmpty {
            flight.task.cancel()
            flights.removeValue(forKey: key)
        } else {
            flights[key] = flight
        }
    }
}
