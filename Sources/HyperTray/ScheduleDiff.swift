import Foundation

/// Identifies which running monitors need to stop or restart after a save.
struct ScheduleDiff {
    let removed: Set<UUID>
    let changed: Set<UUID>

    init(current: [UUID: Automation], desired: [UUID: Automation]) {
        removed = Set(current.keys).subtracting(desired.keys)
        changed = Set(desired.compactMap { id, automation in current[id] == automation ? nil : id })
    }
}
