public enum InPlaceProbe {

    public enum Verdict {
        case honored        // caret CONFIRMS the replace → keep the (underline-free) in-place path
        case appended       // the edit demonstrably did NOT replace → marked text (underline, always renders)
        case inconclusive   // the app's self-report is IMPOSSIBLE (see `verdict`) → learn nothing, re-probe
    }

    public static let maxCaretLag = 4

    public static func shouldProbe(insertLength: Int, bs: Int, clear: Int, needsProbe: Bool) -> Bool {
        insertLength > 0 && bs > 0 && clear == 0 && needsProbe
    }

    public static func verdict(axRegion: String?, caret: Int?, start: Int, bs: Int,
                               insertLength: Int, regionReadback: String?, inserted: String) -> Verdict {
        if let ax = axRegion { return ax == inserted ? .honored : .appended }

        let expectedReplace = start + insertLength
        let regionDisagrees = regionReadback.map { $0 != inserted } ?? false
        if let c = caret {
            if c == expectedReplace { return .honored }
            let behind = expectedReplace - c
            if behind > 0 && behind <= maxCaretLag { return .inconclusive }
            return .appended
        }
        if regionDisagrees { return .appended }
        return regionReadback != nil ? .honored : .appended
    }

    public struct HonorTracker {
        private var firstExpReplace: Int?

        public init() {}

        public mutating func recordHonored(expReplace: Int) -> Bool {
            if let first = firstExpReplace, first != expReplace { return true }
            firstExpReplace = expReplace
            return false
        }
    }
}
