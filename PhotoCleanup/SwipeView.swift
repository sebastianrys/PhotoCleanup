import SwiftUI

/// The main screen: a stack of photo cards you swipe left (delete) or right (keep).
struct SwipeView: View {
    @Environment(PhotoLibrary.self) private var library
    @State private var dragOffset: CGSize = .zero
    @State private var isFlinging = false
    @State private var showingReview = false

    private let threshold: CGFloat = 120

    /// -1 past the delete line, 1 past the keep line, 0 in between. Drives haptics.
    private var zone: Int {
        dragOffset.width > threshold ? 1 : dragOffset.width < -threshold ? -1 : 0
    }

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
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Photo Cleanup")
                    .font(.title2.bold())
                Text("\(library.remaining) left to review")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            Menu {
                Section("\(library.deletedTotal) photos deleted so far") {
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

    // MARK: - Cards

    private var cardStack: some View {
        ZStack {
            let cards = library.upcoming(3)
            if cards.isEmpty {
                DoneView(hasMarked: !library.markedForDeletion.isEmpty)
            }
            ForEach(Array(cards.enumerated()).reversed(), id: \.element.localIdentifier) { position, asset in
                let isTop = position == 0
                PhotoCard(asset: asset, offset: isTop ? dragOffset : .zero, threshold: threshold)
                    .scaleEffect(1 - CGFloat(position) * 0.05)
                    .offset(y: CGFloat(position) * 28)
                    .animation(.spring(duration: 0.35), value: position)
                    .offset(isTop ? dragOffset : .zero)
                    .rotationEffect(.degrees(isTop ? Double(dragOffset.width / 18) : 0), anchor: .bottom)
                    .gesture(drag, including: isTop && !isFlinging ? .all : .none)
                    .allowsHitTesting(isTop)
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
        guard !isFlinging, library.current != nil else { return }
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
            .disabled(library.current == nil)

            RoundButton(systemImage: "arrow.uturn.backward", color: .orange, size: 50) {
                withAnimation(.spring(duration: 0.35)) { library.undo() }
            }
            .accessibilityLabel("Undo")
            .disabled(!library.canUndo || isFlinging)

            RoundButton(systemImage: "heart.fill", color: .green, size: 68) {
                fling(keep: true)
            }
            .accessibilityLabel("Keep")
            .disabled(library.current == nil)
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

private struct DoneView: View {
    let hasMarked: Bool

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 60))
                .foregroundStyle(.tint)
            Text("All caught up!")
                .font(.title.bold())
            Text(hasMarked
                 ? "Review the photos you marked, then delete them in one go."
                 : "You've gone through every photo.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
