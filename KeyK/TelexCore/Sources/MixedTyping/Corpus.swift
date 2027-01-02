import Foundation

public struct MixedSentence: Sendable {
    public let split: String          // "val" | "test"
    public let category: String
    public let text: String
    public let words: [String]
    public let gaps: [String]
    public let english: [Bool]
}

public enum MixedCorpus {
    public static var defaultURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // MixedTyping
            .deletingLastPathComponent()      // Sources
            .deletingLastPathComponent()      // TelexCore
            .appendingPathComponent("Corpus/mixed-typing.tsv")
    }

    public static var goldenURL: URL {
        defaultURL.deletingLastPathComponent().appendingPathComponent("mixed-typing-golden.json")
    }

    public static func load(_ url: URL = defaultURL) throws -> [MixedSentence] {
        let text = try String(contentsOf: url, encoding: .utf8)
        var out: [MixedSentence] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("#") { continue }
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 4 else { throw CorpusError.malformed(String(line)) }
            let (words, gaps) = tokenize(f[2])
            let mask = Array(f[3])
            guard mask.count == words.count else { throw CorpusError.maskMismatch(f[2]) }
            out.append(MixedSentence(split: f[0], category: f[1], text: f[2], words: words,
                                     gaps: gaps, english: mask.map { $0 == "e" }))
        }
        return out
    }

    public enum CorpusError: Error { case malformed(String), maskMismatch(String) }

    public static func tokenize(_ s: String) -> (words: [String], gaps: [String]) {
        var words: [String] = [], gaps: [String] = []
        var cur = "", gap = ""
        for ch in s {
            if ch.isLetter {
                if cur.isEmpty { gaps.append(gap); gap = "" }
                cur.append(ch)
            } else {
                if !cur.isEmpty { words.append(cur); cur = "" }
                gap.append(ch)
            }
        }
        if !cur.isEmpty { words.append(cur) }
        gaps.append(gap)
        return (words, gaps)
    }

    static func words(of s: String) -> [String] { tokenize(s).words }

    public static func canon(_ w: String) -> String {
        var base = String.UnicodeScalarView(), tone: Unicode.Scalar?
        for sc in w.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch sc.value {
            case 0x300, 0x301, 0x303, 0x309, 0x323: tone = sc
            default: base.append(sc)
            }
        }
        var s = String(base)
        if let t = tone { s += "#" + String(t.value, radix: 16) }
        return s
    }
}
