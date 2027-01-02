struct AppearanceCycle: Equatable {
    private(set) var showing = false
    private(set) var configured = false

    mutating func willAppear() {
        showing = true
        configured = true
    }

    mutating func willDisappear() {
        showing = false
    }

    mutating func didDisappear() -> Bool {
        guard !showing else { return false }
        configured = false
        return true
    }

    static func needsHeal(tornDown: Bool, inWindow: Bool) -> Bool { tornDown && inWindow }

    mutating func healed() {
        showing = true
        configured = true
    }

    mutating func didAppear(tornDown: Bool) -> Bool {
        showing = true
        let need = !configured || tornDown
        configured = true
        return need
    }
}
