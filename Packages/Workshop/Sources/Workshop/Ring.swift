import Synchronization

/// Single producer, single consumer, no locks, no allocation after init.
final class Ring<T: BitwiseCopyable>: @unchecked Sendable {
    private let slots: UnsafeMutablePointer<T>
    private let mask: Int
    private let head = Atomic<Int>(0)
    private let tail = Atomic<Int>(0)

    init(capacityPowerOfTwo n: Int, filler: T) {
        precondition(n > 0 && n & (n - 1) == 0)
        slots = .allocate(capacity: n); slots.initialize(repeating: filler, count: n)
        mask = n - 1
    }
    deinit { slots.deallocate() }

    func push(_ v: T) -> Bool {
        let h = head.load(ordering: .relaxed)
        guard h - tail.load(ordering: .acquiring) <= mask else { return false }
        slots[h & mask] = v
        head.store(h + 1, ordering: .releasing)
        return true
    }

    func pop() -> T? {
        let t = tail.load(ordering: .relaxed)
        guard t < head.load(ordering: .acquiring) else { return nil }
        let v = slots[t & mask]
        tail.store(t + 1, ordering: .releasing)
        return v
    }
}
