// LLM Model Manager for iOS
// Supports quantized models only (INT8/q4)

// MARK: - LLM Model Configuration
struct LLMModelConfiguration {
    let name: String
    let parameterCount: Int
    let modelSize: String
    let quantization: String  // Always INT8 (q4)
    let contextWindow: Int
    let supportsCode: Bool
    let supportsChat: Bool
}

private let modelConfigurations: [LLMModelType: LLMModelConfiguration] = {
    .qwen150MCoder: LLMModelConfiguration(
        name: "Qwen 150M Coder (INT8)",
        parameterCount: 150_000_000,
        modelSize: "~350MB (INT8 only)",
        quantization: "INT8 (q4)",
        contextWindow: 8192,
        supportsCode: true,
        supportsChat: true
    )
}

// MARK: - LLM Model Manager
@MainActor
@Observable
class LLMModelManager: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var isInference: Bool = false
    @Published var currentModel: LLMModelType = .qwen150MCoder
    @Published var modelInfo: LLMModelConfiguration?
    @Published var lastInference: LLMInferenceResult?
    @Published var errorMessage: String?
    @Published var inferenceHistory: [LLMInferenceResult] = []
    
    private let modelConfigurations: [LLMModelType: LLMModelConfiguration] = [
        .qwen150MCoder: LLMModelConfiguration(
            name: "Qwen 150M Coder (INT8)",
            parameterCount: 150_000_000,
            modelSize: "~350MB (INT8 only)",
            quantization: "INT8 (q4)",
            contextWindow: 8192,
            supportsCode: true,
            supportsChat: true
        )
    }
