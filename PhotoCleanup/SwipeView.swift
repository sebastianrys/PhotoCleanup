import SwiftUI

/// The main screen: a stack of photo cards you swipe left (delete) or right (keep).
struct SwipeView: View {
    @Environment(PhotoLibrary.self) private var library
    @State private var dragOffset: CGSize = .zero
    @State private var isFlinging = false
    @State private var showingReview = false
    @State private var showingFilters = false

    private let threshold: CGFloat = 120

    /// -1 past the delete line, 1 past the keep line, 0 in between. Drives haptics.
    private var zone: Int {
        dragOffset.width > threshold ? 1 : dragOffset.width < -threshold ? -1 : 0
    }

    private var canSwipe: Bool { library.current != nil && !library.isLoading }

    var body: some View {
        VStack(spacing: 18) {
            header
            cardStack
            controls
            deleteBar
        }
        .padding(.bottom, 8)
        .sensoryFeedback(.impact(weight: .medium), trigger: zone) { _, new in new != 0 }
        .sheet(isPresented: $showingReview) {
            ReviewView()
        }
        .sheet(isPresented: $showingFilters) {
            FilterView(filter: library.filter)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Photo Cleanup")
                    .font(.title2.bold())
                Group {
                    if library.isLoading {
                        Text("Loading…")
                    } else {
                        Text("\(library.remaining) left · \(library.filter.summary)")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)

            Button {
                showingFilters = true
            } label: {
                Image(systemName: library.filter.isDefault
                      ? "line.3.horizontal.decrease.circle"
                      : "line.3.horizontal.decrease.circle.fill")
                    .font(.title2)
            }
            .accessibilityLabel("Filters")

            Menu {
                Section(cleanupStats) {
                    Button("Show Kept Photos Again", systemImage: "arrow.counterclockwise") {
                        library.forgetKept()
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    /// e.g. "12 deleted · 340 MB freed". Leaves the size out until there is one
    /// (deletions made before sizes were tracked count as zero).
    private var cleanupStats: String {
        let deleted = "\(library.deletedTotal) deleted"
        guard library.bytesFreed > 0 else { return deleted }
        return "\(deleted) · \(library.bytesFreed.formatted(.byteCount(style: .file))) freed"
    }

    // MARK: - Cards

    private var cardStack: some View {
        ZStack {
            if library.isLoading {
                LoadingView(progress: library.sizingProgress)
            } else {
                let cards = library.upcoming(3)
                if cards.isEmpty {
                    DoneView(
                        nothingFound: library.assets.isEmpty,
                        hasMarked: !library.markedForDeletion.isEmpty,
                        isFiltered: !library.filter.isDefault,
                        changeFilters: { showingFilters = true }
                    )
                }
                ForEach(Array(cards.enumerated()).reversed(), id: \.element.localIdentifier) { position, asset in
                    let isTop = position == 0
                    PhotoCard(asset: asset, offset: isTop ? dragOffset : .zero, threshold: threshold, isTop: isTop)
                        .scaleEffect(1 - CGFloat(position) * 0.05)
                        .offset(y: CGFloat(position) * 28)
                        .animation(.spring(duration: 0.35), value: position)
                        .offset(isTop ? dragOffset : .zero)
                        .rotationEffect(.degrees(isTop ? Double(dragOffset.width / 18) : 0), anchor: .bottom)
                        .gesture(drag, including: isTop && !isFlinging ? .all : .none)
                        .allowsHitTesting(isTop)
                }
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 20)
        .padding(.bottom, 24) // room for the cards peeking out underneath
    }

    private var drag: some Gesture {
        DragGesture()
            .onChanged { dragOffset = $0.translation }
            .onEnded { value in
                let distance = value.translation.width
                let flick = value.predictedEndTranslation.width
                if distance > threshold || flick > 500 {
                    fling(keep: true)
                } else if distance < -threshold || flick < -500 {
                    fling(keep: false)
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    /// Throws the top card off screen, then records the decision.
    private func fling(keep: Bool) {
        guard !isFlinging, canSwipe else { return }
        isFlinging = true
        withAnimation(.easeOut(duration: 0.25)) {
            dragOffset = CGSize(width: keep ? 1200 : -1200, height: dragOffset.height + 60)
        } completion: {
            library.decide(keep: keep)
            dragOffset = .zero
            isFlinging = false
        }
    }

    // MARK: - Buttons

    private var controls: some View {
        HStack(spacing: 32) {
            RoundButton(systemImage: "trash.fill", color: .red, size: 68) {
                fling(keep: false)
            }
            .accessibilityLabel("Delete")
            .disabled(!canSwipe)

            RoundButton(systemImage: "arrow.uturn.backward", color: .orange, size: 50) {
                withAnimation(.spring(duration: 0.35)) { library.undo() }
            }
            .accessibilityLabel("Undo")
            .disabled(!library.canUndo || isFlinging || library.isLoading)

            RoundButton(systemImage: "heart.fill", color: .green, size: 68) {
                fling(keep: true)
            }
            .accessibilityLabel("Keep")
            .disabled(!canSwipe)
        }
    }

    @ViewBuilder
    private var deleteBar: some View {
        let count = library.markedForDeletion.count
        if count > 0 {
            Button {
                showingReview = true
            } label: {
                Label("Review \(count) to Delete", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .contentTransition(.numericText())
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.red)
            .padding(.horizontal, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

private struct RoundButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(.background, in: Circle())
                .overlay(Circle().strokeBorder(color.opacity(0.35), lineWidth: 2))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.35)
    }
}

private struct LoadingView: View {
    let progress: Double?

    var body: some View {
        VStack(spacing: 14) {
            if let progress {
                ProgressView(value: progress)
                    .frame(maxWidth: 220)
                Text("Measuring file sizes…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
    }
}

private struct DoneView: View {
    /// The filter matched nothing at all (as opposed to everything being reviewed).
    let nothingFound: Bool
    let hasMarked: Bool
    let isFiltered: Bool
    let changeFilters: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: nothingFound ? "photo.on.rectangle.angled" : "sparkles")
                .font(.system(size: 60))
                .foregroundStyle(.tint)
            Text(nothingFound ? "Nothing to Review" : "All caught up!")
                .font(.title.bold())
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if isFiltered || nothingFound {
                Button("Change Filters", systemImage: "line.3.horizontal.decrease.circle", action: changeFilters)
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
            }
        }
        .padding()
    }

    private var message: String {
        if hasMarked { return "Review the photos you marked, then delete them in one go." }
        if nothingFound {
            return isFiltered ? "No photos match these filters." : "There are no photos left to review."
        }
        return isFiltered ? "You've gone through everything in this filter." : "You've gone through every photo."
    }
}
