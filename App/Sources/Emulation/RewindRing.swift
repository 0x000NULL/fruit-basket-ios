import Foundation

/// Save-state snapshots for rewind, newest last, held under a byte budget: pushing past the
/// budget drops the oldest. Used on the emulation thread only (not thread-safe).
///
/// CORE-ABI v1 keeps rewind app-side. NES states are 13-21 KB, so a snapshot every 2 frames is
/// ~6 MB for 10 s; the default 32 MB budget keeps about 50 s.
final class RewindRing {
    let budgetBytes: Int
    private var snapshots: [Data] = []
    private var head = 0 // index of the oldest live snapshot in `snapshots`
    private(set) var bytes = 0

    init(budgetBytes: Int = 32 * 1024 * 1024) {
        self.budgetBytes = budgetBytes
    }

    var count: Int { snapshots.count - head }
    var isEmpty: Bool { count == 0 }

    func push(_ state: Data) {
        guard state.count <= budgetBytes else { return }
        snapshots.append(state)
        bytes += state.count
        while bytes > budgetBytes {
            bytes -= snapshots[head].count
            snapshots[head] = Data()
            head += 1
        }
        // Compact now and then so dropped slots don't pile up.
        if head > 256, head * 2 > snapshots.count {
            snapshots.removeFirst(head)
            head = 0
        }
    }

    /// The newest snapshot, removed from the ring.
    func pop() -> Data? {
        guard count > 0 else { return nil }
        let state = snapshots.removeLast()
        bytes -= state.count
        if count == 0 { snapshots.removeAll(keepingCapacity: true); head = 0 }
        return state
    }

    func clear() {
        snapshots.removeAll()
        head = 0
        bytes = 0
    }
}
