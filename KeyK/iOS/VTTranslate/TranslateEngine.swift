import Foundation
#if canImport(Translation)
import Translation
#endif

enum TranslateEngineCode {
    static let ok: Int32 = 0
    static let notInstalled: Int32 = 1
    static let unsupported: Int32 = 2
    static let unknownLanguage: Int32 = 3
    static let failed: Int32 = 4
}

enum TranslateEngine {
    static let batchSeparator: Character = "\u{1E}"

    static func run(_ text: String, source: String, target: String) async -> (code: Int32, text: String?) {
        #if canImport(Translation)
        guard #available(iOS 26.0, macOS 26.0, *) else { return (TranslateEngineCode.unsupported, nil) }
        let src = Locale.Language(identifier: source)
        let dst = Locale.Language(identifier: target)
        switch await LanguageAvailability().status(from: src, to: dst) {
        case .installed: break
        case .supported: return (TranslateEngineCode.notInstalled, nil)
        case .unsupported: return (TranslateEngineCode.unsupported, nil)
        @unknown default: return (TranslateEngineCode.unsupported, nil)
        }
        let session = TranslationSession(installedSource: src, target: dst)
        do {
            let parts = text.split(separator: batchSeparator, omittingEmptySubsequences: false)
            guard parts.count > 1 else {
                let r = try await session.translate(text)
                return (TranslateEngineCode.ok, r.targetText)
            }
            let reqs = parts.enumerated().map {
                TranslationSession.Request(sourceText: String($0.element), clientIdentifier: String($0.offset))
            }
            var out = parts.map(String.init)
            for r in try await session.translations(from: reqs) {
                if let id = r.clientIdentifier, let i = Int(id), out.indices.contains(i) { out[i] = r.targetText }
            }
            return (TranslateEngineCode.ok, out.joined(separator: String(batchSeparator)))
        } catch {
            switch error {
            case TranslationError.notInstalled: return (TranslateEngineCode.notInstalled, nil)
            case TranslationError.unsupportedLanguagePairing, TranslationError.unsupportedSourceLanguage,
                 TranslationError.unsupportedTargetLanguage: return (TranslateEngineCode.unsupported, nil)
            case TranslationError.unableToIdentifyLanguage: return (TranslateEngineCode.unknownLanguage, nil)
            default: return (TranslateEngineCode.failed, "\(type(of: error))")
            }
        }
        #else
        return (TranslateEngineCode.unsupported, nil)
        #endif
    }
}

#if VT_TRANSLATE_FRAMEWORK
public typealias VTTranslateCallback = @convention(c) (UnsafeMutableRawPointer?, Int32, UnsafePointer<CChar>?) -> Void

@_cdecl("vt_translate")
public func vt_translate(_ text: UnsafePointer<CChar>, _ source: UnsafePointer<CChar>,
                         _ target: UnsafePointer<CChar>, _ ctx: UnsafeMutableRawPointer?,
                         _ callback: VTTranslateCallback) {
    let t = String(cString: text), s = String(cString: source), d = String(cString: target)
    Task.detached(priority: .userInitiated) {
        let r = await TranslateEngine.run(t, source: s, target: d)
        if let out = r.text {
            out.withCString { callback(ctx, r.code, $0) }
        } else {
            callback(ctx, r.code, nil)
        }
    }
}
#endif
