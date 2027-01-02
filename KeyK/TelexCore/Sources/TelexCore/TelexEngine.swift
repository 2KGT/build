public enum TelexAction: Equatable {
    case passthrough
    case replace(backspaces: Int, insert: String)
    case none
}

public struct RestoreUndo: Equatable {
    public let restored: String
    public let vietnamese: String
    public init(restored: String, vietnamese: String) {
        self.restored = restored
        self.vietnamese = vietnamese
    }
}

private struct LetterUnit {
    var base: UInt8 = 0     // lowercase ascii
    var mark: Mark = .none
    var upper: Bool = false
}

public struct TelexEngine {

    public var freeMarking = false

    public var modernTone = false

    public var liveSpellCheck = false

    public var eagerEnglishRestore = false

    public var simpleTelex = false

    public var teencode = true

    public var quickTelex = false

    public var consonantShorthand = false

    public var bracketVowels = false

    public var vniMode = false

    public var contextualEnglish = false

    public private(set) var previousWordEnglish = false

    private var englishCandidate = false

    private var previousGateBits: UInt8 = 0

    public var englishWordRestore = true
    public var collisionPrefersVietnamese = false

    public var retroactiveEnglish = false

    public var retroactiveEnglishActive: Bool { retroactiveEnglish && contextualEnglish && !vniMode }

    public var englishByFrequency = false

    public var englishByFrequencyActive: Bool { englishByFrequency && retroactiveEnglishActive }

    public var autoCircumflex = false

    static let frequencyVietnameseFloor: UInt8 = 140
    static let frequencyMargin: UInt8 = 45

    private var previousWordVietnamese = false

    private var retroHistory: [RetroWord] = []
    private var retroGap = 0
    private var retroPending: RetroCorrection?
    private var retroPendingPicks: [Int] = []

    static let capacity = 32

    private var raw: [UInt8]
    private var rawCount = 0

    private var overflowed = false

    private var out: [UInt32]
    private var outCount = 0

    private var scratch: [UInt32]              // render output, diffed against `out`
    private var renderLetters: [LetterUnit]    // render-time copy of `letters` (post-passes)
    private var basesScratch: [UInt8]          // folded bases for the trie prefix check
    private var rawLetter: [Int]               // raw index -> display-letter provenance
    private var toneKeys: [Int]                // raw indices of deferred tone/z keys
    private var vowelIdx: [Int]                // vowel positions (tone placement)

    private var letters: [LetterUnit]
    private var pCount = 0
    private var pTone: Tone = .none
    private var pToneKeyCount = 0
    private var pCancelled = false
    private var pToneCancelSpan = 0
    private var pToneCancelAt = -1
    private var pMarkCancelReachedBack = false
    private var pProcessed = 0
    private var pFreeMarking = false    // settings snapshot the state was built with
    private var pSimpleTelex = false
    private var pQuickTelex = false
    private var pConsonantShorthand = false
    private var pShorthandAt = -1
    private var pShorthandUsed = false
    private var pShorthandCodaCancelAt = -1
    private var pShorthandLoneW = false
    private var pShorthandWU = false
    private var pVniMode = false
    private var pBracketVowels = false
    private var pLiveSpellCheck = false

    private var disabledAtCount = Int.max

    private var markCancelled = false

    private var toneCancelAt = -1
    private var toneCancelSpan = 0

    private var pFoldTones = false

    private var tonesFolded = false

    private var freezeKeepsTone = false

    private var pFreezeLetters = -1

    private var lastEffTone: Tone = .none

    private var inferredCircumflex = false

    private var upperToneKey = false

    private var upperToneFrozen = false

    private var initialsSplitAt = -1

    private var reopenRaw: [UInt8]
    private var reopenOut: [UInt32]
    private var reopenRawCount = 0
    private var reopenOutCount = 0
    private var reopenParked = false
    private var reopenPrevEnglish = false
    private var reopenCandidate = false
    private var reopenGateBits: UInt8 = 0
    private var reopenGlue: UInt8 = 0
    private var reopenPrevVietnamese = false

    private var restoreUndo: RestoreUndo?

    private var lastWordKind: UInt8 = 0
    private var noteSinceWord = true
    private var pendingGlue: UInt8 = 0
    private var wordGlue: UInt8 = 0

    public init() {
        raw = [UInt8](repeating: 0, count: Self.capacity)
        reopenRaw = [UInt8](repeating: 0, count: Self.capacity)
        reopenOut = [UInt32](repeating: 0, count: Self.capacity)
        out = [UInt32](repeating: 0, count: Self.capacity)
        scratch = [UInt32](repeating: 0, count: Self.capacity)
        letters = [LetterUnit](repeating: LetterUnit(), count: Self.capacity)
        renderLetters = [LetterUnit](repeating: LetterUnit(), count: Self.capacity)
        basesScratch = [UInt8](repeating: 0, count: Self.capacity)
        rawLetter = [Int](repeating: -1, count: Self.capacity)
        toneKeys = [Int](repeating: 0, count: Self.capacity)
        vowelIdx = [Int](repeating: 0, count: Self.capacity)
    }

    public var isEmpty: Bool { rawCount == 0 }

    public func prewarm() {
        @inline(never) func touch<T>(_ table: T) { withExtendedLifetime(table) {} }
        if teencode {
            touch(SyllableValidator.onsetExact); touch(SyllableValidator.rimeExact)
            touch(SyllableValidator.onsetFolded); touch(SyllableValidator.rimeFolded)
        } else {
            touch(SyllableValidator.onsetExactStd); touch(SyllableValidator.rimeExactStd)
            touch(SyllableValidator.onsetFoldedStd); touch(SyllableValidator.rimeFoldedStd)
        }
        touch(Self.onsetsAllowingStandaloneU)
        touch(Self.englishExceptions)
        if englishWordRestore { touch(EnglishCollisions.words) }
        if contextualEnglish {
            touch(EnglishContextWords.words); touch(EnglishContextWords.restoreOnly)
            touch(EnglishContextWords.neutralLoanwords); touch(EnglishContextWords.functionWords)
            touch(EnglishContextWords.predecessorGates); touch(EnglishContextWords.contractionTails)
            touch(EnglishContextWords.runKeepers)
        }
        if retroactiveEnglishActive { touch(EnglishContextWords.retroClasses) }
    }

    public mutating func seed(_ word: String) -> Bool {
        reset()
        guard !word.isEmpty, word.count <= Self.capacity / 2 else { return false }
        guard let keys = Self.seedKeystrokes(for: word, vni: vniMode) else { return false }
        guard keys.count <= Self.capacity else { reset(); return false }
        for ch in keys { _ = feed(ch) }
        guard composed.unicodeScalars.elementsEqual(word.unicodeScalars) else {
            reset(); return false
        }
        return true
    }

    private static func seedKeystrokes(for word: String, vni: Bool) -> String? {
        var out = ""
        var toneKey: Character?
        for ch in word {
            let isUpper = ch.isUppercase
            let lower = Character(ch.lowercased())
            var toneless = lower
            if lower.unicodeScalars.count == 1, let sc = lower.unicodeScalars.first,
               let (base, t) = Tables.detoneTable[sc.value] {
                if t != .none {
                    guard toneKey == nil else { return nil }   // two tones in one syllable
                    toneKey = vni ? Self.vniToneKey(t) : Self.telexToneKey(t)
                }
                toneless = Character(Unicode.Scalar(base)!)
            }
            let expanded: String
            if let e = (vni ? Self.vniMarkExpansion : Self.telexMarkExpansion)[toneless] {
                expanded = e
            } else {
                guard toneless.isASCII, toneless.isLetter else { return nil }
                expanded = String(toneless)
            }
            out += isUpper ? (vni ? Self.upperFirst(expanded) : expanded.uppercased()) : expanded
        }
        if let toneKey { out.append(toneKey) }
        return out
    }

    private static let telexMarkExpansion: [Character: String] = [
        "â": "aa", "ă": "aw", "ê": "ee", "ô": "oo", "ơ": "ow", "ư": "uw", "đ": "dd",
    ]
    private static let vniMarkExpansion: [Character: String] = [
        "â": "a6", "ê": "e6", "ô": "o6", "ơ": "o7", "ư": "u7", "ă": "a8", "đ": "d9",
    ]
    private static func telexToneKey(_ t: Tone) -> Character? {
        switch t {
        case .acute: return "s"; case .grave: return "f"; case .hook: return "r"
        case .tilde: return "x"; case .dot: return "j"; case .none: return nil
        }
    }
    private static func vniToneKey(_ t: Tone) -> Character? {
        switch t {
        case .acute: return "1"; case .grave: return "2"; case .hook: return "3"
        case .tilde: return "4"; case .dot: return "5"; case .none: return nil
        }
    }
    private static func upperFirst(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + String(s.dropFirst())
    }

    public mutating func feed(_ ch: Character) -> TelexAction {
        if restoreUndo != nil { restoreUndo = nil }
        let utf8 = ch.utf8
        guard utf8.count == 1, let ascii = utf8.first,
              isLetter(ascii) || (vniMode && isDigit(ascii))
                || (bracketVowels && Self.bracketVowel(ascii) != nil) else {
            return .passthrough
        }
        guard rawCount < Self.capacity else { overflowed = true; return .passthrough }

        if rawCount == 0 {
            reopenParked = true
            if retroPending != nil { retroPending = nil }
            wordGlue = pendingGlue
            pendingGlue = 0
        }

        raw[rawCount] = ascii
        rawCount += 1

        if pLiveSpellCheck != liveSpellCheck {
            recomputeFreeze()
            rebuildFrozenAware()
        } else if pProcessed != rawCount - 1
            || pFreeMarking != freeMarking || pSimpleTelex != simpleTelex
            || pQuickTelex != quickTelex || pVniMode != vniMode
            || pConsonantShorthand != consonantShorthand
            || pBracketVowels != bracketVowels {
            rebuildFrozenAware()
        } else {
            parseStep(rawCount - 1)
            pProcessed = rawCount
        }

        var newCount = render()
        markCancelled = pCancelled
        toneCancelAt = pToneCancelAt
        toneCancelSpan = pToneCancelSpan

        if disabledAtCount == Int.max, forceRestoreUpperTone {
            disabledAtCount = 0
            upperToneFrozen = true
            rebuildParseState()
            tonesFolded = false
            newCount = render()
            markCancelled = pCancelled
        toneCancelAt = pToneCancelAt
        toneCancelSpan = pToneCancelSpan
        }

        if liveSpellCheck, disabledAtCount == Int.max, !prefixIsValid(newCount),
           elongationHeadCount(newCount, tone: pTone) <= 0 {
            disabledAtCount = rawCount
            freezeKeepsTone = false
            if eagerRestoreApplies(newCount) {
                disabledAtCount = 0
                rebuildParseState()
                tonesFolded = false
                newCount = render()
                markCancelled = pCancelled
                toneCancelAt = pToneCancelAt
                toneCancelSpan = pToneCancelSpan
            } else if pTone != .none, prefixKeepsTone(rawCount - 1) {
                disabledAtCount = rawCount - 1
                freezeKeepsTone = true
                rebuildParseState()
                tonesFolded = false
                newCount = render()
                markCancelled = pCancelled
                toneCancelAt = pToneCancelAt
                toneCancelSpan = pToneCancelSpan
            } else if pTone != .none {
                pFoldTones = true
                rebuildParseState()
                pFoldTones = false
                tonesFolded = true
                newCount = render()
                markCancelled = pCancelled
                toneCancelAt = pToneCancelAt
                toneCancelSpan = pToneCancelSpan
            } else if pShorthandUsed {
                rebuildParseState()
                tonesFolded = false
                newCount = render()
            }
        }

        if eagerEnglishRestore, disabledAtCount != Int.max, disabledAtCount > 0,
           disabledAtCount < EnglishFreezePrefixes.minLength,
           rawCount == EnglishFreezePrefixes.minLength, eagerRestoreApplies(newCount) {
            disabledAtCount = 0
            rebuildParseState()
            tonesFolded = false
            newCount = render()
            markCancelled = pCancelled
            toneCancelAt = pToneCancelAt
            toneCancelSpan = pToneCancelSpan
        }

        if liveSpellCheck, disabledAtCount != Int.max, !upperToneFrozen,
           rawCount >= 2, raw[rawCount - 1] == raw[rawCount - 2] {
            recomputeFreeze()
            rebuildFrozenAware()
            newCount = render()
            markCancelled = pCancelled
            toneCancelAt = pToneCancelAt
            toneCancelSpan = pToneCancelSpan
        }

        if applyInitialsSplit() {
            newCount = render()
            markCancelled = pCancelled
            toneCancelAt = pToneCancelAt
            toneCancelSpan = pToneCancelSpan
        }

        if newCount == outCount + 1,
           scratch[newCount - 1] == UInt32(ascii),
           commonPrefixLength(scratch, out, upTo: outCount) == outCount {
            copyOut(newCount)
            return .passthrough
        }

        let action = diff(newCount)
        copyOut(newCount)
        return action
    }

    public mutating func backspace() -> TelexAction {
        if restoreUndo != nil { restoreUndo = nil }
        guard rawCount > 0 else {
            if !retroHistory.isEmpty || retroPending != nil { retroClear() }
            return .passthrough
        }
        if overflowed { return .passthrough }

        rebuildFrozenAware()
        _ = render()                             // maps tone-key provenance

        if pCount == 0 {
            rawCount -= 1                        // nothing on screen -> drop one key
        } else {
            let last = pCount - 1
            var w = 0
            for r in 0..<rawCount where rawLetter[r] != last {
                raw[w] = raw[r]; w += 1
            }
            rawCount = w
        }
        if rawCount == 0 { pendingGlue = wordGlue }

        recomputeFreeze()
        rebuildFrozenAware()
        _ = applyInitialsSplit()                 // "LinhPTTx" ⌫ → LinhPTT split again
        let newCount = render()
        markCancelled = pCancelled
        toneCancelAt = pToneCancelAt
        toneCancelSpan = pToneCancelSpan
        let action = diff(newCount)
        copyOut(newCount)
        return action
    }

