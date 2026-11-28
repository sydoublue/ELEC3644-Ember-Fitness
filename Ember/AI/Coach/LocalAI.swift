import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Wrapper around Apple's on-device language model (Apple Intelligence, iOS 26+).
/// On older devices or when it's off, Ember's coach uses its built-in replies instead.
enum LocalAI {

    enum AIError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Apple Intelligence isn't available on this device." }
    }

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Human-readable reason the model can't be used (for Settings / debugging), nil when available.
    static var unavailableReason: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return nil
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return "This device doesn't support Apple Intelligence."
                case .appleIntelligenceNotEnabled: return "Turn on Apple Intelligence in Settings."
                case .modelNotReady: return "The on-device model is still downloading."
                @unknown default: return "Apple Intelligence is unavailable."
                }
            }
        }
        #endif
        return "Needs iOS 26 with Apple Intelligence."
    }

    /// A multi-turn session (keeps conversation memory). Returns nil when the model isn't available.
    static func makeSession(instructions: String) -> AnyObject? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            return LanguageModelSession(instructions: instructions)
        }
        #endif
        return nil
    }

    static func respond(_ session: AnyObject, to prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), let s = session as? LanguageModelSession {
            let response = try await s.respond(to: prompt)
            return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #endif
        throw AIError.unavailable
    }

    /// True when the conversation got too long and a fresh session is needed.
    static func isContextOverflow(_ error: Error) -> Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), let e = error as? LanguageModelSession.GenerationError {
            if case .exceededContextWindowSize = e { return true }
        }
        #endif
        return false
    }

    /// A short, friendly explanation of why the model didn't answer.
    static func describe(_ error: Error) -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), let e = error as? LanguageModelSession.GenerationError {
            switch e {
            case .guardrailViolation: return "Apple's safety filter blocked that reply."
            case .unsupportedLanguageOrLocale: return "Apple Intelligence doesn't support this language yet."
            case .assetsUnavailable: return "The on-device model isn't ready yet (it may still be downloading)."
            case .exceededContextWindowSize: return "The conversation got too long."
            case .rateLimited: return "Too many requests. Try again in a moment."
            default: return e.localizedDescription
            }
        }
        #endif
        return error.localizedDescription
    }
}
