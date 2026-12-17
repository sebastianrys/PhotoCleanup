import Photos
import SwiftUI

/// Grid of photos marked for deletion. Tap one to keep it instead,
/// then delete the rest in a single batch.
struct ReviewView: View {
    @Environment(PhotoLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var isDeleting = false
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 105), spacing: 4)]

    var body: some View {
        let marked = library.markedForDeletion

        NavigationStack {
            Group {
                if marked.isEmpty {
                    ContentUnavailableView(
                        "Nothing to Delete",
                        systemImage: "checkmark.circle",
                        description: Text("Every photo you marked is being kept.")
                    )
                } else {
                    ScrollView {
                        Text("Tap a photo to keep it. Deleted photos stay in Recently Deleted for 30 days.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                            .padding(.bottom, 8)

                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(marked, id: \.localIdentifier) { asset in
                                Button {
                                    withAnimation { library.rescue(asset) }
                                } label: {
                                    AssetImageView(
                                        asset: asset,
                                        targetSize: ImageLoading.thumbnailSize,
                                        contentMode: .fill
                                    )
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(alignment: .topTrailing) {
                                        Image(systemName: "trash.circle.fill")
                                            .font(.title2)
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .red)
                                            .padding(6)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Keep this photo")
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
            }
            .navigationTitle("\(marked.count) to Delete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !marked.isEmpty {
                    Button(role: .destructive) {
                        Task { await delete() }
                    } label: {
                        Group {
                            if isDeleting {
                                ProgressView()
                            } else {
                                Text("Delete \(marked.count) \(marked.count == 1 ? "Photo" : "Photos")")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.red)
                    .disabled(isDeleting)
                    .padding()
                    .background(.bar)
                }
            }
            .alert("Couldn't Delete Photos", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await library.deleteMarked()
            dismiss()
        } catch let error as PHPhotosError where error.code == .userCancelled {
            // User tapped "Don't Allow" on the system prompt: keep everything marked.
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
