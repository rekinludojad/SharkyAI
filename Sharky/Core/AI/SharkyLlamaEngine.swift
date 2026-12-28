import Foundation
import LlamaSwift

/// llama.cpp inference adapter. Model files stay in Application Support and are never bundled in the IPA.
struct SharkyLlamaEngine {
    private static let backendLock = NSLock()

    func generate(prompt: String, modelURL: URL, maximumTokens: Int = 1_800) async throws -> String {
        guard FileManager.default.fileExists(atPath: modelURL.path) else {
            throw SharkyLlamaEngineError.modelFileMissing
        }
        guard prompt.utf8.count <= 24_000 else {
            throw SharkyLlamaEngineError.promptTooLarge
        }

        return try await Task.detached(priority: .userInitiated) {
            try Self.generateSynchronously(
                prompt: prompt,
                modelPath: modelURL.path,
                maximumTokens: max(1, min(maximumTokens, 3_000))
            )
        }.value
    }

    /// Caps output to the remaining context so decoding never writes past n_ctx.
    static func boundedGenerationTokens(
        promptTokenCount: Int,
        contextTokenLimit: Int,
        requestedMaximum: Int
    ) -> Int {
        guard promptTokenCount >= 0,
              contextTokenLimit > promptTokenCount,
              requestedMaximum > 0 else {
            return 0
        }
        return min(requestedMaximum, contextTokenLimit - promptTokenCount)
    }

