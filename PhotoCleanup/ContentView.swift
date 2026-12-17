import SwiftUI

struct ContentView: View {
    @Environment(PhotoLibrary.self) private var library
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch library.access {
            case .notDetermined:
                WelcomeView()
            case .denied:
                NoAccessView()
            case .granted, .limited:
                SwipeView()
            }
        }
        .task {
            if library.hasAccess { library.reload() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { library.refreshAccess() }
        }
    }
}

struct WelcomeView: View {
    @Environment(PhotoLibrary.self) private var library

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            Image(systemName: "photo.stack.fill")
                .font(.system(size: 76))
                .foregroundStyle(.tint)
            Text("Photo Cleanup")
                .font(.largeTitle.bold())

            VStack(alignment: .leading, spacing: 16) {
                Label {
                    Text("Swipe **left** to delete")
                } icon: {
                    Image(systemName: "arrow.left.circle.fill").foregroundStyle(.red)
                }
                Label {
                    Text("Swipe **right** to keep")
                } icon: {
                    Image(systemName: "arrow.right.circle.fill").foregroundStyle(.green)
                }
                Label {
                    Text("Nothing is deleted until you review and confirm")
                } icon: {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(.blue)
                }
            }
            .font(.body)

            Spacer()

            Button {
                Task { await library.start() }
            } label: {
                Text("Get Started").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
    }
}

struct NoAccessView: View {
    var body: some View {
        ContentUnavailableView {
            Label("No Photo Access", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("Allow access to your photos in Settings to start cleaning up.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

#Preview {
    ContentView().environment(PhotoLibrary())
}
