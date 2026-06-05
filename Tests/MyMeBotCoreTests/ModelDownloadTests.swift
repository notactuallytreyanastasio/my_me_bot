import Foundation
@testable import MyMeBotCore
import Testing

@Suite("Model Info Tests")
struct ModelInfoTests {
    @Test("Default model info has correct name")
    func defaultName() {
        let info = defaultModelInfo()
        #expect(info.name == "Gemma-4-E4B-it")
    }

    @Test("Default model info has GGUF filename")
    func defaultFilename() {
        let info = defaultModelInfo()
        #expect(info.filename.hasSuffix(".gguf"))
        #expect(info.filename.contains("E4B"))
    }

    @Test("Qwen fused model info is retained for rollback")
    func qwenRollbackInfo() {
        let info = qwenFusedModelInfo()
        #expect(info.name == "Bobby-Qwen3-8B-Fused")
        #expect(info.filename == "bobby-qwen3-8b-fused-q4km.gguf")
    }

    @Test("Default model info has HuggingFace URL")
    func defaultURL() {
        let info = defaultModelInfo()
        #expect(
            info.downloadURL.host?.contains("huggingface") == true
        )
    }

    @Test("Default model size is approximately 4.7GB")
    func defaultSize() {
        let info = defaultModelInfo()
        #expect(info.expectedSizeBytes > 4_000_000_000)
        #expect(info.expectedSizeBytes < 6_000_000_000)
    }
}

@Suite("Model File Path Tests")
struct ModelFilePathTests {
    @Test("Constructs correct path")
    func correctPath() {
        let dir = URL(fileURLWithPath: "/docs")
        let path = modelFilePath(
            filename: "model.gguf", in: dir
        )
        #expect(path.lastPathComponent == "model.gguf")
        #expect(
            path.deletingLastPathComponent().path == "/docs"
        )
    }

    @Test("isModelDownloaded returns true when file exists")
    func modelExists() {
        let dir = URL(fileURLWithPath: "/docs")
        let result = isModelDownloaded(
            filename: "model.gguf",
            in: dir
        ) { _ in true }
        #expect(result == true)
    }

    @Test("isModelDownloaded returns false when file missing")
    func modelMissing() {
        let dir = URL(fileURLWithPath: "/docs")
        let result = isModelDownloaded(
            filename: "model.gguf",
            in: dir
        ) { _ in false }
        #expect(result == false)
    }

    @Test("isModelDownloaded checks correct path")
    func checksCorrectPath() {
        let dir = URL(fileURLWithPath: "/docs")
        var checkedPath: URL?
        _ = isModelDownloaded(
            filename: "model.gguf",
            in: dir
        ) { url in
            checkedPath = url
            return false
        }
        #expect(
            checkedPath?.lastPathComponent == "model.gguf"
        )
    }
}

@Suite("Download Progress Formatting Tests")
struct DownloadProgressFormattingTests {
    @Test("Not started state")
    func notStarted() {
        let result = formatDownloadProgress(.notStarted)
        #expect(result == "Ready to download")
    }

    @Test("Downloading at 0%")
    func downloadingZero() {
        let result = formatDownloadProgress(
            .downloading(progress: 0.0)
        )
        #expect(result == "Downloading... 0%")
    }

    @Test("Downloading at 45%")
    func downloadingMid() {
        let result = formatDownloadProgress(
            .downloading(progress: 0.45)
        )
        #expect(result == "Downloading... 45%")
    }

    @Test("Downloading at 100%")
    func downloadingComplete() {
        let result = formatDownloadProgress(
            .downloading(progress: 1.0)
        )
        #expect(result == "Downloading... 100%")
    }

    @Test("Verifying state")
    func verifying() {
        let result = formatDownloadProgress(.verifying)
        #expect(result.contains("Verifying"))
    }

    @Test("Ready state")
    func ready() {
        let result = formatDownloadProgress(.ready)
        #expect(result == "Model ready")
    }

    @Test("Failed state includes error")
    func failed() {
        let result = formatDownloadProgress(
            .failed("Network timeout")
        )
        #expect(result.contains("Network timeout"))
        #expect(result.contains("failed"))
    }
}

@Suite("File Size Formatting Tests")
struct FileSizeFormattingTests {
    @Test("Formats gigabytes")
    func gigabytes() {
        let result = formatFileSize(2_684_354_560)
        #expect(result == "2.5 GB")
    }

    @Test("Formats exact gigabyte")
    func exactGigabyte() {
        let result = formatFileSize(1_073_741_824)
        #expect(result == "1.0 GB")
    }

    @Test("Formats megabytes")
    func megabytes() {
        let result = formatFileSize(524_288_000)
        #expect(result == "500 MB")
    }

    @Test("Formats small megabytes")
    func smallMegabytes() {
        let result = formatFileSize(10_485_760)
        #expect(result == "10 MB")
    }
}