    private static func generateSynchronously(
        prompt: String,
        modelPath: String,
        maximumTokens: Int
    ) throws -> String {
        Self.backendLock.lock()
        defer { Self.backendLock.unlock() }
        llama_backend_init()
        defer { llama_backend_free() }

        var modelParams = llama_model_default_params()
        // Offload as many layers as possible to the Apple GPU (Metal backend).
        modelParams.n_gpu_layers = 99
        guard let model = llama_model_load_from_file(modelPath, modelParams) else {
            throw SharkyLlamaEngineError.modelLoadFailed
        }
        defer { llama_model_free(model) }

        var contextParams = llama_context_default_params()
        contextParams.n_ctx = 4_096
        contextParams.n_batch = 4_096

        guard let context = llama_init_from_model(model, contextParams) else {
            throw SharkyLlamaEngineError.contextCreationFailed
        }
        defer { llama_free(context) }

        let vocabulary = llama_model_get_vocab(model)
        let promptByteCount = prompt.utf8.count
        guard let promptLength = Int32(exactly: promptByteCount) else {
            throw SharkyLlamaEngineError.promptTooLarge
        }

        var tokens = [llama_token](repeating: 0, count: max(promptByteCount + 8, 256))
        var tokenCount = llama_tokenize(
            vocabulary,
            prompt,
            promptLength,
            &tokens,
            Int32(tokens.count),
            true,
            true
        )

        if tokenCount < 0 {
            guard tokenCount != Int32.min else {
                throw SharkyLlamaEngineError.tokenizationFailed
            }
            tokens = [llama_token](repeating: 0, count: Int(-tokenCount))
            tokenCount = llama_tokenize(
                vocabulary,
                prompt,
                promptLength,
                &tokens,
                Int32(tokens.count),
                true,
                true
            )
        }

        guard tokenCount > 0 else {
            throw SharkyLlamaEngineError.tokenizationFailed
        }

        let promptTokens = Array(tokens.prefix(Int(tokenCount)))
        guard promptTokens.count <= Int(contextParams.n_ctx),
              promptTokens.count <= Int(contextParams.n_batch) else {
            throw SharkyLlamaEngineError.promptTooLarge
        }
        let generationLimit = Self.boundedGenerationTokens(
            promptTokenCount: promptTokens.count,
            contextTokenLimit: Int(contextParams.n_ctx),
            requestedMaximum: maximumTokens
        )
        guard generationLimit > 0 else {
            throw SharkyLlamaEngineError.promptTooLarge
        }

        var batch = llama_batch_init(Int32(contextParams.n_batch), 0, 1)
        defer { llama_batch_free(batch) }

        batch.n_tokens = Int32(promptTokens.count)
        for index in promptTokens.indices {
            batch.token[index] = promptTokens[index]
            batch.pos[index] = Int32(index)
            batch.n_seq_id[index] = 1
            if let sequenceLists = batch.seq_id,
               let sequence = sequenceLists[index] {
                sequence[0] = 0
            }
            batch.logits[index] = index == promptTokens.count - 1 ? 1 : 0
        }

        guard llama_decode(context, batch) == 0 else {
            throw SharkyLlamaEngineError.promptEvaluationFailed
        }

        let vocabularySize = Int(llama_vocab_n_tokens(vocabulary))
        guard vocabularySize > 0 else {
            throw SharkyLlamaEngineError.invalidVocabulary
        }

        var generatedBytes: [UInt8] = []
        var currentPosition = batch.n_tokens

        for _ in 0..<generationLimit {
            guard let logits = llama_get_logits_ith(context, batch.n_tokens - 1) else {
                throw SharkyLlamaEngineError.generationFailed
            }

            // Greedy sampling is deterministic and does not require an external sampler.
            var maximumLogit = logits[0]
            var nextToken: llama_token = 0
            if vocabularySize > 1 {
                for tokenIndex in 1..<vocabularySize where logits[tokenIndex] > maximumLogit {
                    maximumLogit = logits[tokenIndex]
                    nextToken = llama_token(tokenIndex)
                }
            }

            if llama_vocab_is_eog(vocabulary, nextToken) {
                break
            }

            var piece = [CChar](repeating: 0, count: 64)
            var pieceLength = llama_token_to_piece(
                vocabulary,
                nextToken,
                &piece,
                Int32(piece.count),
                0,
                false
            )
            if pieceLength < 0 {
                guard pieceLength != Int32.min else {
                    throw SharkyLlamaEngineError.generationFailed
                }
                piece = [CChar](repeating: 0, count: Int(-pieceLength))
                pieceLength = llama_token_to_piece(
                    vocabulary,
                    nextToken,
                    &piece,
                    Int32(piece.count),
                    0,
                    false
                )
            }
            if pieceLength > 0 {
                generatedBytes.append(contentsOf: piece.prefix(Int(pieceLength)).map { UInt8(bitPattern: $0) })
            }

            batch.n_tokens = 1
            batch.token[0] = nextToken
            batch.pos[0] = currentPosition
            batch.n_seq_id[0] = 1
            if let sequenceLists = batch.seq_id,
               let sequence = sequenceLists[0] {
                sequence[0] = 0
            }
            batch.logits[0] = 1
            currentPosition += 1

            guard llama_decode(context, batch) == 0 else {
                throw SharkyLlamaEngineError.generationFailed
            }
        }

        let output = String(decoding: generatedBytes, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !output.isEmpty else {
            throw SharkyLlamaEngineError.emptyResponse
        }
        return output
    }
}

enum SharkyLlamaEngineError: LocalizedError {
    case modelFileMissing
    case modelLoadFailed
    case contextCreationFailed
    case promptTooLarge
    case tokenizationFailed
    case promptEvaluationFailed
    case invalidVocabulary
    case generationFailed
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .modelFileMissing: "The selected GGUF model file is no longer available."
        case .modelLoadFailed: "llama.cpp could not load this model. Check that the GGUF file is supported and complete."
        case .contextCreationFailed: "llama.cpp could not allocate a context. Try a smaller model."
        case .promptTooLarge: "The request is too large for the current 4K context. Try a smaller file or shorter instruction."
        case .tokenizationFailed: "llama.cpp could not tokenize the request."
        case .promptEvaluationFailed: "llama.cpp failed while evaluating the prompt."
        case .invalidVocabulary: "The selected model has an invalid vocabulary."
        case .generationFailed: "llama.cpp stopped while generating a response."
        case .emptyResponse: "The local model returned an empty response."
        }
    }
}