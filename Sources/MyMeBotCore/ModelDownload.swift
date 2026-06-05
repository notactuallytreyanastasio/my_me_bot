import Foundation

// MARK: - Model Download State

/// State of the model download process.
public enum ModelDownloadState: Equatable, Sendable {
    case notStarted
    case downloading(progress: Double)
    case verifying
    case ready
    case failed(String)
}

// MARK: - Model Info

/// Information about a downloadable model.
public struct ModelInfo: Equatable, Sendable {
    public let name: String
    public let filename: String
    public let downloadURL: URL
    public let expectedSizeBytes: Int64

    public init(
        name: String,
        filename: String,
        downloadURL: URL,
        expectedSizeBytes: Int64
    ) {
        self.name = name
        self.filename = filename
        self.downloadURL = downloadURL
        self.expectedSizeBytes = expectedSizeBytes
    }
}

// MARK: - Pure Functions

/// Returns the default model info: base Gemma 4 E4B (instruction-tuned)
/// Q4_K_M. This is the on-device base model; the fused voice model
/// replaces it once the LoRA is trained. Text-only — the multimodal
/// projector (mmproj) is intentionally not downloaded.
public func defaultModelInfo() -> ModelInfo {
    gemmaE4BModelInfo()
}

/// Base Gemma 4 E4B instruction-tuned, Q4_K_M (~4.98 GB).
public func gemmaE4BModelInfo() -> ModelInfo {
    ModelInfo(
        name: "Gemma-4-E4B-it",
        filename: "gemma-4-E4B-it-Q4_K_M.gguf",
        // swiftlint:disable:next force_unwrapping
        downloadURL: URL(string: "https://huggingface.co/unsloth/gemma-4-E4B-it-GGUF/resolve/main/gemma-4-E4B-it-Q4_K_M.gguf")!,
        expectedSizeBytes: 4_977_169_568
    )
}

/// Previous model: Qwen3-8B fused (fine-tuned) Q4_K_M. Retained for
/// reference and rollback during the Gemma migration.
public func qwenFusedModelInfo() -> ModelInfo {
    ModelInfo(
        name: "Bobby-Qwen3-8B-Fused",
        filename: "bobby-qwen3-8b-fused-q4km.gguf",
        // swiftlint:disable:next force_unwrapping
        downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen3-8B-GGUF/resolve/main/Qwen3-8B-Q4_K_M.gguf")!,
        expectedSizeBytes: 5_045_723_136
    )
}

/// Builds the file path for a model in the given directory.
public func modelFilePath(
    filename: String,
    in documentsDir: URL
) -> URL {
    documentsDir.appendingPathComponent(filename)
}

/// Checks whether a model file exists at the expected path.
/// Uses an injected file-exists check for testability.
public func isModelDownloaded(
    filename: String,
    in documentsDir: URL,
    fileExists: (URL) -> Bool
) -> Bool {
    let path = modelFilePath(
        filename: filename, in: documentsDir
    )
    return fileExists(path)
}

/// Formats a download state into a user-facing string.
public func formatDownloadProgress(
    _ state: ModelDownloadState
) -> String {
    switch state {
    case .notStarted:
        return "Ready to download"
    case let .downloading(progress):
        let percent = Int(progress * 100)
        return "Downloading... \(percent)%"
    case .verifying:
        return "Verifying download..."
    case .ready:
        return "Model ready"
    case let .failed(error):
        return "Download failed: \(error)"
    }
}

/// Formats a byte count into a human-readable file size.
public func formatFileSize(_ bytes: Int64) -> String {
    let gigabyte: Int64 = 1_073_741_824
    let megabyte: Int64 = 1_048_576

    if bytes >= gigabyte {
        let size = Double(bytes) / Double(gigabyte)
        return String(format: "%.1f GB", size)
    }

    let size = Double(bytes) / Double(megabyte)
    return String(format: "%.0f MB", size)
}
