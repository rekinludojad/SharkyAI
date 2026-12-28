import Foundation
import LlamaSwift

/// llama.cpp inference adapter. Model files stay in Application Support and are never bundled in the IPA.
struct SharkyLlamaEngine {
    private static let backendLock = NSLock()
    private static let promptBatchSize = 512

    func generate(prompt: String, modelURL: URL, maximumTokens: Int? = nil) async throws -> String {
        guard FileManager.default.fileExists(atPath: modelURL.path) else {
            throw SharkyLlamaEngineError.modelFileMissing
        }

        return try await Task.detached(priority: .userInitiated) {
            try Self.generateSynchronously(
                prompt: prompt,
                modelPath: modelURL.path,
                maximumTokens: maximumTokens
            )
        }.value
    }

    /// Estimates a safe context from the model's trained limit, its KV-cache shape and device RAM.
    /// The estimate reserves one eighth of physical memory for the KV cache; context creation
    /// retries at smaller sizes if the OS or backend cannot allocate the first choice.
    static func recommendedContextTokens(
        trainedContextLimit: Int,
        embeddingDimension: Int,
        layerCount: Int,
        attentionHeadCount: Int,
        keyValueHeadCount: Int,
        physicalMemoryBytes: UInt64
    ) -> Int {
        guard trainedContextLimit > 0 else { return 0 }
        guard embeddingDimension > 0, layerCount > 0, physicalMemoryBytes > 0 else {
            return min(trainedContextLimit, 4_096)
        }

        let kvWidth: Int
        if attentionHeadCount > 0, keyValueHeadCount > 0 {
            let headDimension = embeddingDimension / attentionHeadCount
            kvWidth = headDimension > 0
                ? headDimension * min(attentionHeadCount, keyValueHeadCount)
                : embeddingDimension
        } else {
            // Conservative fallback when a model does not expose grouped-query dimensions.
            kvWidth = embeddingDimension
        }

        let bytesPerToken = UInt64(kvWidth) * UInt64(layerCount) * 4 // F16 K + F16 V
        guard bytesPerToken > 0 else { return min(trainedContextLimit, 4_096) }

        let kvMemoryBudget = physicalMemoryBytes / 8
        let memoryLimitedContext = Int(min(UInt64(Int.max), kvMemoryBudget / bytesPerToken))
        let candidate = min(trainedContextLimit, memoryLimitedContext)
        let roundedDown = (candidate / 512) * 512
        return min(trainedContextLimit, max(min(trainedContextLimit, 512), roundedDown))
    }

    /// Caps output to the context remaining after the prompt has been tokenized.
    static func boundedGenerationTokens(
        promptTokenCount: Int,
        contextTokenLimit: Int,
        requestedMaximum: Int? = nil
    ) -> Int {
        guard promptTokenCount >= 0,
              contextTokenLimit > promptTokenCount else {
            return 0
        }
        let adaptiveMaximum = max(512, contextTokenLimit / 3)
        let generationTarget = requestedMaximum ?? adaptiveMaximum
        guard generationTarget > 0 else { return 0 }
        return min(generationTarget, contextTokenLimit - promptTokenCount)
    }

