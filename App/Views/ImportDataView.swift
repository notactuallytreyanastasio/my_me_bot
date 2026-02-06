import MyMeBotCore
import SwiftUI
import UniformTypeIdentifiers

struct ImportDataView: View {
    @Bindable var viewModel: ImportViewModel
    @State private var showFilePicker = false

    var body: some View {
        List {
            importSection
            filesSection
        }
        .navigationTitle("Import Data")
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.json, .data]
        ) { result in
            if case let .success(url) = result {
                viewModel.importFile(from: url)
            }
        }
    }

    private var importSection: some View {
        Section {
            Button {
                showFilePicker = true
            } label: {
                Label(
                    "Import File",
                    systemImage: "doc.badge.plus"
                )
            }

            statusMessage
        } footer: {
            Text(
                "Import .gguf adapter files or "
                    + ".jsonl training data (ChatML format)."
            )
        }
    }

    @ViewBuilder
    private var statusMessage: some View {
        switch viewModel.importStatus {
        case .idle:
            EmptyView()
        case let .success(message):
            Label(message, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.caption)
        case let .failed(message):
            Label(message, systemImage: "xmark.circle.fill")
                .foregroundStyle(.red)
                .font(.caption)
        }
    }

    private var filesSection: some View {
        Section("Imported Files") {
            if viewModel.importedFiles.isEmpty {
                Text("No imported files")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.importedFiles) { file in
                    fileRow(file)
                }
                .onDelete { offsets in
                    for index in offsets {
                        viewModel.deleteFile(
                            viewModel.importedFiles[index]
                        )
                    }
                }
            }
        }
    }

    private func fileRow(
        _ file: ImportedFile
    ) -> some View {
        HStack {
            Image(
                systemName: file.type == .adapter
                    ? "cpu"
                    : "doc.text"
            )
            .foregroundStyle(
                file.type == .adapter ? .blue : .orange
            )

            VStack(alignment: .leading) {
                Text(file.name)
                    .font(.body)
                Text(formatFileSize(file.sizeBytes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
