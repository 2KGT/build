import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum IntelligenceCode {
    static let ok: Int32 = 0
    static let unavailable: Int32 = 1
    static let guardrail: Int32 = 2
    static let tooLong: Int32 = 3
    static let unsupportedLanguage: Int32 = 4
    static let timeout: Int32 = 5
    static let failed: Int32 = 6
}

enum IntelligenceStatus {
    static let available: Int32 = 0
    static let deviceNotEligible: Int32 = 1
    static let notEnabled: Int32 = 2
    static let notReady: Int32 = 3
    static let unsupportedOS: Int32 = 4
}

enum IntelligenceKind {
    static let proofread: Int32 = 0
    static let alternatives: Int32 = 1
    static let address: Int32 = 2
    static let translate: Int32 = 3
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
@Generable(description: "The proofread lines of the user's text")
struct VTProofreadOutput {
    @Guide(description: "One corrected line for each input line, same count and order, without the 'Line N:' label. Spelling, Vietnamese tone marks and grammar fixed; same meaning and languages.")
    var lines: [String]
}

@available(iOS 26.0, macOS 26.0, *)
@Generable(description: "Replacement candidates for one selected word")
struct VTAlternativesOutput {
    @Guide(description: "Up to 3 alternatives that fit the sentence; each is one word or a very short phrase", .maximumCount(3))
    var alternatives: [String]
}

@available(iOS 26.0, macOS 26.0, *)
@Generable(description: "The postal address found in the user's copied text")
struct VTAddressOutput {
    @Guide(description: "The address copied exactly as written in the text (same words, tone marks and abbreviations), without person names, phone numbers or notes. Empty string if the text has no address.")
    var address: String
}

@available(iOS 26.0, macOS 26.0, *)
@Generable(description: "The translation of the user's text")
struct VTTranslateOutput {
    @Guide(description: "The whole text translated, natural for a native speaker, same meaning, tone, names, numbers, emoji and line breaks. Translation only, no notes.")
    var translation: String
}
#endif

private final class OneShot: @unchecked Sendable {
    typealias R = (code: Int32, text: String?)
    private let lock = NSLock()
    private var cont: CheckedContinuation<R, Never>?
    private var done: R?
    func attach(_ c: CheckedContinuation<R, Never>) {
        lock.lock()
        if let d = done { lock.unlock(); c.resume(returning: d); return }
        cont = c
        lock.unlock()
    }
    @discardableResult
    func resume(_ v: R) -> Bool {
        lock.lock()
        if done != nil { lock.unlock(); return false }
        done = v
        let c = cont; cont = nil
        lock.unlock()
        c?.resume(returning: v)
        return true
    }
}

enum IntelligenceEngine {
    static let listSeparator: Character = "\u{1E}"

