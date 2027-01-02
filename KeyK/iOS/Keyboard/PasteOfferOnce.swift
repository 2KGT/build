import Foundation

final class PasteOfferOnce {
    private(set) var offeredID: Int?
    private(set) var showingID: Int?
    var persist: (Int) -> Void

    init(offeredID: Int? = nil, persist: @escaping (Int) -> Void = { _ in }) {
        self.offeredID = offeredID
        self.persist = persist
    }

    func reload(offeredID id: Int?) {
        if showingID == nil { offeredID = id }
    }

    func canOffer(_ id: Int) -> Bool { id != offeredID || id == showingID }

    func displayed(_ id: Int) {
        showingID = id
        if offeredID != id { offeredID = id; persist(id) }
    }

    func ended() { showingID = nil }

    func used(_ id: Int) {
        showingID = nil
        if offeredID != id { offeredID = id; persist(id) }
    }
}
