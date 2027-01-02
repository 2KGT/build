struct PlaneSlide<Key: Equatable> {
    private(set) var over: Key?

    mutating func move(over k: Key?) -> (leave: Key?, enter: Key?)? {
        guard k != over else { return nil }
        let leave = over
        over = k
        return (leave, k)
    }

    static func lift(over k: Key?, cancelled: Bool) -> Key? {
        cancelled ? nil : k
    }
}
