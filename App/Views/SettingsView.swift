import MyMeBotCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var modelManager: ModelManager
    @State private var showFilePicker = false

    var body: some View {
        List {
            loraSection
            modelInfoSection
        }
        .navigationTitle("Settings")
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [
                UTType(filenameExtension: "gguf") ?? .data
            ]
        ) { result in
            handleAdapterImport(result)
        }
    }

    private var loraSection: some View {
        Section("LoRA Adapter") {
            if modelManager.isAdapterLoaded {
                adapterLoadedRow
            } else {
                noAdapterRow
            }
        }
    }

    private var adapterLoadedRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Adapter Active", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Spacer()
                Button("Remove") {
                    modelManager.unloadAdapter()
                }
                .foregroundStyle(.red)
            }

            if let path = modelManager.adapterPath {
                let filename = URL(fileURLWithPath: path).lastPathComponent
                Text(filename)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var noAdapterRow: some View {
        Button {
            showFilePicker = true
        } label: {
            Label(
                "Load LoRA Adapter",
                systemImage: "doc.badge.plus"
            )
        }
    }

    private var modelInfoSection: some View {
        Section("Model") {
            let info = defaultModelInfo()
            LabeledContent("Name", value: info.name)
            LabeledContent(
                "Size",
                value: formatFileSize(info.expectedSizeBytes)
            )
            LabeledContent(
                "Status",
                value: modelManager.isLoaded ? "Loaded" : "Not loaded"
            )
        }
    }

    private func handleAdapterImport(
        _ result: Result<URL, any Error>
    ) {
        switch result {
        case let .success(url):
            guard url.startAccessingSecurityScopedResource() else {
                return
            }
            defer { url.stopAccessingSecurityScopedResource() }

            let documentsDir = FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask
            )[0]
            let destURL = documentsDir.appendingPathComponent(
                url.lastPathComponent
            )

            do {
                if FileManager.default.fileExists(
                    atPath: destURL.path
                ) {
                    try FileManager.default.removeItem(at: destURL)
                }
                try FileManager.default.copyItem(
                    at: url, to: destURL
                )
                modelManager.loadAdapter(at: destURL.path)
            } catch {
                modelManager.loadError = error.localizedDescription
            }

        case .failure:
            break
        }
    }
}