    private static func generateSynchronously(
        prompt: String,
        modelPath: String,
        maximumTokens: Int?
    ) throws -> String {
        Self.backendLock.lock()
        defer { Self.backendLock.unlock() }
        llama_backend_init()
        defer { llama_backend_free() }

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = 99
        guard let model = llama_model_load_from_file(modelPath, modelParams) else {
            throw SharkyLlamaEngineError.modelLoadFailed
        }
        defer { llama_model_free(model) }

        let trainedContextLimit = Int(llama_model_n_ctx_train(model))
        let preferredContextLimit = Self.recommendedContextTokens(
            trainedContextLimit: trainedContextLimit,
            embeddingDimension: Int(llama_model_n_embd(model)),
            layerCount: Int(llama_model_n_layer(model)),
            attentionHeadCount: Int(llama_model_n_head(model)),
            keyValueHeadCount: Int(llama_model_n_head_kv(model)),
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
        guard preferredContextLimit > 0,
              let preferredContext = UInt32(exactly: preferredContextLimit) else {
            throw SharkyLlamaEngineError.contextCreationFailed
        }

        var contextParams = llama_context_default_params()
        contextParams.n_ctx = preferredContext
        contextParams.n_batch = UInt32(min(Self.promptBatchSize, preferredContextLimit))

        var context = llama_init_from_model(model, contextParams)
        let minimumContextLimit = min(1_024, preferredContextLimit)
        while context == nil, Int(contextParams.n_ctx) > minimumContextLimit {
            let currentLimit = Int(contextParams.n_ctx)
            let halvedLimit = max(minimumContextLimit, (currentLimit / 2 / 512) * 512)
            contextParams.n_ctx = UInt32(halvedLimit)
            contextParams.n_batch = UInt32(min(Self.promptBatchSize, halvedLimit))
            context = llama_init_from_model(model, contextParams)
        }

        guard let context else {
            throw SharkyLlamaEngineError.contextCreationFailed
        }
        defer { llama_free(context) }

        let contextTokenLimit = Int(llama_n_ctx(context))
        let batchCapacity = Int(contextParams.n_batch)
        guard contextTokenLimit > 0,
              batchCapacity > 0,
              let promptByteCount = Int32(exactly: prompt.utf8.count) else {
            throw SharkyLlamaEngineError.promptTooLarge
        }

        let vocabulary = llama_model_get_vocab(model)
        // The token buffer is bounded by the actual context, not by an arbitrary UTF-8 byte limit.
        var tokens = [llama_token](repeating: 0, count: contextTokenLimit)
        let tokenCount = llama_tokenize(
            vocabulary,
            prompt,
            promptByteCount,
            &tokens,
            Int32(tokens.count),
            true,
            true
        )
        guard tokenCount > 0 else {
            if tokenCount < 0 {
                throw SharkyLlamaEngineError.promptTooLarge
            }
            throw SharkyLlamaEngineError.tokenizationFailed
        }

        let promptTokens = Array(tokens.prefix(Int(tokenCount)))
        let generationLimit = Self.boundedGenerationTokens(
            promptTokenCount: promptTokens.count,
            contextTokenLimit: contextTokenLimit,
            requestedMaximum: maximumTokens
        )
        guard generationLimit > 0 else {
            throw SharkyLlamaEngineError.promptTooLarge
        }

        var batch = llama_batch_init(Int32(batchCapacity), 0, 1)
        defer { llama_batch_free(batch) }

        // Evaluate long prompts in bounded batches. n_batch is a working-memory setting,
        // not a limit on the total project context.
        var promptOffset = 0
        while promptOffset < promptTokens.count {
            let chunkCount = min(batchCapacity, promptTokens.count - promptOffset)
            batch.n_tokens = Int32(chunkCount)

            for offset in 0..<chunkCount {
                let position = promptOffset + offset
                batch.token[offset] = promptTokens[position]
                batch.pos[offset] = Int32(position)
                batch.n_seq_id[offset] = 1
                if let sequenceLists = batch.seq_id,
                   let sequence = sequenceLists[offset] {
                    sequence[0] = 0
                }
                batch.logits[offset] = position == promptTokens.count - 1 ? 1 : 0
            }

            guard llama_decode(context, batch) == 0 else {
                throw SharkyLlamaEngineError.promptEvaluationFailed
            }
            promptOffset += chunkCount
        }

        let vocabularySize = Int(llama_vocab_n_tokens(vocabulary))
        guard vocabularySize > 0 else {
            throw SharkyLlamaEngineError.invalidVocabulary
        }

        var generatedBytes: [UInt8] = []
        var currentPosition = Int32(promptTokens.count)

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
        case .contextCreationFailed: "llama.cpp could not allocate a context for this model on this device. Try closing other apps or selecting a smaller model."
        case .promptTooLarge: "The request exceeds the context supported by this model on this device. Narrow the task or select a model with a larger context."
        case .tokenizationFailed: "llama.cpp could not tokenize the request."
        case .promptEvaluationFailed: "llama.cpp failed while evaluating the prompt."
        case .invalidVocabulary: "The selected model has an invalid vocabulary."
        case .generationFailed: "llama.cpp stopped while generating a response."
        case .emptyResponse: "The local model returned an empty response."
        }
    }
}
