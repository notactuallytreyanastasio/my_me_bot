import Foundation
import MyMeBotCore
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class ImportViewModel {
    var importStatus: ImportStatus = .idle
    var importedFiles: [ImportedFile] = []

    private let documentsDir: URL

    init(
        documentsDir: URL? = nil
    ) {
        self.documentsDir = documentsDir
            ?? FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask
            )[0]
        loadImportedFiles()
    }

    func importFile(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else {
            importStatus = .failed("Cannot access file")
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }

        let ext = url.pathExtension.lowercased()

        switch ext {
        case "gguf":
            importGGUF(from: url)
        case "jsonl":
            importJSONL(from: url)
        default:
            importStatus = .failed(
                "Unsupported file type: .\(ext). Use .gguf or .jsonl"
            )
        }
    }

    func deleteFile(_ file: ImportedFile) {
        try? FileManager.default.removeItem(at: file.url)
        importedFiles.removeAll { $0.id == file.id }
    }

    private func importGGUF(from url: URL) {
        let dest = documentsDir.appendingPathComponent(
            url.lastPathComponent
        )
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            importStatus = .success(
                "Imported adapter: \(url.lastPathComponent)"
            )
            loadImportedFiles()
        } catch {
            importStatus = .failed(error.localizedDescription)
        }
    }

    private func importJSONL(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let content = String(data: data, encoding: .utf8) ?? ""
            let lines = content.split(separator: "\n")

            guard !lines.isEmpty else {
                importStatus = .failed("JSONL file is empty")
                return
            }

            let decoder = JSONDecoder()
            for (index, line) in lines.prefix(5).enumerated() {
                do {
                    _ = try decoder.decode(
                        ChatMLExample.self,
                        from: Data(line.utf8)
                    )
                } catch {
                    importStatus = .failed(
                        "Invalid ChatML at line \(index + 1): "
                            + "\(error.localizedDescription)"
                    )
                    return
                }
            }

            let dest = documentsDir.appendingPathComponent(
                url.lastPathComponent
            )
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            importStatus = .success(
                "Imported \(lines.count) training examples"
            )
            loadImportedFiles()
        } catch {
            importStatus = .failed(error.localizedDescription)
        }
    }

    private func loadImportedFiles() {
        guard let contents = try? FileManager.default
            .contentsOfDirectory(
                at: documentsDir,
                includingPropertiesForKeys: [.fileSizeKey]
            )
        else {
            return
        }

        importedFiles = contents.compactMap { url in
            let ext = url.pathExtension.lowercased()
            guard ext == "gguf" || ext == "jsonl" else {
                return nil
            }
            let size = (try? url.resourceValues(
                forKeys: [.fileSizeKey]
            ).fileSize) ?? 0
            let type: ImportedFileType = ext == "gguf"
                ? .adapter
                : .trainingData
            return ImportedFile(
                url: url,
                name: url.lastPathComponent,
                type: type,
                sizeBytes: Int64(size)
            )
        }
    }
}

// MARK: - Import Types

enum ImportStatus: Equatable {
    case idle
    case success(String)
    case failed(String)
}

struct ImportedFile: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let name: String
    let type: ImportedFileType
    let sizeBytes: Int64

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}

enum ImportedFileType {
    case adapter
    case trainingData
}