    private func needsStandaloneWRunRestore() -> Bool {
        guard rawCount >= 3, compositionDiffersFromRaw() else { return false }
        for i in 0..<rawCount where raw[i] | 0x20 != UInt8(ascii: "w") { return false }
        return true
    }

    public mutating func commitBoundary(autoRestore: Bool, boundary: Character? = nil) -> TelexAction {
        defer { resetWord() }
        restoreUndo = nil
        guard rawCount > 0 else { reopenRawCount = 0; reopenOutCount = 0; return .none }
        if overflowed {
            if contextualEnglish { clearEnglishContext() }   // undetermined → Vietnamese
            reopenRawCount = 0; reopenOutCount = 0                 // stale prefix: never re-open
            if !retroHistory.isEmpty || retroPending != nil { retroClear() }
            return .none
        }
        let wantsRestore = outCount > 0
            && (needsStandaloneWRunRestore() || (autoRestore && shouldRestoreRaw(before: boundary)))
        var action: TelexAction = .none
        if wantsRestore, compositionDiffersFromRaw() {
            let limit = min(rawCount, outCount)
            var lcp = 0
            while lcp < limit, UInt32(raw[lcp]) == out[lcp] { lcp += 1 }
            let backspaces = outCount - lcp
            var s = String.UnicodeScalarView()
            s.reserveCapacity(rawCount - lcp)
            for i in lcp..<rawCount { s.append(Unicode.Scalar(raw[i])) }
            action = .replace(backspaces: backspaces, insert: String(s))
        }
        let elongate = !wantsRestore && outCount > 0 && isToneThenATail()
        if elongate { action = .replace(backspaces: 1, insert: elongatedTail()) }
        captureReopen(restored: (wantsRestore && compositionDiffersFromRaw()) || elongate)
        noteCommittedWord(restored: wantsRestore)
        if retroactiveEnglish || !retroHistory.isEmpty { retroRecord(restored: wantsRestore, elongated: elongate) }
        updateContext(restored: wantsRestore)
        return action
    }

    private func isToneThenATail() -> Bool {
        guard teencode, !vniMode, !markCancelled, !overflowed, pCount >= 2, rawCount >= 3,
              lastEffTone != .none else { return false }
        let last = pCount - 1
        guard letters[last].base == UInt8(ascii: "a"), letters[last].mark == .circumflex,
              lowercased(raw[rawCount - 1]) == UInt8(ascii: "a"),
              rawLetter[rawCount - 1] == last,
              outCount == pCount,
              out[outCount - 1] == Tables.applyTone(
                  Tables.markedScalar(base: UInt8(ascii: "a"), mark: .circumflex, upper: letters[last].upper),
                  lastEffTone) else { return false }
        var r = rawCount - 2
        var tones = 0
        while r >= 0, isToneKey(r) { tones += 1; r -= 1 }
        guard tones > 0, r >= 0, lowercased(raw[r]) == UInt8(ascii: "a"), rawLetter[r] == last
        else { return false }
        return isValidHead(pCount, tone: lastEffTone, plainLast: true)
    }

    private func isToneKey(_ r: Int) -> Bool {
        switch lowercased(raw[r]) {
        case UInt8(ascii: "s"), UInt8(ascii: "f"), UInt8(ascii: "r"),
             UInt8(ascii: "x"), UInt8(ascii: "j"): break
        default: return false
        }
        for j in 0..<pToneKeyCount where toneKeys[j] == r { return true }
        return false
    }

    private func elongatedTail() -> String {
        let last = pCount - 1
        let toned = Tables.applyTone(
            Tables.markedScalar(base: UInt8(ascii: "a"), mark: .none, upper: letters[last].upper), lastEffTone)
        var v = String.UnicodeScalarView()
        v.append(Unicode.Scalar(toned)!)
        v.append(Unicode.Scalar(raw[rawCount - 1]))
        return String(v)
    }

    private func composedElongated() -> String {
        var s = String.UnicodeScalarView()
        for i in 0..<(outCount - 1) { s.append(Unicode.Scalar(out[i])!) }
        s.append(contentsOf: elongatedTail().unicodeScalars)
        return String(s)
    }

    private mutating func captureReopen(restored: Bool) {
        guard !restored, rawCount > 0 else { reopenRawCount = 0; reopenOutCount = 0; return }
        for i in 0..<rawCount { reopenRaw[i] = raw[i] }
        for i in 0..<outCount { reopenOut[i] = out[i] }
        reopenRawCount = rawCount
        reopenOutCount = outCount
        reopenParked = false
        reopenPrevEnglish = previousWordEnglish
        reopenCandidate = englishCandidate
        reopenGateBits = previousGateBits
        reopenGlue = wordGlue
        reopenPrevVietnamese = previousWordVietnamese
    }

    public mutating func forgetLastCommit() {
        reopenRawCount = 0
        reopenOutCount = 0
        restoreUndo = nil
        clearGlue()
        if !retroHistory.isEmpty || retroPending != nil { retroClear() }   // text changed under us
    }

    public var canReopenLastCommit: Bool { rawCount == 0 && reopenRawCount > 0 && !reopenParked }

    public var canReopenParkedCommit: Bool { rawCount == 0 && reopenRawCount > 0 && reopenParked }

    public mutating func reopenParkedCommit() -> String? {
        guard canReopenParkedCommit else { return nil }
        reopenParked = false
        return reopenLastCommit()
    }

    public mutating func reopenLastCommit() -> String? {
        guard canReopenLastCommit else { return nil }
        let n = reopenRawCount
        let expected = reopenOutCount
        let prevEnglish = reopenPrevEnglish
        let prevCandidate = reopenCandidate
        let prevGateBits = reopenGateBits
        reset()                                   // consume the snapshot before replaying
        pendingGlue = reopenGlue                  // the first replayed key takes it
        previousWordVietnamese = reopenPrevVietnamese
        previousWordEnglish = prevEnglish         // compose against the word BEFORE this one
        englishCandidate = prevCandidate
        previousGateBits = prevGateBits
        for i in 0..<n { _ = feed(Character(Unicode.Scalar(reopenRaw[i]))) }
        guard rawCount == n, outCount == expected else { reset(); return nil }
        for i in 0..<outCount where out[i] != reopenOut[i] { reset(); return nil }
        return composed
    }

    private func shouldRestoreRaw(before boundary: Character? = nil) -> Bool {
        if shouldRestoreRawBase() { return true }
        if let b = boundary, Self.isApostrophe(b), isContractionStemBeforeApostrophe() { return true }
        return englishByFrequency && frequencyPrefersEnglish()
    }

    static func isApostrophe(_ ch: Character) -> Bool { ch == "'" || ch == "\u{2019}" }

    private func isContractionStemBeforeApostrophe() -> Bool {
        guard compositionDiffersFromRaw(), let w = rawLowerWord() else { return false }
        if EnglishContextWords.contractionStems.contains(w) { return true }
        guard w.count >= 2, w.hasSuffix("n") else { return false }
        return EnglishContextWords.contractionStems.contains(String(w.dropLast()))
    }

    private func shouldRestoreRawBase() -> Bool {
        if initialsSplitAt >= 0 { return false }
        if isListedCapsAcronym() { return true }
        if markCancelled {
            if pShorthandCodaCancelAt >= 0, pShorthandCodaCancelAt < rawCount - 1 { return true }
            if composedIsValidSyllable() { return false }
            if toneCancelSpan > 1 {
                return !composedIsRecognizedEnglish() || rawIsEnglishContextWord()
            }
            if toneCancelAt >= 0, toneCancelAt < rawCount - 1, rawIsEnglishCollision() {
                return true
            }
            if pMarkCancelReachedBack, rawIsEnglishCollision() { return true }
            if isTeencodeKeep() { return false }
            if toneCancelAt < 0, tonesFolded { return true }
            return composedHasDiacritic()
        }
        if englishByFrequency, frequencyKeepsVietnamese() { return false }
        if wordGlue != 0, glueRestores() { return true }
        if inferredCircumflex, rawHasEnglishReading() { return true }
        if pShorthandUsed {
            if rawCount == 1 { return true }                 // a lone f / j
            if composedHasDiacritic(), !composedIsCommonSyllable(), rawHasEnglishReading() { return true }
        }
        if rawIsEnglishCollision(),
           !(collisionPrefersVietnamese && composedIsValidSyllable() && !composedEndsWithK()) { return true }
        if forceRestoreUpperTone || rawIsEnglishException()
            || (!composedIsValidSyllable() && !isTeencodeKeep() && !isVietnameseTypoKeep()
                && !isMissingStopToneKeep() && !isHatInitialismKeep() && !isCapsInitialismKeep()) { return true }
        if isRareAllCapsAcronym() { return true }
        if contextualEnglish, previousWordEnglish,
           rawIsEnglishContextWord(includingRestoreOnly: true)
               || (collisionPrefersVietnamese && rawIsEnglishCollision()),
           predecessorGateAllows() { return true }
        return false
    }

    private func lowerRaw(into buf: UnsafeMutablePointer<UInt8>, limit: Int) -> Bool {
        guard rawCount > 0, rawCount <= limit else { return false }
        for i in 0..<rawCount {
            var b = raw[i]
            if b >= 0x41, b <= 0x5A { b |= 0x20 }
            guard b >= 0x61, b <= 0x7A else { return false }
            buf[i] = b
        }
        return true
    }

