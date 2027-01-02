final class KeyCommitQueue {
    private var pending: [(id: ObjectIdentifier, fire: () -> Void)] = []

    var isEmpty: Bool { pending.isEmpty }

    func arm(_ id: ObjectIdentifier, fire: @escaping () -> Void) {
        release(id)
        pending.append((id, fire))
    }

    func flush(except id: ObjectIdentifier? = nil) {
        guard !pending.isEmpty else { return }
        let fired = pending.filter { $0.id != id }
        pending.removeAll { $0.id != id }
        for p in fired { p.fire() }
    }

    func flush<S: Equatable>(except id: ObjectIdentifier?, changes state: () -> S) -> Bool {
        let before = state()
        flush(except: id)
        return state() != before
    }

    func release(_ id: ObjectIdentifier) {
        guard let i = pending.firstIndex(where: { $0.id == id }) else { return }
        let p = pending.remove(at: i)
        p.fire()
    }

    func isArmed(_ id: ObjectIdentifier) -> Bool { pending.contains { $0.id == id } }

    func disarm(_ id: ObjectIdentifier) {
        pending.removeAll { $0.id == id }
    }
}
