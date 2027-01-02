public struct IMEActivation: Sendable, Equatable {
    public private(set) var isActive: Bool
    public private(set) var imkKeySinceSwitch = false

    public init(isActive: Bool = false) { self.isActive = isActive }

    public mutating func activate() { isActive = true; imkKeySinceSwitch = false }

    public mutating func deactivate(stillSelected: Bool) {
        if !stillSelected { isActive = false }
        imkKeySinceSwitch = false
    }

    public mutating func selectionChanged(isKeyK: Bool) {
        isActive = isKeyK
        imkKeySinceSwitch = false
    }

    @discardableResult
    public mutating func noteIMKKey() -> Bool {
        imkKeySinceSwitch = true
        guard !isActive else { return false }
        isActive = true
        return true
    }

    public enum ReconcileOutcome: Equatable, Sendable {
        case alreadyInactive
        case deactivated
        case contradictedByIMKKey
    }

    public mutating func reconcileNotSelected() -> ReconcileOutcome {
        guard isActive else { return .alreadyInactive }
        if imkKeySinceSwitch { return .contradictedByIMKKey }
        isActive = false
        return .deactivated
    }
}
