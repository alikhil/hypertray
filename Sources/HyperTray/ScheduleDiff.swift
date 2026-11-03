import Foundation

/// Identifies which running monitors need to stop or restart after a save.
struct ScheduleDiff {
    let removed: Set<UUID>
    let changed: Set<UUID>

    static func delay(interval: Double, kind: Kind, elapsed: Double) -> Double {
        let minimum = kind == .script ? 30.0 : 4.0
        let requested = interval.isFinite ? interval : minimum
        let clamped = max(minimum, min(requested, 86_400))
        return max(0, clamped - (elapsed.isFinite ? max(0, elapsed) : 0))
    }

    init(current: [UUID: Automation], desired: [UUID: Automation]) {
        removed = Set(current.keys).subtracting(desired.keys)
        changed = Set(desired.compactMap { id, automation in current[id] == automation ? nil : id })
    }
}
