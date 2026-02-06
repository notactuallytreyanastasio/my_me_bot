import MyMeBotCore
import SwiftUI

struct ModelDownloadView: View {
    @Bindable var service: ModelDownloadService

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            Text("MyMeBot")
                .font(.largeTitle.bold())

            Text("Download the AI model to get started")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            modelSizeLabel

            statusView

            actionButton
        }
        .padding(32)
        .onAppear {
            service.checkExistingModel()
        }
    }

    @ViewBuilder
    private var modelSizeLabel: some View {
        let info = defaultModelInfo()
        Text(
            "\(info.name) (\(formatFileSize(info.expectedSizeBytes)))"
        )
        .font(.caption)
        .foregroundStyle(.tertiary)
    }

    @ViewBuilder
    private var statusView: some View {
        switch service.state {
        case .notStarted:
            EmptyView()

        case let .downloading(progress):
            VStack(spacing: 8) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                Text(
                    formatDownloadProgress(service.state)
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

        case .verifying:
            ProgressView()
            Text("Verifying download...")
                .font(.caption)
                .foregroundStyle(.secondary)

        case .ready:
            Label("Model ready", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)

        case let .failed(error):
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.caption)
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch service.state {
        case .notStarted, .failed:
            Button("Download Model") {
                service.startDownload()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

        case .downloading:
            Button("Cancel", role: .cancel) {
                service.cancelDownload()
            }
            .buttonStyle(.bordered)

        case .verifying:
            EmptyView()

        case .ready:
            EmptyView()
        }
    }
}