    private func rawFrequencyScores() -> (en: UInt8, vn: UInt8)? {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: Self.capacity) { buf in
            guard let p = buf.baseAddress, lowerRaw(into: p, limit: EnglishFrequency.maxWordLength) else { return nil }
            return EnglishFrequency.scores(UnsafeBufferPointer(start: p, count: rawCount), count: rawCount)
        }
    }

    private func frequencyPrefersEnglish() -> Bool {
        guard englishByFrequencyActive, !teencode, !previousWordEnglish, !previousWordVietnamese,
              compositionDiffersFromRaw(), composedIsValidSyllable(),
              let sc = rawFrequencyScores(), sc.vn > 0 else { return false }
        return sc.vn < Self.frequencyVietnameseFloor && Int(sc.en) >= Int(sc.vn) + Int(Self.frequencyMargin)
    }

    private var frequencyRestoredPrevious: RetroWord? {
        guard englishByFrequencyActive, retroGap >= 1, retroGap <= RetroEnglish.maxGap,
              let w = retroHistory.last, w.byFrequency else { return nil }
        return w
    }

    private var frequencyRestoredTwoBack: RetroWord? {
        let n = retroHistory.count
        guard englishByFrequencyActive, n >= 2, retroGap >= 1, retroGap <= RetroEnglish.maxGap,
              retroHistory[n - 2].byFrequency, retroHistory[n - 1].gap > 0,
              !retroHistory[n - 1].english else { return nil }
        return retroHistory[n - 2]
    }

    private func frequencyKeepsVietnamese() -> Bool {
        guard let prev = frequencyRestoredPrevious, composedIsValidSyllable(),
              compositionHasDiacritic() else { return false }
        return frequencyPairEvidence(prev)
    }

    private func frequencyPairEvidence(_ prev: RetroWord, reduplicationOnly: Bool = false) -> Bool {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 4 * Self.capacity + 2) { buf in
            guard let p = buf.baseAddress else { return false }
            var n = 0
            for var b in prev.raw.utf8 {
                guard n < Self.capacity else { return false }
                if b >= 0x41, b <= 0x5A { b |= 0x20 }
                p[n] = b; n += 1
            }
            if n == rawCount {
                var same = true
                for i in 0..<rawCount {
                    var b = raw[i]
                    if b >= 0x41, b <= 0x5A { b |= 0x20 }
                    if b != p[i] { same = false; break }
                }
                if same { return true }
            }
            if reduplicationOnly { return false }
            p[n] = UInt8(ascii: ">"); n += 1
            n = appendComposedTelexKey(p, n)
            return EnglishFrequency.hasPair(UnsafeBufferPointer(start: p, count: n), count: n)
        }
    }

    private func appendComposedTelexKey(_ p: UnsafeMutablePointer<UInt8>, _ start: Int) -> Int {
        var n = start
        for k in 0..<pCount {
            let l = renderLetters[k]
            p[n] = l.base; n += 1
            switch l.mark {
            case .none: break
            case .circumflex: p[n] = l.base; n += 1
            case .breve, .horn: p[n] = UInt8(ascii: "w"); n += 1
            case .bar: p[n] = UInt8(ascii: "d"); n += 1
            }
        }
        switch lastEffTone {
        case .none: break
        case .acute: p[n] = UInt8(ascii: "s"); n += 1
        case .grave: p[n] = UInt8(ascii: "f"); n += 1
        case .hook: p[n] = UInt8(ascii: "r"); n += 1
        case .tilde: p[n] = UInt8(ascii: "x"); n += 1
        case .dot: p[n] = UInt8(ascii: "j"); n += 1
        }
        return n
    }

    private func frequencyFlipDistance(restored: Bool) -> Int {
        guard !restored, composedIsValidSyllable() else { return 0 }
        if let prev = frequencyRestoredPrevious { return frequencyPairEvidence(prev) ? 1 : 0 }
        if compositionHasDiacritic(), let prev = frequencyRestoredTwoBack,
           frequencyPairEvidence(prev, reduplicationOnly: true) { return 2 }
        return 0
    }

    private func glueRestores() -> Bool {
        guard !vniMode, pCount > 0, compositionHasDiacritic() else { return false }
        if wordGlue == 1 {
            for k in 0..<pCount where renderLetters[k].mark != .none { return false }
            return true
        }
        for k in 0..<pCount where renderLetters[k].base == UInt8(ascii: "u")
            && renderLetters[k].mark == .horn && letterCreatedByW(k) { return true }
        return false
    }

    private func isVietnameseTypoKeep() -> Bool {
        guard !vniMode, pCount >= 3, rawCount >= 3 else { return false }
        let last = renderLetters[pCount - 1]
        let prev = renderLetters[pCount - 2]
        guard last.mark == .none, !isVowelAscii(last.base), last.upper == prev.upper else { return false }
        var groups = 0
        var inVowel = false
        for i in 0..<rawCount {
            let v = isVowelAscii(lowercased(raw[i]))
            if v, !inVowel { groups += 1 }
            inVowel = v
        }
        guard groups == 1 else { return false }
        var hasMark = false
        for k in 0..<(pCount - 1) where renderLetters[k].mark != .none {
            if renderLetters[k].mark == .horn, renderLetters[k].base == UInt8(ascii: "u"),
               letterCreatedByW(k) { return false }
            hasMark = true
        }
        guard hasMark, lettersAreCommonSyllable(pCount - 1) else { return false }
        if SyllableValidator.isValidPrefix(composed.lowercased(), teencode: teencode) { return false }
        return !rawHasEnglishReading()
    }

    private func isHatInitialismKeep() -> Bool {
        guard !vniMode, rawCount == 3, pCount == 2, lastEffTone == .none else { return false }
        let up = isUpperAscii(raw[0])
        guard isUpperAscii(raw[1]) == up, isUpperAscii(raw[2]) == up else { return false }
        let v = lowercased(raw[0]), m = lowercased(raw[1]), c = lowercased(raw[2])
        guard isVowelAscii(v), m == v || m == UInt8(ascii: "w") else { return false }
        if m == v { guard v == UInt8(ascii: "a") || v == UInt8(ascii: "e") || v == UInt8(ascii: "o") else { return false } }
        else { guard v == UInt8(ascii: "a") || v == UInt8(ascii: "o") || v == UInt8(ascii: "u") else { return false } }
        guard c >= UInt8(ascii: "a"), c <= UInt8(ascii: "z"), !isVowelAscii(c),
              !Self.hatInitialismExcludedConsonants.contains(c) else { return false }
        let first = renderLetters[0], second = renderLetters[1]
        guard first.base == v, first.mark != .none, second.base == c, second.mark == .none else { return false }
        let key = UInt32(v) << 16 | UInt32(m) << 8 | UInt32(c)
        if Self.hatInitialismEnglish.contains(key) { return false }
        if isListedCapsAcronym() || rawIsEnglishCollision() { return false }
        return !rawHasEnglishReading()
    }

    private func isCapsInitialismKeep() -> Bool {
        guard !vniMode, lastEffTone == .none, pCount >= 2, rawIsAllCapsToken() else { return false }
        var hasMark = false
        for k in 0..<pCount where renderLetters[k].mark != .none {
            if renderLetters[k].mark == .horn, renderLetters[k].base == UInt8(ascii: "u"),
               letterCreatedByW(k) { return false }
            hasMark = true
        }
        guard hasMark else { return false }
        if rawCount == 3 {
            let key = UInt32(lowercased(raw[0])) << 16 | UInt32(lowercased(raw[1])) << 8 | UInt32(lowercased(raw[2]))
            if Self.hatInitialismEnglish.contains(key) { return false }
        }
        if isListedCapsAcronym() || rawIsEnglishCollision() { return false }
        if SyllableValidator.isValidPrefix(composed.lowercased(), teencode: teencode) { return false }
        return !rawHasEnglishReading()
    }

    private static let hatInitialismExcludedConsonants: [UInt8] = Array("fjwzckptgq".utf8)

    private static let hatInitialismEnglish: [UInt32] = [
        "aah", "eel", "ooh", "owl", "awl", "aad", "awb", "awd", "uwb",
    ].map { s in s.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }

    private func rawHasEnglishReading() -> Bool {
        if rawIsEnglishContextWord(includingRestoreOnly: true) || rawIsNeutralLoanword() { return true }
        if let w = rawLowerWord(), EnglishCollisions.words.contains(w) { return true }
        let top = min(rawCount, EnglishFreezePrefixes.maxLength)
        guard top >= EnglishFreezePrefixes.minLength else { return false }
        for n in EnglishFreezePrefixes.minLength...top
        where raw.withUnsafeBufferPointer({ EnglishFreezePrefixes.contains($0, count: n) }) { return true }
        return false
    }

    private func isRareAllCapsAcronym() -> Bool {
        guard !vniMode, rawIsAllCapsToken() else { return false }
        var hasVowel = false
        for k in 0..<pCount where isVowelAscii(renderLetters[k].base) { hasVowel = true; break }
        guard hasVowel, compositionHasDiacritic(), composedIsValidSyllable() else { return false }
        if lastEffTone != .none, !isToneKey(rawCount - 1), !(rawCount >= 3 && rawIsDictionaryWord()) {
            return false
        }
        if rawCount >= 4, !rawIsDictionaryWord() { return false }
        return !composedIsCommonSyllable()
    }

    private func rawIsDictionaryWord() -> Bool {
        guard let w = rawLowerWord() else { return false }
        return EnglishCollisions.words.contains(w) || EnglishContextWords.words.contains(w)
    }

    private func isListedCapsAcronym() -> Bool {
        guard !vniMode, rawCount >= 3, rawCount <= 5, isUpperAscii(raw[0]), rawIsAllCapsToken(),
              compositionDiffersFromRaw(), let w = rawLowerWord() else { return false }
        return EnglishContextWords.capsAcronyms.contains(w)
    }

    private func rawIsAllCapsToken() -> Bool {
        guard rawCount >= 2 else { return false }
        for i in 0..<rawCount where !isUpperAscii(raw[i]) { return false }
        return pCount + (lastEffTone == .none ? 0 : 1) >= 2
    }

    private func composedIsCommonSyllable() -> Bool { lettersAreCommonSyllable(pCount) }

    private func isMissingStopToneKeep() -> Bool {
        guard !vniMode, !pShorthandUsed, lastEffTone == .none, pCount >= 2, rawCount >= 4 else { return false }
        let last = renderLetters[pCount - 1]
        let prev = renderLetters[pCount - 2]
        guard last.mark == .none, last.upper == prev.upper else { return false }
        let c = last.base
        let stop = c == UInt8(ascii: "p") || c == UInt8(ascii: "t") || c == UInt8(ascii: "c")
            || (c == UInt8(ascii: "h") && prev.base == UInt8(ascii: "c") && prev.mark == .none)
        guard stop else { return false }
        var remarked = false
        for k in 0..<pCount {
            let b = renderLetters[k].base
            if renderLetters[k].mark == .none || (b != UInt8(ascii: "a") && b != UInt8(ascii: "o")) { continue }
            var same = 0
            var w = false
            for i in 0..<rawCount {
                let r = lowercased(raw[i])
                if r == b { same += 1 } else if r == UInt8(ascii: "w"), same > 0 { w = true }   // w ON the vowel
            }
            if same >= 2, w { remarked = true; break }
        }
        guard remarked else { return false }
        guard lettersPlusToneAreCommon(UInt8(ascii: "s")) || lettersPlusToneAreCommon(UInt8(ascii: "j")) else { return false }
        return !rawIsEnglishCollision() && !rawHasEnglishReading()
    }

    private func lettersPlusToneAreCommon(_ tone: UInt8) -> Bool {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 2 * Self.capacity + 1) { buf in
            var n = 0
            for k in 0..<pCount {
                let l = renderLetters[k]
                buf[n] = lowercased(l.base); n += 1
                switch l.mark {
                case .none: break
                case .circumflex: buf[n] = lowercased(l.base); n += 1
                case .breve, .horn: buf[n] = UInt8(ascii: "w"); n += 1
                case .bar: buf[n] = UInt8(ascii: "d"); n += 1
                }
            }
            buf[n] = tone; n += 1
            return CommonSyllables.contains(buf, count: n)
        }
    }

    private func lettersAreCommonSyllable(_ count: Int) -> Bool {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 2 * Self.capacity + 1) { buf in
            var n = 0
            for k in 0..<count {
                let l = renderLetters[k]
                buf[n] = l.base; n += 1
                switch l.mark {
                case .none: break
                case .circumflex: buf[n] = l.base; n += 1
                case .breve, .horn: buf[n] = UInt8(ascii: "w"); n += 1
                case .bar: buf[n] = UInt8(ascii: "d"); n += 1
                }
            }
            switch lastEffTone {
            case .none: break
            case .acute: buf[n] = UInt8(ascii: "s"); n += 1
            case .grave: buf[n] = UInt8(ascii: "f"); n += 1
            case .hook: buf[n] = UInt8(ascii: "r"); n += 1
            case .tilde: buf[n] = UInt8(ascii: "x"); n += 1
            case .dot: buf[n] = UInt8(ascii: "j"); n += 1
            }
            return CommonSyllables.contains(buf, count: n)
        }
    }

    private func predecessorGateAllows() -> Bool {
        guard let w = rawLowerWord(), let i = EnglishContextWords.gateIndex(of: w) else { return true }
        return previousGateBits & (UInt8(1) << UInt8(i)) != 0
    }

    private func lowerLetters(ofRaw n: Int) -> String? {
        for i in 0..<n {
            var b = raw[i]
            if b >= UInt8(ascii: "A"), b <= UInt8(ascii: "Z") { b |= 0x20 }
            guard b >= UInt8(ascii: "a"), b <= UInt8(ascii: "z") else { return nil }
        }
        return raw.withUnsafeBufferPointer { src in
            String(unsafeUninitializedCapacity: n) { dst in
                for i in 0..<n { dst[i] = src[i] | 0x20 }
                return n
            }
        }
    }

    private func rawLowerWord() -> String? {
        guard rawCount > 0, rawCount <= EnglishContextWords.maxLength else { return nil }
        return lowerLetters(ofRaw: rawCount)
    }

    private func composedEndsWithK() -> Bool {
        pCount > 0 && letters[pCount - 1].base == UInt8(ascii: "k")
    }

    private func composedHasDiacritic() -> Bool {
        if pTone != .none { return true }
        for k in 0..<pCount where letters[k].mark != .none { return true }
        return false
    }

    private func composedIsRecognizedEnglish() -> Bool {
        guard outCount >= 2, outCount <= 12 else { return false }
        var v = String.UnicodeScalarView()
        v.reserveCapacity(outCount)
        for i in 0..<outCount {
            var b = out[i]
            if b >= 0x41, b <= 0x5A { b |= 0x20 }
            guard b >= 0x61, b <= 0x7A else { return false }   // non-ascii ⇒ not English
            v.append(Unicode.Scalar(b)!)
        }
        let w = String(v)
        return EnglishCollisions.words.contains(w) || EnglishContextWords.words.contains(w)
    }

    enum WordContext { case englishFunction, english, vietnamese, neutral }
    private func isRecognizedEnglish() -> Bool {
        rawIsEnglishContextWord() || rawIsEnglishCollision() || rawIsEnglishException()
    }
    private func classifyWordContext(restored: Bool) -> WordContext {
        if !restored, compositionHasDiacritic() {
            return previousWordEnglish && rawIsRunKeeper() ? .neutral : .vietnamese
        }
        if isRecognizedEnglish() {                              // "he", "the", collisions
            return rawIsFunctionWord() ? .englishFunction : .english
        }
        if let word = composedAsciiWord(),
           EnglishContextWords.words.contains(word)
            || EnglishCollisions.words.contains(word)
            || EnglishContextWords.neutralLoanwords.contains(word) {
            if EnglishContextWords.neutralLoanwords.contains(word) { return .neutral }
            return EnglishContextWords.functionWords.contains(word) ? .englishFunction : .english
        }
        if rawIsNeutralLoanword() || rawIsEnglishContextWord(includingRestoreOnly: true)
            || rawIsContractionTail() {
            return .neutral
        }
        if !restored, SyllableValidator.isValidSyllable(composed.lowercased(), teencode: teencode) { return .vietnamese }
        if rawCount <= 2 { return .neutral }
        if rawIsAllCapsToken() { return .neutral }
        return .english
    }

    private func rawIsNeutralLoanword() -> Bool {
        guard rawCount > 0, rawCount <= EnglishContextWords.maxLength else { return false }
        guard let w = lowerLetters(ofRaw: rawCount) else { return false }
        return EnglishContextWords.neutralLoanwords.contains(w)
    }

    private func rawIsFunctionWord() -> Bool {
        guard let w = rawLowerWord() else { return false }
        return EnglishContextWords.functionWords.contains(w)
    }

    private func rawIsRunKeeper() -> Bool {
        guard let w = rawLowerWord() else { return false }
        return EnglishContextWords.runKeepers.contains(w)
    }

    private func rawIsContractionTail() -> Bool {
        guard rawCount <= 2, let w = rawLowerWord() else { return false }
        return EnglishContextWords.contractionTails.contains(w)
    }

    private mutating func updateContext(restored: Bool) {
        guard contextualEnglish, rawCount > 0 else { return }
        switch classifyWordContext(restored: restored) {
        case .englishFunction: previousWordEnglish = true; englishCandidate = false
        case .english:         foldEnglishContentWord()
        case .vietnamese:      clearEnglishContext(); previousWordVietnamese = true; return
        case .neutral:         break                  // loanword/foreign: preserve
        }
        if previousWordEnglish { previousWordVietnamese = false }     // a run opened (one loanword does not)
        previousGateBits = rawLowerWord().map(EnglishContextWords.predecessorBits(of:)) ?? 0
    }

    private mutating func foldEnglishContentWord() {
        if previousWordEnglish { return }
        if englishCandidate { previousWordEnglish = true; englishCandidate = false } else { englishCandidate = true }
    }

    private func rawIsEnglishContextWord(includingRestoreOnly: Bool = false) -> Bool {
        guard rawCount > 0, rawCount <= EnglishContextWords.maxLength else { return false }
        guard let w = lowerLetters(ofRaw: rawCount) else { return false }
        if EnglishContextWords.words.contains(w) { return true }
        return includingRestoreOnly && EnglishContextWords.restoreOnly.contains(w)
    }

    public mutating func resetContext() {
        clearEnglishContext()
        previousWordVietnamese = false
        clearGlue()          // "_" ⌫ vaf: the separator is gone too → "và"
        if !retroHistory.isEmpty || retroPending != nil { retroClear() }
    }

    public mutating func noteBoundaryCharacter(_ ch: Character) {
        noteGlue(ch)
        if previousWordVietnamese, ch == "." || ch == "!" || ch == "?" || ch == "\n" || ch == "\r" {
            previousWordVietnamese = false
        }
        guard retroactiveEnglish || !retroHistory.isEmpty || retroPending != nil else { return }
        guard retroactiveEnglishActive, rawCount == 0, ch.unicodeScalars.count == 1,
              let sc = ch.unicodeScalars.first, sc.value <= 0xFFFF else { retroClear(); return }
        if let p = retroPending {
            retroPending = RetroCorrection(backspaces: p.backspaces + 1,
                                           expected: p.expected + String(ch),
                                           insert: p.insert + String(ch), words: p.words,
                                           flipBack: p.flipBack)
        }
        if ch == " " {
            retroGap += 1
        } else {
            retroHistory.removeAll(keepingCapacity: true)
            retroPendingPicks.removeAll()
            retroGap = 0
        }
    }

    private mutating func noteGlue(_ ch: Character) {
        let first = !noteSinceWord
        noteSinceWord = true
        guard let a = ch.asciiValue else { pendingGlue = 0; return }
        switch a {
        case UInt8(ascii: "_"):
            pendingGlue = 1
        case UInt8(ascii: "."), UInt8(ascii: "/"):
            pendingGlue = first && lastWordKind == 2 ? 1 : 0
        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            pendingGlue = 2
        default:
            pendingGlue = 0
        }
    }

    private mutating func clearGlue() {
        lastWordKind = 0
        noteSinceWord = true
        pendingGlue = 0
    }

    private mutating func noteCommittedWord(restored: Bool) {
        guard rawCount > 0 else { return }
        let keptVietnamese = !restored && (compositionHasDiacritic() || composedIsValidSyllable())
        lastWordKind = keptVietnamese || isUpperAscii(raw[0]) || wordGlue == 2 ? 1 : 2
        noteSinceWord = false
        pendingGlue = 0
        if restored, wordGlue == 0, compositionDiffersFromRaw(), compositionHasDiacritic(),
           composedIsValidSyllable() || isTeencodeKeep() {
            restoreUndo = RestoreUndo(restored: rawKeystrokes, vietnamese: composed)
        }
    }

    public mutating func takeRestoreUndo() -> RestoreUndo? {
        let u = restoreUndo
        restoreUndo = nil
        return u
    }

    public var pendingRestoreUndo: RestoreUndo? { restoreUndo }

    public mutating func restoreUndoApplied() {
        reset()
        clearEnglishContext()
    }

    public mutating func takeRetroCorrection() -> RetroCorrection? {
        guard let c = retroPending else { return nil }
        retroPending = nil
        for i in retroPendingPicks where i < retroHistory.count {
            if c.flipBack {
                retroHistory[i].shown = retroHistory[i].alt
                retroHistory[i].english = false
                retroHistory[i].byFrequency = false
            } else {
                retroHistory[i].shown = retroHistory[i].raw
                retroHistory[i].english = true
                retroHistory[i].candidate = false
            }
        }
        retroPendingPicks.removeAll()
        return c
    }

    public var pendingRetroCorrection: RetroCorrection? { retroPending }

    private mutating func retroClear() {
        retroHistory.removeAll()
        retroPendingPicks.removeAll()
        retroPending = nil
        retroGap = 0
    }

    private mutating func retroRecord(restored: Bool, elongated: Bool) {
        retroPending = nil
        retroPendingPicks.removeAll()
        guard retroactiveEnglishActive, rawCount > 0 else { retroClear(); return }
        let rawText = rawKeystrokes
        let shown = restored ? rawText : (elongated ? composedElongated() : composed)
        var byFrequency = false, flipBack = 0
        if englishByFrequency {
            byFrequency = restored && !elongated && !shouldRestoreRawBase() && !needsStandaloneWRunRestore()
                && frequencyPrefersEnglish()
            flipBack = elongated ? 0 : frequencyFlipDistance(restored: restored)
        }
        let ascii = shown.unicodeScalars.allSatisfy { $0.isASCII }
        let kind = classifyWordContext(restored: restored)
        let lower = rawLowerWord()
        let english = ascii && (kind == .english || kind == .englishFunction
                                || (rawCount == 1 && raw[0] | 0x20 == UInt8(ascii: "a")))
        let candidate = !ascii && !restored && !elongated && rawCount >= 2
            && (lower.map(RetroEnglish.isCandidateRaw) ?? false)
        let gap = (!retroHistory.isEmpty && retroGap >= 1 && retroGap <= RetroEnglish.maxGap) ? retroGap : 0
        let leftNonEnglish = gap > 0 && !(retroHistory.last?.english ?? true)
        if retroHistory.count >= RetroEnglish.historyCapacity { retroHistory.removeFirst() }
        let gateBit: UInt8 = lower.flatMap(EnglishContextWords.gateIndex(of:)).map { UInt8(1) << UInt8($0) } ?? 0
        let strong = english && kind == .english && (lower.map(RetroEnglish.isStrongRaw) ?? false)
        retroHistory.append(RetroWord(raw: rawText, shown: shown, english: english, candidate: candidate,
                                      cls: lower.map(RetroEnglish.classBits) ?? 0, gap: gap,
                                      leftNonEnglish: leftNonEnglish, gateBit: gateBit,
                                      predBits: lower.map(EnglishContextWords.predecessorBits(of:)) ?? 0,
                                      strong: strong, byFrequency: byFrequency,
                                      alt: byFrequency ? composed : ""))
        retroGap = 0
        if flipBack > 0, retroHistory.count > flipBack, retroHistory[retroHistory.count - 1 - flipBack].byFrequency {
            let picks = [retroHistory.count - 1 - flipBack]
            if let c = RetroEnglish.correction(retroHistory, picks, flipBack: true) {
                retroPending = c
                retroPendingPicks = picks
            }
            return
        }
        guard english, let picks = RetroEnglish.plan(retroHistory),
              let c = RetroEnglish.correction(retroHistory, picks) else { return }
        retroPending = c
        retroPendingPicks = picks
    }

    var debugRetroHistory: [RetroWord] { retroHistory }

    private mutating func clearEnglishContext() {
        previousWordEnglish = false
        englishCandidate = false
        previousGateBits = 0
    }

    public mutating func noteExternalWord(english: Bool) { noteExternalWord(nil, english: english) }

    public mutating func noteExternalWord(_ word: String?, english: Bool) {
        guard contextualEnglish else { return }
        guard english else { clearEnglishContext(); return }
        let w = word?.lowercased()
        if let w, EnglishContextWords.functionWords.contains(w) {
            previousWordEnglish = true; englishCandidate = false
        } else {
            foldEnglishContentWord()
        }
        previousGateBits = w.map(EnglishContextWords.predecessorBits(of:)) ?? 0
    }

    public mutating func commitText(autoRestore: Bool, boundary: Character? = nil) -> String {
        defer { resetWord() }
        restoreUndo = nil
        if overflowed {
            if contextualEnglish { clearEnglishContext() }
            reopenRawCount = 0; reopenOutCount = 0                 // stale prefix: never re-open
            if !retroHistory.isEmpty || retroPending != nil { retroClear() }
            return composed
        }
        let wantsRestore = outCount > 0
            && (needsStandaloneWRunRestore() || (autoRestore && shouldRestoreRaw(before: boundary)))
        let elongate = !wantsRestore && outCount > 0 && isToneThenATail()
        let text = wantsRestore ? rawKeystrokes : (elongate ? composedElongated() : composed)
        captureReopen(restored: (wantsRestore && compositionDiffersFromRaw()) || elongate)
        noteCommittedWord(restored: wantsRestore)
        if retroactiveEnglish || !retroHistory.isEmpty { retroRecord(restored: wantsRestore, elongated: elongate) }
        updateContext(restored: wantsRestore)
        return text
    }

    public func peekCommitText(autoRestore: Bool, boundary: Character? = nil) -> String {
        if overflowed { return composed }
        if outCount > 0, needsStandaloneWRunRestore() {
            return rawKeystrokes
        }
        if autoRestore, outCount > 0, shouldRestoreRaw(before: boundary) {
            return rawKeystrokes
        }
        if outCount > 0, isToneThenATail() { return composedElongated() }
        return composed
    }

    private static let englishExceptions: [[UInt8]] = [
        Array("was".utf8), Array("wow".utf8),
        Array("yes".utf8),   // "ýe" slips through the validator as a syllable
        Array("queue".utf8), // "quêu" passes the validator but is no Vietnamese word
        Array("away".utf8),  // aw+a swaps ă→â (issue #149): "away" would commit "ây"
    ]
    private func rawIsEnglishCollision() -> Bool {
        guard englishWordRestore else { return false }
        guard rawCount >= 2, rawCount <= 12 else { return false }
        guard compositionDiffersFromRaw() else { return false }   // untouched words can't collide
        if (raw[0] | 0x20) == UInt8(ascii: "w") {
            let wTransformed = pCount > 0 && renderLetters[0].base == UInt8(ascii: "u")
                && renderLetters[0].mark == .horn
            if !wTransformed { return false }
        }
        guard let w = lowerLetters(ofRaw: rawCount) else { return false }
        return EnglishCollisions.words.contains(w)
    }

    private func rawIsEnglishException() -> Bool {
        guard pCount > 0 else { return false }
        let wTransformed = renderLetters[0].base == UInt8(ascii: "u")
            && renderLetters[0].mark == .horn
        outer: for word in Self.englishExceptions {
            guard word.count == rawCount else { continue }
            if word[0] == UInt8(ascii: "w"), !wTransformed { continue }
            for i in 0..<rawCount where lowercased(raw[i]) != word[i] { continue outer }
            return true
        }
        return false
    }

    private func teencodeOnset() -> (canonical: [UInt8], skip: Int)? {
        guard teencode, pCount >= 2, renderLetters[0].mark == .none else { return nil }
        switch renderLetters[0].base {
        case UInt8(ascii: "w"): return ([UInt8(ascii: "q"), UInt8(ascii: "u")], 1)
        case UInt8(ascii: "z"): return ([UInt8(ascii: "d")], 1)
        case UInt8(ascii: "f") where vniMode:
            return ([UInt8(ascii: "p"), UInt8(ascii: "h")], 1)
        case UInt8(ascii: "d")
            where pCount >= 3 && renderLetters[1].base == UInt8(ascii: "z")
               && renderLetters[1].mark == .none:
            return ([UInt8(ascii: "d")], 2)
        default: return nil
        }
    }

    private func isAbbreviationPrefix(upper: Bool) -> Bool {
        guard pCount > 0 else { return false }
        for k in 0..<pCount {
            let l = letters[k]
            if Self.isAbbreviationVowel(l.base) || l.upper != upper { return false }
        }
        return true
    }

    private static func isAbbreviationVowel(_ base: UInt8) -> Bool {
        base != UInt8(ascii: "y") && isVowelAscii(base)
    }

    private mutating func abbreviationDoublerException(lower: UInt8, upper: Bool) -> Bool {
        !pVniMode && lower == UInt8(ascii: "d")
            && (isAbbreviationPrefix(upper: upper) || isCapsInitialismDoubler(upper: upper))
    }

    private static let englishOnsetClusters: [UInt32] = [
        "bl", "br", "ch", "chr", "cl", "cr", "dr", "dw", "fl", "fr", "gh", "gl", "gn", "gr", "kl",
        "kn", "kr", "ph", "phr", "pl", "pr", "ps", "rh", "sc", "sch", "scr", "sh", "shr", "sk",
        "skr", "sl", "sm", "sn", "sp", "sph", "spl", "spr", "sq", "st", "str", "sv", "sw", "th",
        "thr", "tr", "ts", "tw", "wh", "wr", "zh", "schw", "schl", "schm", "schn",
    ].map { s in s.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }

    private mutating func capsInitialismVowelMark(_ at: Int, lower: UInt8, upper: Bool) -> Bool {
        guard !pVniMode, upper, pCount >= 3 else { return false }
        let i = pCount - 1
        let p = letters[i]
        var onset: UInt32 = 0
        for k in 0..<i {
            let l = letters[k]
            if !l.upper || isVowelAscii(l.base) { return false }
            onset = onset << 8 | UInt32(l.base)
        }
        if i <= 4, Self.englishOnsetClusters.contains(onset) { return false }
        let want: Mark
        if lower == p.base, lower == UInt8(ascii: "a") || lower == UInt8(ascii: "e") || lower == UInt8(ascii: "o") {
            want = .circumflex
        } else if lower == UInt8(ascii: "w"), p.base == UInt8(ascii: "a") {
            want = .breve
        } else if lower == UInt8(ascii: "w"), p.base == UInt8(ascii: "o") || p.base == UInt8(ascii: "u") {
            want = .horn
        } else { return false }
        if p.mark == .none {
            letters[i].mark = want; rawLetter[at] = i
            return true
        }
        if p.mark == want, at > 0, rawLetter[at - 1] == i, lowercased(raw[at - 1]) == lower {
            letters[i].mark = .none
            pCancelled = true
            appendLetter(base: lower, mark: .none, upper: upper)
            rawLetter[at] = pCount - 1
            return true
        }
        return false
    }

    private func isCapsInitialismDoubler(upper: Bool) -> Bool {
        guard upper, pCount >= 2 else { return false }
        let d = letters[pCount - 1], before = letters[pCount - 2]
        guard d.base == UInt8(ascii: "d"), d.mark == .none,
              !Self.isAbbreviationVowel(before.base) else { return false }
        for k in 0..<pCount where !letters[k].upper { return false }
        return true
    }

    private func composedIsValidSyllable() -> Bool {
        if pCount >= 1, lastEffTone == .none,
           renderLetters[0].base == UInt8(ascii: "d"), renderLetters[0].mark == .bar {
            var bareConsonantsOnly = true
            for k in 1..<pCount {
                let l = renderLetters[k]
                if l.mark != .none || isVowelAscii(l.base) { bareConsonantsOnly = false; break }
            }
            if bareConsonantsOnly { return true }
        }
        if lastEffTone == .none, rawCount >= 2 {
            var sameCase = true
            let firstIsUpper = isUpperAscii(raw[0])
            for i in 0..<rawCount where isUpperAscii(raw[i]) != firstIsUpper {
                sameCase = false
                break
            }
            if sameCase {
                var hasBar = false
                var onlyBar = true
                var sawVowel = false
                var afterConsonant = false
                for k in 0..<pCount {
                    let l = renderLetters[k]
                    if Self.isAbbreviationVowel(l.base) {
                        if !firstIsUpper || hasBar || l.mark != .none { onlyBar = false; break }
                        sawVowel = true; afterConsonant = false
                        continue
                    }
                    if l.base == UInt8(ascii: "d"), l.mark == .bar {
                        if sawVowel, !hasBar, !afterConsonant { onlyBar = false; break }
                        hasBar = true
                    } else if l.mark != .none { onlyBar = false; break }
                    afterConsonant = true
                }
                if hasBar, onlyBar { return true }
            }
        }
        return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: Self.capacity + 1) { buf in
            let stacksTeencodeRime = pCount >= 3
                && renderLetters[pCount - 2].base == UInt8(ascii: "i")
                && renderLetters[pCount - 2].mark == .none
                && renderLetters[pCount - 1].base == UInt8(ascii: "e")
                && renderLetters[pCount - 1].mark == .none
                && teencodeOnset().map { $0.skip == pCount - 2 } ?? false
            if !stacksTeencodeRime, pCount < Self.capacity - 1, let (canon, skip) = teencodeOnset() {
                var n = 0
                for c in canon { buf[n] = Tables.letterClass(base: c, mark: .none); n += 1 }
                for k in skip..<pCount {
                    buf[n] = Tables.letterClass(base: renderLetters[k].base,
                                                mark: renderLetters[k].mark)
                    n += 1
                }
                if SyllableValidator.isValidSyllable(classes: buf, count: n,
                                                     tone: lastEffTone, teencode: teencode) { return true }
            }
            for k in 0..<pCount {
                buf[k] = Tables.letterClass(base: renderLetters[k].base,
                                            mark: renderLetters[k].mark)
            }
            return SyllableValidator.isValidSyllable(classes: buf, count: pCount,
                                                     tone: lastEffTone, teencode: teencode)
        }
    }

    private func elongationHeadCount(_ count: Int, tone: Tone) -> Int {
        let minRun = 3
        guard count >= minRun + 1 else { return -1 }
        let last = renderLetters[count - 1]
        for j in (count - minRun)..<(count - 1) {
            guard renderLetters[j].base == last.base,
                  renderLetters[j].mark == last.mark else { return -1 }
        }
        var runStart = count - minRun
        while runStart > 0,
              renderLetters[runStart - 1].base == last.base,
              renderLetters[runStart - 1].mark == last.mark { runStart -= 1 }
        if runStart < 1 { runStart = 1 }          // the head needs at least one letter
        var k = runStart
        while k <= count - minRun {               // tail length ≥ minRun
            if isValidHead(k, tone: tone) { return k }
            k += 1
        }
        return -1
    }

    private func isValidHead(_ k: Int, tone: Tone, plainLast: Bool = false) -> Bool {
        guard k >= 1, k <= Self.capacity else { return false }
        func mark(_ j: Int) -> Mark { plainLast && j == k - 1 ? .none : renderLetters[j].mark }
        var t = tone
        if t == .grave || t == .hook || t == .tilde, hasStopCoda(k),
           !(t == .grave && isUkRime(k)) { t = .none }     // lockstep với render path
        return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: Self.capacity + 1) { buf in
            if let (canon, skip) = teencodeOnset(), skip < k {
                var n = 0
                for c in canon { buf[n] = Tables.letterClass(base: c, mark: .none); n += 1 }
                for j in skip..<k {
                    buf[n] = Tables.letterClass(base: renderLetters[j].base, mark: mark(j))
                    n += 1
                }
                if SyllableValidator.isValidSyllable(classes: buf, count: n, tone: t, teencode: teencode) { return true }
            }
            for j in 0..<k {
                buf[j] = Tables.letterClass(base: renderLetters[j].base, mark: mark(j))
            }
            return SyllableValidator.isValidSyllable(classes: buf, count: k, tone: t, teencode: teencode)
        }
    }

    private func isTeencodeKeep() -> Bool {
        elongationHeadCount(pCount, tone: lastEffTone) > 0
    }

    private func compositionDiffersFromRaw() -> Bool {
        if outCount != rawCount { return true }
        for i in 0..<outCount where out[i] != UInt32(raw[i]) { return true }
        return false
    }

    private func compositionHasDiacritic() -> Bool {
        for i in 0..<outCount where out[i] > 127 { return true }
        return false
    }

    private func composedAsciiWord() -> String? {
        guard outCount > 0, outCount <= EnglishContextWords.maxLength else { return nil }
        var v = String.UnicodeScalarView()
        v.reserveCapacity(outCount)
        for i in 0..<outCount {
            var c = out[i]
            if c > 127 { return nil }
            if c >= UInt32(UInt8(ascii: "A")), c <= UInt32(UInt8(ascii: "Z")) { c |= 0x20 }
            guard c >= UInt32(UInt8(ascii: "a")), c <= UInt32(UInt8(ascii: "z")),
                  let scalar = Unicode.Scalar(c) else { return nil }
            v.append(scalar)
        }
        return String(v)
    }

    private var forceRestoreUpperTone: Bool { upperToneKey }

    @inline(__always)
    private func letterCreatedByW(_ idx: Int) -> Bool {
        for i in 0..<rawCount where rawLetter[i] == idx {
            return raw[i] == UInt8(ascii: "w") || raw[i] == UInt8(ascii: "W")
        }
        return false
    }

    @inline(__always)
    private mutating func uaUuPredecessorAllowsRetarget(_ pred: Int) -> Bool {
        let m = letters[pred].mark
        return m == .none || (m == .horn && !letterCreatedByW(pred))
    }

    @inline(__always)
    private mutating func hasLowercaseBefore(_ at: Int) -> Bool {
        for i in 0..<at where raw[i] >= UInt8(ascii: "a") && raw[i] <= UInt8(ascii: "z") {
            return true
        }
        return false
    }

    static let initialsMin = 2
    static let initialsMax = 4

    private func initialsSplitPoint() -> Int {
        guard rawCount >= 1 + Self.initialsMin, isUpperAscii(raw[0]),
              isUpperAscii(raw[rawCount - 1]) else { return -1 }
        var s = rawCount
        while s > 0, isUpperAscii(raw[s - 1]) { s -= 1 }
        let n = rawCount - s
        guard s >= 2, n >= Self.initialsMin, n <= Self.initialsMax else { return -1 }
        var hasLower = false
        for i in 1..<s {
            let c = raw[i]
            if c >= UInt8(ascii: "a"), c <= UInt8(ascii: "z") { hasLower = true; continue }
            if vniMode, isDigit(c) { continue }
            if !vniMode, i == 1, c == UInt8(ascii: "D"), raw[0] == UInt8(ascii: "D") { continue }
            return -1
        }
        guard hasLower, !runIsCodeAcronym(s) else { return -1 }
        return s
    }

    private func runIsCodeAcronym(_ s: Int) -> Bool {
        var v = String.UnicodeScalarView()
        for i in s..<rawCount { v.append(Unicode.Scalar(lowercased(raw[i]))) }
        return EnglishContextWords.codeAcronyms.contains(String(v))
    }

    private mutating func headIsInitialsSyllable(_ s: Int) -> Bool {
        let full = rawCount
        let savedDisabled = disabledAtCount
        let savedKeep = freezeKeepsTone
        rawCount = s
        disabledAtCount = Int.max
        freezeKeepsTone = false
        rebuildParseState()
        _ = render()
        var ok = !pCancelled
        if ok {
            var transformed = lastEffTone != .none
            for k in 0..<pCount where renderLetters[k].mark != .none { transformed = true; break }
            ok = transformed && composedIsValidSyllable() && !rawHeadIsEnglish(s)
        }
        rawCount = full
        disabledAtCount = savedDisabled
        freezeKeepsTone = savedKeep
        if !ok { rebuildFrozenAware() }      // the caller rebuilds itself when it splits
        return ok
    }

    private func rawHeadIsEnglish(_ s: Int) -> Bool {
        guard englishWordRestore, s <= EnglishContextWords.maxLength else { return false }
        var v = String.UnicodeScalarView()
        v.reserveCapacity(s)
        for i in 0..<s {
            let b = lowercased(raw[i])
            guard b >= UInt8(ascii: "a"), b <= UInt8(ascii: "z") else { return false }
            v.append(Unicode.Scalar(b))
        }
        let w = String(v)
        if EnglishCollisions.words.contains(w) || EnglishContextWords.words.contains(w) { return true }
        for e in Self.englishExceptions where e.count == s && String(decoding: e, as: UTF8.self) == w {
            return true
        }
        return false
    }

    private mutating func applyInitialsSplit() -> Bool {
        let s = initialsSplitPoint()
        if s >= 0 {
            if initialsSplitAt == s, disabledAtCount == s, freezeKeepsTone { return false }
            if headIsInitialsSyllable(s) {
                initialsSplitAt = s
                disabledAtCount = s
                freezeKeepsTone = true
                upperToneFrozen = false
                rebuildParseState()
                tonesFolded = false
                return true
            }
            if initialsSplitAt >= 0 {
                recomputeFreeze()
                rebuildFrozenAware()
            }
            return true
        }
        if initialsSplitAt >= 0 {
            recomputeFreeze()                    // clears initialsSplitAt
            rebuildFrozenAware()
            return true
        }
        return false
    }

    public mutating func reset() {
        if rawCount > 0 { clearEnglishContext(); previousWordVietnamese = true }
        resetWord()
        reopenRawCount = 0
        reopenOutCount = 0
        restoreUndo = nil
        clearGlue()
        if !retroHistory.isEmpty || retroPending != nil { retroClear() }   // caret moved / text unknown
    }

    private mutating func resetWord() {
        rawCount = 0
        outCount = 0
        markCancelled = false
        toneCancelAt = -1
        toneCancelSpan = 0
        upperToneKey = false
        upperToneFrozen = false
        initialsSplitAt = -1
        wordGlue = 0
        overflowed = false
        disabledAtCount = Int.max
        tonesFolded = false
        freezeKeepsTone = false
        pFreezeLetters = -1
        pCount = 0
        pTone = .none
        pToneKeyCount = 0
        pCancelled = false
        pToneCancelAt = -1
        pToneCancelSpan = 0
        pMarkCancelReachedBack = false
        pProcessed = 0
        pShorthandAt = -1
        pShorthandUsed = false
        pShorthandCodaCancelAt = -1
        pShorthandLoneW = false
        pShorthandWU = false
    }

    private mutating func prefixIsValid(_ n: Int) -> Bool {
        if pShorthandLoneW, n == 1 { return true }
        var out = 0
        var start = 0
        if teencode, n >= 1, letters[0].mark == .none, n < Self.capacity - 1 {
            switch letters[0].base {
            case UInt8(ascii: "w"):
                basesScratch[0] = UInt8(ascii: "q"); basesScratch[1] = UInt8(ascii: "u")
                out = 2; start = 1
            case UInt8(ascii: "z"):
                basesScratch[0] = UInt8(ascii: "d"); out = 1; start = 1
            case UInt8(ascii: "f") where vniMode:
                basesScratch[0] = UInt8(ascii: "p"); basesScratch[1] = UInt8(ascii: "h")
                out = 2; start = 1
            case UInt8(ascii: "d")
                where n >= 2 && letters[1].base == UInt8(ascii: "z") && letters[1].mark == .none:
                basesScratch[0] = UInt8(ascii: "d"); out = 1; start = 2
            default: break
            }
        }
        for k in start..<n {
            basesScratch[out] = letters[k].base | (letters[k].mark != .none ? 0x80 : 0)
            out += 1
        }
        return SyllableValidator.isValidPrefix(bases: basesScratch, count: out, teencode: teencode)
    }

    private func eagerRestoreApplies(_ n: Int) -> Bool {
        guard eagerEnglishRestore, !vniMode, !pCancelled,
              rawCount >= EnglishFreezePrefixes.minLength,
              rawCount <= EnglishFreezePrefixes.maxLength else { return false }
        var differs = n != rawCount
        if !differs {
            for i in 0..<n where scratch[i] != UInt32(raw[i]) { differs = true; break }
        }
        guard differs else { return false }
        return raw.withUnsafeBufferPointer { EnglishFreezePrefixes.contains($0, count: rawCount) }
    }

    public var spellCheckFreezeAt: Int? { disabledAtCount == Int.max ? nil : disabledAtCount }

    public var isOverflowed: Bool { overflowed }

    public func hasSpellingError(autoRestore: Bool) -> Bool {
        if rawCount == 0 || overflowed || outCount == 0 { return false }
        let shown = composed
        if shown == rawKeystrokes { return false }
        if peekCommitText(autoRestore: autoRestore) != shown { return false }
        return SyllableValidator.isSpellingError(shown, teencode: teencode)
    }

    public var composed: String {
        var s = String.UnicodeScalarView()
        s.reserveCapacity(outCount)
        for i in 0..<outCount { s.append(Unicode.Scalar(out[i])!) }
        return String(s)
    }

    public var rawKeystrokes: String {
        var s = String.UnicodeScalarView()
        s.reserveCapacity(rawCount)
        for i in 0..<rawCount { s.append(Unicode.Scalar(raw[i])) }
        return String(s)
    }

    var debugCancelSnapshot: (cancelled: Bool, at: Int, span: Int) {
        (markCancelled, toneCancelAt, toneCancelSpan)
    }
    var debugParseCancelState: (cancelled: Bool, at: Int, span: Int) {
        (pCancelled, pToneCancelAt, pToneCancelSpan)
    }
    var debugFreezeAt: Int { disabledAtCount }

    @inline(__always)
    private mutating func copyOut(_ n: Int) {
        for i in 0..<n { out[i] = scratch[i] }
        outCount = n
    }

    private mutating func render() -> Int {
        let count = pCount
        for k in 0..<count { renderLetters[k] = letters[k] }
        let headEnd = freezeKeepsTone && pFreezeLetters >= 0 ? min(count, pFreezeLetters) : count

        for k in 1..<max(1, headEnd) {
            guard renderLetters[k - 1].base == UInt8(ascii: "u"),
                  renderLetters[k].base == UInt8(ascii: "o") else { continue }
            let prevHorn = renderLetters[k - 1].mark == .horn
            let curHorn = renderLetters[k].mark == .horn
            guard prevHorn != curHorn else { continue }   // exactly one horned
            let oIsLast = (k == headEnd - 1)
            let isQuGlide = (k >= 2 && renderLetters[k - 2].base == UInt8(ascii: "q"))
            if !oIsLast && !isQuGlide {
                renderLetters[k - 1].mark = .horn
                renderLetters[k].mark = .horn
            }
        }

        var effTone = pTone
        var toneScope = headEnd
        if pTone != .none, headEnd == count {
            let head = elongationHeadCount(count, tone: pTone)
            if head > 0 { toneScope = head }
        }
        var toneIdx = pTone == .none ? -1 : toneVowelIndex(toneScope)
        if toneIdx >= 0, effTone == .grave || effTone == .hook || effTone == .tilde,
           hasStopCoda(toneScope),
           !(effTone == .grave && isUkRime(toneScope)) {   // ừk/hừk: huyền sống trên ưk
            effTone = .none
            toneIdx = -1
        }
        inferredCircumflex = false
        if autoCircumflex, effTone != .none, toneScope == count,
           inferCircumflex(count, tone: effTone) {
            inferredCircumflex = true
            toneIdx = toneVowelIndex(toneScope)
        }
        let target = toneIdx >= 0 ? toneIdx : max(0, count - 1)
        for j in 0..<pToneKeyCount { rawLetter[toneKeys[j]] = target }
        lastEffTone = effTone

        for k in 0..<count {
            let u = renderLetters[k]
            var scalar = Tables.markedScalar(base: u.base, mark: u.mark, upper: u.upper)
            if k == toneIdx { scalar = Tables.applyTone(scalar, effTone) }
            scratch[k] = scalar
        }
        return count
    }

    private mutating func inferCircumflex(_ count: Int, tone: Tone) -> Bool {
        guard count >= 2, count < Self.capacity else { return false }
        var first = -1, last = -1
        for k in 0..<count where isVowelAscii(renderLetters[k].base) {
            if renderLetters[k].mark != .none { return false }
            if first < 0 { first = k } else if k != last + 1 { return false }
            last = k
        }
        guard first >= 0 else { return false }
        let n = last - first + 1
        @inline(__always) func v(_ i: Int) -> UInt8 { renderLetters[first + i].base }
        let a = UInt8(ascii: "a"), e = UInt8(ascii: "e"), i = UInt8(ascii: "i")
        let u = UInt8(ascii: "u"), y = UInt8(ascii: "y")
        var target = -1
        switch n {
        case 1 where v(0) == e:                                    // ênh, êch
            target = first
        case 2 where v(1) == e && (v(0) == i || v(0) == y) && last < count - 1:   // iên, yêt…
            target = first + 1
        case 2 where v(0) == u && v(1) == e:                       // uê, uênh, uêch
            target = first + 1
        case 2 where v(0) == e && v(1) == u:                       // êu
            target = first
        case 2 where v(0) == u && v(1) == a && last < count - 1:   // uân, uât, uâng
            target = first + 1
        case 3 where v(0) == u && v(1) == y && v(2) == e && last < count - 1:   // uyên, uyêt
            target = first + 2
        case 3 where (v(0) == i || v(0) == y) && v(1) == e && v(2) == u:   // iêu, yêu
            target = first + 1
        case 3 where v(0) == u && v(1) == a && v(2) == y:          // uây
            target = first + 1
        default:
            return false
        }
        let tc = teencode
        let ok: Bool = withUnsafeTemporaryAllocation(of: UInt8.self, capacity: Self.capacity) { buf in
            for k in 0..<count {
                buf[k] = Tables.letterClass(base: renderLetters[k].base, mark: renderLetters[k].mark)
            }
            if SyllableValidator.isValidSyllable(classes: buf, count: count, tone: tone, teencode: tc) {
                return false
            }
            buf[target] = Tables.letterClass(base: renderLetters[target].base, mark: .circumflex)
            return SyllableValidator.isValidSyllable(classes: buf, count: count, tone: tone, teencode: tc)
        }
        guard ok else { return false }
        renderLetters[target].mark = .circumflex
        return true
    }

    private mutating func rebuildFrozenAware() {
        rebuildParseState()
        tonesFolded = false
        if disabledAtCount != Int.max, pTone != .none, !freezeKeepsTone {
            pFoldTones = true
            rebuildParseState()
            pFoldTones = false
            tonesFolded = true
        }
    }

    private mutating func setCircumflex(_ k: Int) {
        letters[k].mark = .circumflex
        if letters[k].base == UInt8(ascii: "o"), k >= 1,
           letters[k - 1].base == UInt8(ascii: "u"), letters[k - 1].mark == .horn {
            letters[k - 1].mark = .none
        }
    }

    @inline(__always)
    private mutating func nucleusHasHornVowel(endingAt end: Int) -> Bool {
        var j = end
        while j >= 0 && isVowelAscii(letters[j].base) {
            if letters[j].mark == .horn { return true }
            j -= 1
        }
        return false
    }

    private mutating func recomputeFreeze() {
        let full = rawCount
        disabledAtCount = Int.max
        freezeKeepsTone = false
        upperToneFrozen = false
        initialsSplitAt = -1
        var r = 1
        while r <= full {
            rawCount = r
            rebuildParseState()
            if disabledAtCount == Int.max, forceRestoreUpperTone {
                disabledAtCount = 0
                upperToneFrozen = true
                break
            }
            if !liveSpellCheck {
                r += 1
                continue
            }
            if disabledAtCount == Int.max, pCount > 0, !prefixIsValid(pCount) {
                let n = render()
                if elongationHeadCount(pCount, tone: pTone) <= 0 {
                    if eagerRestoreApplies(n) {
                        disabledAtCount = 0
                    } else if pTone != .none, prefixKeepsTone(r - 1) {
                        disabledAtCount = r - 1
                        freezeKeepsTone = true
                    } else {
                        disabledAtCount = r
                    }
                }
            } else if eagerEnglishRestore, disabledAtCount != Int.max, disabledAtCount > 0,
                      disabledAtCount < EnglishFreezePrefixes.minLength,
                      r == EnglishFreezePrefixes.minLength {
                rebuildFrozenAware()
                let n = render()
                if eagerRestoreApplies(n) { disabledAtCount = 0 }
            }
            if disabledAtCount != Int.max, r >= 2, raw[r - 1] == raw[r - 2] {
                let frozenAt = disabledAtCount
                disabledAtCount = Int.max
                rebuildParseState()
                _ = render()
                if elongationHeadCount(pCount, tone: pTone) <= 0 {
                    disabledAtCount = frozenAt
                } else {
                    freezeKeepsTone = false
                }
            }
            r += 1
        }
        rawCount = full
    }

    private mutating func prefixKeepsTone(_ n: Int) -> Bool {
        let full = rawCount
        rawCount = n
        rebuildParseState()
        var keep = false
        var shown = 0
        var sig = 0
        if pTone != .none {
            for k in 0..<pCount where letters[k].mark != .none { keep = true; break }
            if keep {
                shown = render()
                keep = lastEffTone != .none
                sig = scratchSignature(shown)
            }
        }
        rawCount = full
        rebuildParseState()
        if keep {
            keep = render() == shown + 1 && scratchSignature(shown) == sig
        }
        return keep
    }

    private func scratchSignature(_ n: Int) -> Int {
        var h = 0
        for k in 0..<n { h = h &* 1_000_003 &+ Int(scratch[k]) }
        return h
    }

    private mutating func rebuildParseState() {
        pCount = 0
        pTone = .none
        pToneKeyCount = 0
        pCancelled = false
        pToneCancelAt = -1
        pToneCancelSpan = 0
        pMarkCancelReachedBack = false
        upperToneKey = false
        pFreeMarking = freeMarking
        pSimpleTelex = simpleTelex
        pQuickTelex = quickTelex
        pConsonantShorthand = consonantShorthand
        pShorthandWU = false
        pShorthandAt = -1
        pShorthandUsed = false
        pShorthandCodaCancelAt = -1
        pShorthandLoneW = false
        pVniMode = vniMode
        pBracketVowels = bracketVowels
        pLiveSpellCheck = liveSpellCheck
        pFreezeLetters = -1
        for i in 0..<rawCount { rawLetter[i] = -1 }
        for i in 0..<rawCount { parseStep(i) }
        pProcessed = rawCount
    }

    static func bracketVowel(_ key: UInt8) -> (base: UInt8, upper: Bool)? {
        switch key {
        case UInt8(ascii: "["): return (UInt8(ascii: "o"), false)   // ơ
        case UInt8(ascii: "]"): return (UInt8(ascii: "u"), false)   // ư
        case UInt8(ascii: "{"): return (UInt8(ascii: "o"), true)    // Ơ
        case UInt8(ascii: "}"): return (UInt8(ascii: "u"), true)    // Ư
        default: return nil
        }
    }

    private mutating func parseStep(_ at: Int) {
        let key = raw[at]
        let lower = lowercased(key)
        let upper = isUpperAscii(key)
        if at == disabledAtCount { pFreezeLetters = pCount }

        if pCancelled || (at >= disabledAtCount && !abbreviationDoublerException(lower: lower, upper: upper)) {
            if !pCancelled, capsInitialismVowelMark(at, lower: lower, upper: upper) { return }
            appendLetter(base: lower, mark: .none, upper: upper)
            rawLetter[at] = pCount - 1
            return
        }

        if pBracketVowels, let bracket = Self.bracketVowel(key) {
            appendLetter(base: bracket.base, mark: .horn, upper: bracket.upper)
            rawLetter[at] = pCount - 1
            return
        }

        if consonantShorthand, shorthandStep(at, lower: lower, upper: upper) { return }

        if pVniMode {
            parseStepVNI(at, key: key, lower: lower, upper: upper)
            return
        }

        if let t = toneForKey(lower) {
            if pFoldTones {
                appendLetter(base: lower, mark: .none, upper: upper)
                rawLetter[at] = pCount - 1
                return
            }
            if hasVowel(pCount) {
                if pTone == t {
                    pTone = .none // double same tone -> cancel, emit literal
                    pCancelled = true; pToneCancelAt = at
                pToneCancelSpan = pToneKeyCount > 0 ? at - toneKeys[pToneKeyCount - 1] : 1
                    appendLetter(base: lower, mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1
                    for j in 0..<pToneKeyCount where rawLetter[toneKeys[j]] == -1 {
                        rawLetter[toneKeys[j]] = pCount - 1
                    }
                    pToneKeyCount = 0
                } else if stopCodaRejectsTone(t) {
                    appendLetter(base: lower, mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1
                } else {
                    pTone = t
                    if upper && hasLowercaseBefore(at) { upperToneKey = true }
                    rawLetter[at] = -1                    // mapped to the toned vowel at render
                    toneKeys[pToneKeyCount] = at; pToneKeyCount += 1
                }
            } else {
                appendLetter(base: lower, mark: .none, upper: upper)
                rawLetter[at] = pCount - 1
            }
            return
        }

        if lower == UInt8(ascii: "z") {
            if pTone != .none {                          // a tone to clear -> consume z
                pToneCancelAt = at
                pToneCancelSpan = pToneKeyCount > 0 ? at - toneKeys[pToneKeyCount - 1] : 1
                pTone = .none
                if upper && hasLowercaseBefore(at) { upperToneKey = true }
                rawLetter[at] = -1
                toneKeys[pToneKeyCount] = at; pToneKeyCount += 1
            } else {                                     // nothing to clear -> literal z
                appendLetter(base: lower, mark: .none, upper: upper)
                rawLetter[at] = pCount - 1
            }
            return
        }

        if lower == UInt8(ascii: "w") {
            var tIdx = -1
            var k = pCount - 1
            while k >= 0 {
                let b = letters[k].base
                if b == UInt8(ascii: "a") || b == UInt8(ascii: "o") || b == UInt8(ascii: "u") { tIdx = k; break }
                if !freeMarking && !isVowelAscii(b) { break }
                k -= 1
            }
            if tIdx >= 1,
               letters[tIdx].base == UInt8(ascii: "a"), letters[tIdx].mark == .none,
               letters[tIdx - 1].base == UInt8(ascii: "u"),
               uaUuPredecessorAllowsRetarget(tIdx - 1),
               !(tIdx >= 2 && letters[tIdx - 2].base == UInt8(ascii: "q")) {
                tIdx -= 1
            }
            if tIdx >= 1,
               letters[tIdx].base == UInt8(ascii: "u"), letters[tIdx].mark == .none,
               letters[tIdx - 1].base == UInt8(ascii: "u"),
               uaUuPredecessorAllowsRetarget(tIdx - 1),
               !(tIdx >= 2 && letters[tIdx - 2].base == UInt8(ascii: "q")) {
                tIdx -= 1
            }
            if tIdx >= 2,
               letters[tIdx].base == UInt8(ascii: "u"), letters[tIdx].mark == .none,
               letters[tIdx - 1].base == UInt8(ascii: "o"),
               letters[tIdx - 1].mark == .none || letters[tIdx - 1].mark == .horn,
               letters[tIdx - 2].base == UInt8(ascii: "u"),
               !(tIdx >= 3 && letters[tIdx - 3].base == UInt8(ascii: "q")) {
                tIdx -= 1
            }
            if tIdx >= 0 {
                let p = letters[tIdx]
                if p.mark == .none && p.base == UInt8(ascii: "a") {
                    letters[tIdx].mark = .breve; rawLetter[at] = tIdx; return
                }
                if p.mark == .none && (p.base == UInt8(ascii: "o") || p.base == UInt8(ascii: "u")) {
                    letters[tIdx].mark = .horn; rawLetter[at] = tIdx; return
                }
                if p.mark == .circumflex && p.base == UInt8(ascii: "a") {
                    letters[tIdx].mark = .breve; rawLetter[at] = tIdx; return
                }
                if p.mark == .circumflex && p.base == UInt8(ascii: "o") {
                    letters[tIdx].mark = .horn; rawLetter[at] = tIdx; return
                }
                if p.mark == .breve && p.base == UInt8(ascii: "a") {
                    letters[tIdx].mark = .none
                    pCancelled = true
                    appendLetter(base: UInt8(ascii: "w"), mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1; return
                }
                if p.mark == .horn && (p.base == UInt8(ascii: "o") || p.base == UInt8(ascii: "u")) {
                    letters[tIdx].mark = .none
                    pCancelled = true
                    if p.base == UInt8(ascii: "u"), letterCreatedByW(tIdx) {
                        letters[tIdx].base = UInt8(ascii: "w")
                        rawLetter[at] = tIdx
                        return
                    }
                    appendLetter(base: UInt8(ascii: "w"), mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1; return
                }
            }
            if !simpleTelex && standaloneHornUAllowed(pCount) {
                appendLetter(base: UInt8(ascii: "u"), mark: .horn, upper: upper)
            } else {
                appendLetter(base: UInt8(ascii: "w"), mark: .none, upper: upper)
            }
            rawLetter[at] = pCount - 1
            return
        }

        if lower == UInt8(ascii: "a") || lower == UInt8(ascii: "e") || lower == UInt8(ascii: "o") {
            if pCount > 0 {
                let pIdx = pCount - 1
                let p = letters[pIdx]
                if p.base == lower && p.mark == .none,
                   lower == UInt8(ascii: "o") || !nucleusHasHornVowel(endingAt: pIdx) {
                    setCircumflex(pIdx); rawLetter[at] = pIdx; return
                }
                if lower == UInt8(ascii: "o"), p.base == lower, p.mark == .horn {
                    setCircumflex(pIdx); rawLetter[at] = pIdx; return
                }
                if lower == UInt8(ascii: "a"), p.base == lower, p.mark == .breve,
                   !nucleusHasHornVowel(endingAt: pIdx) {
                    setCircumflex(pIdx); rawLetter[at] = pIdx; return
                }
                if p.base == lower && p.mark == .circumflex {
                    letters[pIdx].mark = .none
                    pCancelled = true
                    appendLetter(base: lower, mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1; return
                }
            }
            if freeMarking {
                var k = pCount - 1
                while k >= 0 && !isVowelAscii(letters[k].base) { k -= 1 }   // skip coda
                let nucleusEnd = k
                let hornBlocksCircumflex = lower != UInt8(ascii: "o")
                    && nucleusHasHornVowel(endingAt: nucleusEnd)
                while !hornBlocksCircumflex, k >= 0, isVowelAscii(letters[k].base) { // walk nucleus
                    if letters[k].base == lower,
                       letters[k].mark == .none
                           || (lower == UInt8(ascii: "o") && letters[k].mark == .horn)
                           || (lower == UInt8(ascii: "a") && letters[k].mark == .breve) {
                        if lower == UInt8(ascii: "o"),
                           nucleusEnd == pCount - 1, k == pCount - 2,
                           letters[k + 1].mark == .none,
                           letters[k + 1].base == UInt8(ascii: "e")
                               || letters[k + 1].base == UInt8(ascii: "a") {
                            break                                    // → literal o
                        }
                        setCircumflex(k); rawLetter[at] = k; return
                    }
                    if letters[k].base == lower, letters[k].mark == .circumflex {
                        letters[k].mark = .none
                        pCancelled = true
                        pMarkCancelReachedBack = true
                        appendLetter(base: lower, mark: .none, upper: upper)
                        rawLetter[at] = pCount - 1; return
                    }
                    k -= 1
                }
            }
            appendLetter(base: lower, mark: .none, upper: upper)
            rawLetter[at] = pCount - 1
            return
        }

        if lower == UInt8(ascii: "d") {
            if pCount > 0 {
                let pIdx = pCount - 1
                let p = letters[pIdx]
                if p.base == UInt8(ascii: "d") && p.mark == .none {
                    letters[pIdx].mark = .bar; rawLetter[at] = pIdx; return
                }
                if p.base == UInt8(ascii: "d") && p.mark == .bar {
                    letters[pIdx].mark = .none
                    pCancelled = true
                    appendLetter(base: UInt8(ascii: "d"), mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1; return
                }
            }
            if freeMarking, pCount > 1,
               letters[0].base == UInt8(ascii: "d"), letters[0].mark == .none {
                letters[0].mark = .bar; rawLetter[at] = 0; return
            }
            if freeMarking, pCount > 1,
               letters[0].base == UInt8(ascii: "d"), letters[0].mark == .bar,
               letters[pCount - 1].base != UInt8(ascii: "d") {
                letters[0].mark = .none
                pCancelled = true
                appendLetter(base: UInt8(ascii: "d"), mark: .none, upper: upper)
                rawLetter[at] = pCount - 1; return
            }
            appendLetter(base: UInt8(ascii: "d"), mark: .none, upper: upper)
            rawLetter[at] = pCount - 1
            return
        }

        if quickTelex, pCount == 1,
           letters[0].base == lower, letters[0].mark == .none,
           let second = Self.quickTelexSecond(lower) {
            appendLetter(base: second, mark: .none, upper: upper)
            rawLetter[at] = pCount - 1
            return
        }

        appendLetter(base: lower, mark: .none, upper: upper)
        rawLetter[at] = pCount - 1
    }

    private mutating func parseStepVNI(_ at: Int, key: UInt8, lower: UInt8, upper: Bool) {
        guard isDigit(key) else {
            appendLetter(base: lower, mark: .none, upper: upper)
            rawLetter[at] = pCount - 1
            return
        }

        if pFoldTones, Self.vniTone(key) != nil {
            appendLetter(base: key, mark: .none, upper: false)
            rawLetter[at] = pCount - 1
            return
        }

        if let t = Self.vniTone(key) {
            if hasVowel(pCount) {
                if pTone == t {
                    pTone = .none
                    pCancelled = true; pToneCancelAt = at
                pToneCancelSpan = pToneKeyCount > 0 ? at - toneKeys[pToneKeyCount - 1] : 1
                    appendLetter(base: key, mark: .none, upper: false)
                    rawLetter[at] = pCount - 1
                    for j in 0..<pToneKeyCount where rawLetter[toneKeys[j]] == -1 {
                        rawLetter[toneKeys[j]] = pCount - 1
                    }
                    pToneKeyCount = 0
                } else if stopCodaRejectsTone(t) {
                    appendLetter(base: key, mark: .none, upper: false)
                    rawLetter[at] = pCount - 1
                } else {
                    pTone = t
                    rawLetter[at] = -1
                    toneKeys[pToneKeyCount] = at; pToneKeyCount += 1
                }
            } else {                                    // no vowel to tone → literal digit
                appendLetter(base: key, mark: .none, upper: false)
                rawLetter[at] = pCount - 1
            }
            return
        }

        if key == UInt8(ascii: "0") {
            if pTone != .none {
                pToneCancelAt = at
                pToneCancelSpan = pToneKeyCount > 0 ? at - toneKeys[pToneKeyCount - 1] : 1
                pTone = .none
                rawLetter[at] = -1
                toneKeys[pToneKeyCount] = at; pToneKeyCount += 1
            } else {
                appendLetter(base: key, mark: .none, upper: false)
                rawLetter[at] = pCount - 1
            }
            return
        }

        if let mark = Self.vniMark(key) {
            var k = pCount - 1
            while k >= 0 {
                if Self.vniMarkAccepts(base: letters[k].base, mark: mark) {
                    var target = k
                    if mark == .horn, target >= 1,
                       letters[target].base == UInt8(ascii: "u"), letters[target].mark == .none,
                       letters[target - 1].base == UInt8(ascii: "u"),
                       !(target >= 2 && letters[target - 2].base == UInt8(ascii: "q")) {
                        target -= 1
                    }
                    if mark == .horn, target >= 2,
                       letters[target].base == UInt8(ascii: "u"), letters[target].mark == .none,
                       letters[target - 1].base == UInt8(ascii: "o"),
                       letters[target - 1].mark == .none || letters[target - 1].mark == .horn,
                       letters[target - 2].base == UInt8(ascii: "u"),
                       !(target >= 3 && letters[target - 3].base == UInt8(ascii: "q")) {
                        target -= 1
                    }
                    if letters[target].mark == .none {
                        letters[target].mark = mark
                        rawLetter[at] = target
                        return
                    }
                    if letters[target].mark == mark {   // re-applied → cancel, literal digit
                        letters[target].mark = .none
                        pCancelled = true
                        appendLetter(base: key, mark: .none, upper: false)
                        rawLetter[at] = pCount - 1
                        return
                    }
                    if letters[target].mark != .bar {
                        if mark == .circumflex { setCircumflex(target) } else { letters[target].mark = mark }
                        rawLetter[at] = target
                        return
                    }
                    break                                // conflicting mark → literal digit
                }
                k -= 1
            }
            appendLetter(base: key, mark: .none, upper: false)
            rawLetter[at] = pCount - 1
            return
        }

        appendLetter(base: key, mark: .none, upper: false)
        rawLetter[at] = pCount - 1
    }

    @inline(__always)
    private static func vniTone(_ d: UInt8) -> Tone? {
        switch d {
        case UInt8(ascii: "1"): return .acute
        case UInt8(ascii: "2"): return .grave
        case UInt8(ascii: "3"): return .hook
        case UInt8(ascii: "4"): return .tilde
        case UInt8(ascii: "5"): return .dot
        default:                return nil
        }
    }

    @inline(__always)
    private static func vniMark(_ d: UInt8) -> Mark? {
        switch d {
        case UInt8(ascii: "6"): return .circumflex
        case UInt8(ascii: "7"): return .horn
        case UInt8(ascii: "8"): return .breve
        case UInt8(ascii: "9"): return .bar
        default:                return nil
        }
    }

    @inline(__always)
    private static func vniMarkAccepts(base: UInt8, mark: Mark) -> Bool {
        switch mark {
        case .circumflex: return base == UInt8(ascii: "a") || base == UInt8(ascii: "e") || base == UInt8(ascii: "o")
        case .horn:       return base == UInt8(ascii: "o") || base == UInt8(ascii: "u")
        case .breve:      return base == UInt8(ascii: "a")
        case .bar:        return base == UInt8(ascii: "d")
        case .none:       return false
        }
    }

    @inline(__always)
    private mutating func shorthandStep(_ at: Int, lower: UInt8, upper: Bool) -> Bool {
        if pShorthandAt >= 0, pShorthandAt == at - 1, pCount >= 2,
           lowercased(raw[at - 1]) == lower {
            pCount -= 2
            appendLetter(base: lower, mark: .none, upper: isUpperAscii(raw[at - 1]))
            rawLetter[at - 1] = pCount - 1
            rawLetter[at] = pCount - 1
            if at > 1 { pShorthandCodaCancelAt = at }
            pShorthandAt = -1
            pShorthandUsed = false
            pCancelled = true
            return true
        }
        if disabledAtCount != Int.max, !freezeKeepsTone {
            guard at + 1 < rawCount, at + 1 < disabledAtCount,
                  lowercased(raw[at + 1]) == lower else {
                if at == 0, lower == UInt8(ascii: "w") {
                    appendLetter(base: lower, mark: .none, upper: upper)
                    rawLetter[at] = pCount - 1
                    return true
                }
                return false
            }
        }
        if at == 2, pShorthandWU {
            pShorthandWU = false
            if pCount == 2, letters[0].base == UInt8(ascii: "u"), letters[0].mark == .horn,
               letters[1].base == UInt8(ascii: "u"), letters[1].mark == .none,
               lower == UInt8(ascii: "a") || lower == UInt8(ascii: "e") || lower == UInt8(ascii: "i")
                    || lower == UInt8(ascii: "o") || lower == UInt8(ascii: "y") {
                pCount = 0
                appendLetter(base: UInt8(ascii: "q"), mark: .none, upper: isUpperAscii(raw[0]))
                appendLetter(base: UInt8(ascii: "u"), mark: .none, upper: isUpperAscii(raw[1]))
                rawLetter[0] = 1
                rawLetter[1] = 1                     // the u of "qu" itself
                pShorthandAt = 0
                pShorthandUsed = true
            }
            return false
        }
        if at == 1, pShorthandLoneW {
            pShorthandLoneW = false
            let glide = lower == UInt8(ascii: "u")
            if pCount == 1, glide, letters[0].base == UInt8(ascii: "u"), letters[0].mark == .horn {
                pShorthandWU = true
                pShorthandAt = -1
                return false
            }
            if pCount == 1, glide || lower == UInt8(ascii: "a") || lower == UInt8(ascii: "e")
                    || lower == UInt8(ascii: "i") || lower == UInt8(ascii: "o")
                    || lower == UInt8(ascii: "y") {
                pCount = 0
                appendLetter(base: UInt8(ascii: "q"), mark: .none, upper: isUpperAscii(raw[0]))
                appendLetter(base: UInt8(ascii: "u"), mark: .none, upper: upper)
                rawLetter[0] = 1
                pShorthandUsed = true
                if glide { rawLetter[at] = 1 }      // the u of "qu" itself
                return glide
            }
            pShorthandAt = -1
        }
        if at == 1, pShorthandAt == 0, pCount == 2 {
            if upper { letters[1].upper = true }
            if lower == letters[1].base, lower == UInt8(ascii: "i") {
                rawLetter[at] = 1
                return true
            }
        }
        if at == 0 {
            let pair: (UInt8, UInt8)
            switch lower {
            case UInt8(ascii: "f"): pair = (UInt8(ascii: "p"), UInt8(ascii: "h"))
            case UInt8(ascii: "j"): pair = (UInt8(ascii: "g"), UInt8(ascii: "i"))
            case UInt8(ascii: "w"):
                pShorthandAt = at
                pShorthandLoneW = true
                return false
            default: return false
            }
            appendLetter(base: pair.0, mark: .none, upper: upper)
            appendLetter(base: pair.1, mark: .none, upper: false)
            rawLetter[at] = pCount - 1
            pShorthandAt = at
            pShorthandUsed = true
            return true
        }
        guard pCount >= 1, pCount + 2 <= Self.capacity else { return false }
        let v = letters[pCount - 1]
        let pair: (UInt8, UInt8)
        switch lower {
        case UInt8(ascii: "g"):
            switch (v.base, v.mark) {
            case (UInt8(ascii: "a"), _), (UInt8(ascii: "u"), _),
                 (UInt8(ascii: "e"), .none), (UInt8(ascii: "o"), .none),
                 (UInt8(ascii: "o"), .circumflex): break
            case (UInt8(ascii: "e"), .circumflex):
                guard pCount >= 2, letters[pCount - 2].base == UInt8(ascii: "i")
                        || letters[pCount - 2].base == UInt8(ascii: "y") else { return false }
            case (UInt8(ascii: "o"), .horn):
                guard pCount >= 2, letters[pCount - 2].base == UInt8(ascii: "u") else { return false }
            default: return false
            }
            pair = (UInt8(ascii: "n"), UInt8(ascii: "g"))
        case UInt8(ascii: "h"), UInt8(ascii: "k"):
            switch (v.base, v.mark) {
            case (UInt8(ascii: "a"), .none), (UInt8(ascii: "e"), .circumflex),
                 (UInt8(ascii: "i"), _), (UInt8(ascii: "y"), _): break
            default: return false
            }
            pair = lower == UInt8(ascii: "h") ? (UInt8(ascii: "n"), UInt8(ascii: "h"))
                                              : (UInt8(ascii: "c"), UInt8(ascii: "h"))
        default: return false
        }
        appendLetter(base: pair.0, mark: .none, upper: upper)
        appendLetter(base: pair.1, mark: .none, upper: upper)
        guard prefixIsValid(pCount) else { pCount -= 2; return false }
        rawLetter[at] = pCount - 1
        pShorthandAt = at
        pShorthandUsed = true
        return true
    }

    private static func quickTelexSecond(_ c: UInt8) -> UInt8? {
        switch c {
        case UInt8(ascii: "c"), UInt8(ascii: "k"), UInt8(ascii: "p"), UInt8(ascii: "t"):
            return UInt8(ascii: "h")
        case UInt8(ascii: "g"): return UInt8(ascii: "i")
        case UInt8(ascii: "n"): return UInt8(ascii: "g")
        case UInt8(ascii: "q"): return UInt8(ascii: "u")
        default: return nil
        }
    }

    private mutating func toneVowelIndex(_ count: Int) -> Int {
        var vcount = 0

        var start = 0
        if count >= 2, renderLetters[0].base == UInt8(ascii: "q"),
           renderLetters[1].base == UInt8(ascii: "u"), renderLetters[1].mark == .none {
            start = 2
        }
        else if count >= 3, renderLetters[0].base == UInt8(ascii: "g"),
                renderLetters[1].base == UInt8(ascii: "i"), renderLetters[1].mark == .none,
                isVowelAscii(renderLetters[2].base) {
            start = 2
        }

        for k in start..<count where isVowelAscii(renderLetters[k].base) {
            vowelIdx[vcount] = k
            vcount += 1
        }
        if vcount == 0 {
            for k in 0..<count where isVowelAscii(renderLetters[k].base) { return k }
            return count - 1
        }

        var lastMarked = -1
        for j in 0..<vcount where renderLetters[vowelIdx[j]].mark != .none { lastMarked = vowelIdx[j] }
        if lastMarked >= 0 { return lastMarked }

        if vcount == 1 { return vowelIdx[0] }

        let hasCoda = vowelIdx[vcount - 1] < (count - 1)
        if vcount == 2 {
            if hasCoda { return vowelIdx[1] }   // closed: second vowel (toàn)
            if modernTone {
                let a = renderLetters[vowelIdx[0]].base, b = renderLetters[vowelIdx[1]].base
                let glideInitial =
                    (a == UInt8(ascii: "o") && (b == UInt8(ascii: "a") || b == UInt8(ascii: "e"))) ||
                    (a == UInt8(ascii: "u") && b == UInt8(ascii: "y"))
                if glideInitial { return vowelIdx[1] }
            }
            return vowelIdx[0]                  // open, old style: first vowel (hóa, úy)
        }
        return vowelIdx[1]                      // 3 vowels: middle (oái, ngoáy)
    }

    @inline(__always)
    private func commonPrefixLength(_ a: [UInt32], _ b: [UInt32], upTo limit: Int) -> Int {
        a.withUnsafeBufferPointer { pa in
            b.withUnsafeBufferPointer { pb in
                let ra = UnsafeRawPointer(pa.baseAddress!)
                let rb = UnsafeRawPointer(pb.baseAddress!)
                var i = 0
                while i + 8 <= limit {
                    let va = ra.loadUnaligned(fromByteOffset: i << 2, as: SIMD8<UInt32>.self)
                    let vb = rb.loadUnaligned(fromByteOffset: i << 2, as: SIMD8<UInt32>.self)
                    if any(va .!= vb) {
                        var j = i
                        while pa[j] == pb[j] { j += 1 }
                        return j
                    }
                    i += 8
                }
                while i < limit, pa[i] == pb[i] { i += 1 }
                return i
            }
        }
    }

    private func diff(_ newCount: Int) -> TelexAction {
        let lcp = commonPrefixLength(scratch, out, upTo: min(newCount, outCount))

        let backspaces = outCount - lcp
        if backspaces == 0 && lcp == newCount {
            return .replace(backspaces: 0, insert: "") // consumed no-op
        }
        var s = String.UnicodeScalarView()
        s.reserveCapacity(newCount - lcp)
        for i in lcp..<newCount { s.append(Unicode.Scalar(scratch[i])!) }
        return .replace(backspaces: backspaces, insert: String(s))
    }

    private static let onsetsAllowingStandaloneU = ClassTrie([
        "", "b", "c", "ch", "d", "g", "h", "kh", "l", "m", "n", "ng", "nh",
        "ph", "r", "s", "t", "th", "tr", "v", "x", "gi",
    ].map { ($0, UInt8(1)) })

    private mutating func standaloneHornUAllowed(_ count: Int) -> Bool {
        var node: Int32 = 0
        for k in 0..<count {
            node = Self.onsetsAllowingStandaloneU.step(node, letters[k].base &- UInt8(ascii: "a"))
            if node < 0 { return false }
        }
        return Self.onsetsAllowingStandaloneU.mask(node) != 0
    }

    @inline(__always)
    private mutating func hasVowel(_ count: Int) -> Bool {
        for k in 0..<count where isVowelAscii(letters[k].base) { return true }
        return false
    }

    @inline(__always)
    private func isUkRime(_ count: Int) -> Bool {
        count >= 2 && renderLetters[count - 1].base == UInt8(ascii: "k")
            && renderLetters[count - 2].base == UInt8(ascii: "u")
            && renderLetters[count - 2].mark == .horn
    }

    @inline(__always)
    private func hasStopCoda(_ count: Int) -> Bool {
        guard count > 0 else { return false }
        let last = renderLetters[count - 1].base
        if last == UInt8(ascii: "p") || last == UInt8(ascii: "t")
            || last == UInt8(ascii: "c") || last == UInt8(ascii: "k") {
            return true
        }
        if last == UInt8(ascii: "h"), count >= 2, renderLetters[count - 2].base == UInt8(ascii: "c") {
            return true
        }
        return false
    }

    @inline(__always)
    private func lettersHaveStopCoda(_ count: Int) -> Bool {
        guard count > 0 else { return false }
        let last = letters[count - 1].base
        if last == UInt8(ascii: "p") || last == UInt8(ascii: "t")
            || last == UInt8(ascii: "c") || last == UInt8(ascii: "k") {
            return true
        }
        if last == UInt8(ascii: "h"), count >= 2, letters[count - 2].base == UInt8(ascii: "c") {
            return true
        }
        return false
    }

    @inline(__always)
    private func lettersAreUkRime(_ count: Int) -> Bool {
        count >= 2 && letters[count - 1].base == UInt8(ascii: "k")
            && letters[count - 2].base == UInt8(ascii: "u")
            && letters[count - 2].mark == .horn
    }

    @inline(__always)
    private mutating func stopCodaRejectsTone(_ tone: Tone) -> Bool {
        guard tone == .grave || tone == .hook || tone == .tilde else { return false }
        guard lettersHaveStopCoda(pCount) else { return false }
        if tone == .grave && lettersAreUkRime(pCount) { return false }
        return true
    }

    @inline(__always)
    private mutating func appendLetter(base: UInt8, mark: Mark, upper: Bool) {
        guard pCount < Self.capacity else { return }
        letters[pCount] = LetterUnit(base: base, mark: mark, upper: upper)
        pCount += 1
    }
}

private extension SyllableValidator {
    static func isValidSyllable(classes: UnsafeMutableBufferPointer<UInt8>,
                                count n: Int, tone: Tone, teencode: Bool) -> Bool {
        if n == 0 { return false }
        if teencode, n == 2, classes[0] == UInt8(ascii: "o") - UInt8(ascii: "a"),
           classes[1] == UInt8(ascii: "y") - UInt8(ascii: "a") {
            return true
        }
        if teencode, n >= 3, tone == .grave,
           classes[n - 2] == UInt8(ascii: "o") - UInt8(ascii: "a"),
           classes[n - 1] == UInt8(ascii: "y") - UInt8(ascii: "a") {
            let gC = UInt8(ascii: "g") - UInt8(ascii: "a")
            let rC = UInt8(ascii: "r") - UInt8(ascii: "a")
            let zC = UInt8(ascii: "z") - UInt8(ascii: "a")
            let dC = UInt8(ascii: "d") - UInt8(ascii: "a")
            let cC = UInt8(ascii: "c") - UInt8(ascii: "a")
            let hC = UInt8(ascii: "h") - UInt8(ascii: "a")
            if n == 3, classes[0] == gC || classes[0] == rC || classes[0] == zC
                    || classes[0] == hC /* hòy */ { return true }
            if n == 4, (classes[0] == dC && classes[1] == zC)
                    || (classes[0] == cC && classes[1] == hC) { return true }
        }
        if teencode, n == 3, tone == .none, classes[0] == 32 /* đ */,
           classes[1] == UInt8(ascii: "o") - UInt8(ascii: "a"),
           classes[2] == UInt8(ascii: "u") - UInt8(ascii: "a") {
            return true
        }
        let onsetT = teencode ? onsetExact : onsetExactStd
        let rimeT = teencode ? rimeExact : rimeExactStd
        let kC = UInt8(ascii: "k") - UInt8(ascii: "a")
        let q = UInt8(ascii: "q") - UInt8(ascii: "a")
        let u = UInt8(ascii: "u") - UInt8(ascii: "a")
        let g = UInt8(ascii: "g") - UInt8(ascii: "a")
        let i = UInt8(ascii: "i") - UInt8(ascii: "a")

        var pos = 0
        while pos < n && !Tables.isVowelClass(classes[pos]) { pos += 1 }
        var onsetEnd = pos
        var quGlide = false
        if pos >= 1, classes[0] == q, pos < n, classes[pos] == u,
           pos + 1 < n, Tables.isVowelClass(classes[pos + 1]) {
            onsetEnd = pos + 1
            quGlide = true
        } else if n >= 3, classes[0] == g, classes[1] == i, Tables.isVowelClass(classes[2]) {
            onsetEnd = 2
        }

        @inline(__always) func accepts(onsetEnd: Int, rimeStart: Int) -> Bool {
            var node: Int32 = 0
            for k in 0..<onsetEnd {
                node = onsetT.step(node, classes[k])
                if node < 0 { return false }
            }
            guard onsetT.mask(node) != 0 else { return false }
            if !teencode, onsetEnd == 1, classes[0] == kC, rimeStart < n,
               !kOnsetAllows(rimeFirst: classes[rimeStart]) { return false }
            var rnode: Int32 = 0
            for k in rimeStart..<n {
                rnode = rimeT.step(rnode, classes[k])
                if rnode < 0 { return false }
            }
            return (rimeT.mask(rnode) >> tone.rawValue) & 1 == 1
        }

        if accepts(onsetEnd: onsetEnd, rimeStart: onsetEnd) { return true }
        if quGlide, accepts(onsetEnd: onsetEnd, rimeStart: pos) { return true }
        return onsetEnd != pos && accepts(onsetEnd: pos, rimeStart: pos)
    }
}

@inline(__always)
func isLetter(_ c: UInt8) -> Bool {
    (c >= UInt8(ascii: "a") && c <= UInt8(ascii: "z")) ||
    (c >= UInt8(ascii: "A") && c <= UInt8(ascii: "Z"))
}

@inline(__always)
func isDigit(_ c: UInt8) -> Bool {
    c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9")
}

@inline(__always)
func isUpperAscii(_ c: UInt8) -> Bool {
    c >= UInt8(ascii: "A") && c <= UInt8(ascii: "Z")
}

@inline(__always)
func lowercased(_ c: UInt8) -> UInt8 {
    isUpperAscii(c) ? c &+ 32 : c
}
