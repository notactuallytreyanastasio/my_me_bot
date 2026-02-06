import MyMeBotCore
import SwiftUI

struct ContentView: View {
    @Bindable var downloadService: ModelDownloadService
    @Bindable var modelManager: ModelManager

    @State private var chatViewModel: ChatViewModel?
    @State private var postViewModel: PostGenerationViewModel?
    @State private var importViewModel = ImportViewModel()
    @State private var selectedTab = 0
    @State private var modelLoadStarted = false

    var body: some View {
        Group {
            if downloadService.state != .ready {
                NavigationStack {
                    ModelDownloadView(service: downloadService)
                        .navigationTitle("MyMeBot")
                }
            } else if modelManager.isLoading {
                NavigationStack {
                    loadingView
                        .navigationTitle("MyMeBot")
                }
            } else {
                mainTabView
            }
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

    private var mainTabView: some View {
        TabView(selection: $selectedTab) {
            chatTab
            postTab
            importTab
            settingsTab
        }
    }

    private var chatTab: some View {
        NavigationStack {
            if let chatViewModel {
                ChatView(viewModel: chatViewModel)
            }
        }
        .tabItem {
            Label("Chat", systemImage: "bubble.left.and.bubble.right")
        }
        .tag(0)
    }

    private var postTab: some View {
        NavigationStack {
            if let postViewModel {
                GeneratePostView(viewModel: postViewModel)
            }
        }
        .tabItem {
            Label("Post", systemImage: "square.and.pencil")
        }
        .tag(1)
    }

    private var importTab: some View {
        NavigationStack {
            ImportDataView(viewModel: importViewModel)
        }
        .tabItem {
            Label("Import", systemImage: "square.and.arrow.down")
        }
        .tag(2)
    }

    private var settingsTab: some View {
        NavigationStack {
            SettingsView(modelManager: modelManager)
        }
        .tabItem {
            Label("Settings", systemImage: "gear")
        }
        .tag(3)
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
        guard !modelLoadStarted else { return }
        modelLoadStarted = true
        let path = downloadService.modelPath.path
        chatViewModel = ChatViewModel(
            modelManager: modelManager
        )
        postViewModel = PostGenerationViewModel(
            modelManager: modelManager
        )
        Task {
            await modelManager.loadModel(at: path)
        }
    }
}