    static func status() -> Int32 {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, macOS 26.0, *) else { return IntelligenceStatus.unsupportedOS }
        switch SystemLanguageModel.default.availability {
        case .available: return IntelligenceStatus.available
        case .unavailable(.deviceNotEligible): return IntelligenceStatus.deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): return IntelligenceStatus.notEnabled
        case .unavailable(.modelNotReady): return IntelligenceStatus.notReady
        case .unavailable: return IntelligenceStatus.notReady
        }
        #else
        return IntelligenceStatus.unsupportedOS
        #endif
    }

    static func supportsVietnamese() -> Bool {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, macOS 26.0, *) else { return false }
        return SystemLanguageModel.default.supportedLanguages.contains {
            $0.languageCode?.identifier == "vi"
        }
        #else
        return false
        #endif
    }

    static func prewarm(instructions: String) {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, macOS 26.0, *), SystemLanguageModel.default.isAvailable else { return }
        LanguageModelSession(instructions: instructions).prewarm()
        #endif
    }

    static func run(kind: Int32, instructions: String, prompt: String,
                    timeout: TimeInterval) async -> (code: Int32, text: String?) {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, macOS 26.0, *) else { return (IntelligenceCode.unavailable, nil) }
        guard SystemLanguageModel.default.isAvailable else { return (IntelligenceCode.unavailable, nil) }
        let box = OneShot()
        let work = Task { box.resume(await respond(kind: kind, instructions: instructions, prompt: prompt)) }
        let timer = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(0.5, timeout) * 1_000_000_000))
            if !Task.isCancelled, box.resume((IntelligenceCode.timeout, nil)) { work.cancel() }
        }
        let r = await withCheckedContinuation { box.attach($0) }
        timer.cancel()
        return r
        #else
        return (IntelligenceCode.unavailable, nil)
        #endif
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, *)
    private static func respond(kind: Int32, instructions: String, prompt: String) async -> (code: Int32, text: String?) {
        let session = LanguageModelSession(instructions: instructions)
        // `sampling:` có trong SDK iOS 26; `samplingMode:` chỉ có từ SDK iOS 27.
        let options = GenerationOptions(sampling: .greedy)
        do {
            if kind == IntelligenceKind.translate {
                let r = try await session.respond(to: prompt, generating: VTTranslateOutput.self, options: options)
                return (IntelligenceCode.ok, r.content.translation)
            }
            if kind == IntelligenceKind.address {
                let r = try await session.respond(to: prompt, generating: VTAddressOutput.self, options: options)
                return (IntelligenceCode.ok, r.content.address)
            }
            if kind == IntelligenceKind.alternatives {
                let r = try await session.respond(to: prompt, generating: VTAlternativesOutput.self, options: options)
                return (IntelligenceCode.ok, r.content.alternatives.joined(separator: String(listSeparator)))
            }
            let r = try await session.respond(to: prompt, generating: VTProofreadOutput.self, options: options)
            return (IntelligenceCode.ok, r.content.lines.joined(separator: String(listSeparator)))
        } catch is CancellationError {
            return (IntelligenceCode.timeout, nil)
        } catch let e as LanguageModelSession.GenerationError {
            switch e {
            case .guardrailViolation: return (IntelligenceCode.guardrail, nil)
            case .exceededContextWindowSize: return (IntelligenceCode.tooLong, nil)
            case .unsupportedLanguageOrLocale: return (IntelligenceCode.unsupportedLanguage, nil)
            case .assetsUnavailable: return (IntelligenceCode.unavailable, nil)
            default: return (IntelligenceCode.failed, "\(e)")
            }
        } catch {
            // #available không che được kiểu không có trong SDK: chỉ biên dịch bằng Xcode 27 (Swift 6.4).
            #if compiler(>=6.4)
            if #available(iOS 27.0, macOS 27.0, *), let e = error as? LanguageModelError {
                switch e {
                case .guardrailViolation, .refusal: return (IntelligenceCode.guardrail, nil)
                case .contextSizeExceeded: return (IntelligenceCode.tooLong, nil)
                case .unsupportedLanguageOrLocale: return (IntelligenceCode.unsupportedLanguage, nil)
                case .timeout: return (IntelligenceCode.timeout, nil)
                default: return (IntelligenceCode.failed, "\(e)")
                }
            }
            #endif
            return (IntelligenceCode.failed, "\(type(of: error))")
        }
    }
    #endif
}

#if VT_AI_FRAMEWORK
public typealias VTAICallback = @convention(c) (UnsafeMutableRawPointer?, Int32, UnsafePointer<CChar>?) -> Void

@_cdecl("vt_ai_status")
public func vt_ai_status() -> Int32 { IntelligenceEngine.status() }

@_cdecl("vt_ai_prewarm")
public func vt_ai_prewarm(_ instructions: UnsafePointer<CChar>) {
    let ins = String(cString: instructions)
    Task.detached(priority: .utility) { IntelligenceEngine.prewarm(instructions: ins) }
}

@_cdecl("vt_ai_run")
public func vt_ai_run(_ kind: Int32, _ instructions: UnsafePointer<CChar>, _ prompt: UnsafePointer<CChar>,
                      _ timeoutMs: Int32, _ ctx: UnsafeMutableRawPointer?, _ callback: VTAICallback) {
    let ins = String(cString: instructions), p = String(cString: prompt)
    let timeout = TimeInterval(timeoutMs) / 1000
    Task.detached(priority: .userInitiated) {
        let r = await IntelligenceEngine.run(kind: kind, instructions: ins, prompt: p, timeout: timeout)
        if let out = r.text {
            out.withCString { callback(ctx, r.code, $0) }
        } else {
            callback(ctx, r.code, nil)
        }
    }
}
#endif
