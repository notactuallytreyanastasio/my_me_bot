import MyMeBotCore
import SwiftUI

struct ContentView: View {
    @Bindable var downloadService: ModelDownloadService
    @Bindable var modelManager: ModelManager

    @State private var chatViewModel: ChatViewModel?

    var body: some View {
        NavigationStack {
            Group {
                if downloadService.state != .ready {
                    ModelDownloadView(service: downloadService)
                } else if modelManager.isLoading {
                    loadingView
                } else if let chatViewModel {
                    ChatView(viewModel: chatViewModel)
                } else {
                    loadingView
                }
            }
            .navigationTitle("MyMeBot")
        }
        .onChange(of: downloadService.state) {
            if downloadService.state == .ready, !modelManager.isLoaded {
                loadModel()
            }
        }
        .onAppear {
            downloadService.checkExistingModel()
            if downloadService.state == .ready, !modelManager.isLoaded {
                loadModel()
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Loading model...")
                .foregroundStyle(.secondary)
            if let error = modelManager.loadError {
                Label(
                    error,
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.red)
                .font(.caption)
            }
        }
    }

    private func loadModel() {
        let path = downloadService.modelPath.path
        chatViewModel = ChatViewModel(
            modelManager: modelManager
        )
        Task {
            await modelManager.loadModel(at: path)
        }
    }
}
