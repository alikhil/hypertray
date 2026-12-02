import Foundation

/// Identifies which running monitors need to stop or restart after a save.
struct ScheduleDiff {
    let removed: Set<UUID>
    let changed: Set<UUID>

    static func delay(interval: Double, kind: Kind, elapsed: Double) -> Double {
        let clamped = normalizedInterval(interval, kind: kind)
        return max(0, clamped - (elapsed.isFinite ? max(0, elapsed) : 0))
    }

    /// Time until the next application-wide tick, after the immediate first probe.
    static func alignedDelay(interval: Double, kind: Kind, elapsedSinceStart: Double) -> Double {
        let period = normalizedInterval(interval, kind: kind)
        let elapsed = elapsedSinceStart.isFinite ? max(0, elapsedSinceStart) : 0
        return period - elapsed.truncatingRemainder(dividingBy: period)
    }

    private static func normalizedInterval(_ interval: Double, kind: Kind) -> Double {
        let minimum = kind == .script ? 30.0 : 4.0
        let requested = interval.isFinite ? interval : minimum
        return max(minimum, min(requested, 86_400))
    }

    init(current: [UUID: Automation], desired: [UUID: Automation]) {
        removed = Set(current.keys).subtracting(desired.keys)
        changed = Set(desired.compactMap { id, automation in current[id] == automation ? nil : id })
    }
}
