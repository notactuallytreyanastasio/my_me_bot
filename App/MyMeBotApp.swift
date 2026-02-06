import SwiftData
import SwiftUI

@main
struct MyMeBotApp: App {
    @State private var downloadService = ModelDownloadService()
    @State private var modelManager = ModelManager()

    var body: some Scene {
        WindowGroup {
            ContentView(
                downloadService: downloadService,
                modelManager: modelManager
            )
        }
        .modelContainer(for: SavedPost.self)
    }
}
