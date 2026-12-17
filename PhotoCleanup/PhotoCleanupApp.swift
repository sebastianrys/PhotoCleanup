import SwiftUI

@main
struct PhotoCleanupApp: App {
    @State private var library = PhotoLibrary()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(library)
        }
    }
}
