import FoundationModels
import Foundation

enum ProofreadError: Error {
    case unavailable(String)
    case emptyInput
    case refused
}

enum Proofreader {
    // Guardrails must be permissive and output must be plain text: structured (@Generable)
    // generation re-triggers the content guardrails even on a permissive model.
    private static let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)

    static func prewarm() {
        guard model.isAvailable else { return }
        let session = LanguageModelSession(model: model, instructions: SettingsStore.effectiveInstructions())
        session.prewarm()
    }

    static func proofread(_ text: String) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProofreadError.emptyInput }

        switch model.availability {
        case .available:
            break
        case .unavailable(let reason):
            throw ProofreadError.unavailable("\(reason)")
        }

        let session = LanguageModelSession(model: model, instructions: SettingsStore.effectiveInstructions())
        let prompt = "Apply your instructions to the following text and return only the transformed text:\n\n\(text)"
        let response = try await session.respond(to: prompt)

        var output = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        output = stripPreamble(from: output, original: trimmed)

        if output.hasPrefix("\""), output.hasSuffix("\""), !trimmed.hasPrefix("\"") {
            output = String(output.dropFirst().dropLast())
        }

        let refusalMarkers = ["i cannot", "i can't", "i'm sorry", "i am sorry", "as an ai", "i am not permitted", "cannot comply", "i will not"]
        let head = output.lowercased().prefix(60)
        if refusalMarkers.contains(where: { head.contains($0) }) {
            debugLog("model refused: \(output.prefix(120))")
            throw ProofreadError.refused
        }

        if output.count > max(trimmed.count * 3, trimmed.count + 200) {
            debugLog("output suspiciously long (\(output.count) vs \(trimmed.count)): \(output.prefix(120))")
            throw ProofreadError.refused
        }

        return output
    }

    /// Remove chatty lead-ins like "Here is the text in natural American English:".
    private static func stripPreamble(from output: String, original: String) -> String {
        let preambleStarts = ["here is", "here's", "here you go", "sure", "certainly", "okay",
                              "the corrected", "the polished", "below is", "this is the"]

        // Preamble on its own line, ending with a colon
        if let newline = output.firstIndex(of: "\n") {
            let firstLine = String(output[..<newline]).trimmingCharacters(in: .whitespaces)
            let lower = firstLine.lowercased()
            if firstLine.hasSuffix(":"), preambleStarts.contains(where: { lower.hasPrefix($0) }),
               !original.lowercased().hasPrefix(lower.prefix(8)) {
                return String(output[output.index(after: newline)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // Single-line "Here is the text: actual content"
        let lower = output.lowercased()
        if preambleStarts.contains(where: { lower.hasPrefix($0) }),
           !original.lowercased().hasPrefix(String(lower.prefix(8))),
           let colonRange = output.range(of: ": ") {
            let candidate = String(output[colonRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                return candidate
            }
        }

        return output
    }
}
