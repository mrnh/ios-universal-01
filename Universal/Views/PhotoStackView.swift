import SwiftUI

/// A note's photos as a small stack of cards. Flick the top card sideways to bring
/// the next (or previous) photo to the top; tap it to open it.
struct PhotoStackView: View {
    let photos: [NotePhoto]
    /// Index into `photos` of the photo on top.
    @Binding var topIndex: Int
    let onOpen: () -> Void

    @State private var dragOffset: CGFloat = 0

    static let cardSize: CGFloat = 96
    private static let visibleCardsBehind = 2

    var body: some View {
        ZStack {
            ForEach(Array(stackOrder.enumerated().reversed()), id: \.element.id) { depth, photo in
                card(for: photo, depth: depth)
            }
        }
        .frame(width: Self.cardSize + 10, height: Self.cardSize + 8)
        .overlay(alignment: .bottomTrailing) {
            if photos.count > 1 {
                Text("\(clampedIndex + 1)/\(photos.count)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.ultraThinMaterial, in: .capsule)
                    .padding(4)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
        .gesture(flick, including: photos.count > 1 ? .all : .subviews)
        .sensoryFeedback(.selection, trigger: clampedIndex)
        .accessibilityElement()
        .accessibilityLabel(photos.count > 1 ? Text("Photos") : Text("Photo"))
        .accessibilityValue(photos.count > 1 ? Text("\(clampedIndex + 1) of \(photos.count)") : Text(""))
        .accessibilityHint(Text("Opens the photo in full screen"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onOpen)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: show(offset: 1)
            case .decrement: show(offset: -1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("note.photo")
    }

    private var clampedIndex: Int {
        photos.isEmpty ? 0 : min(max(topIndex, 0), photos.count - 1)
    }

    /// The photos from the top card down, as far as they are visible.
    private var stackOrder: [NotePhoto] {
        guard !photos.isEmpty else { return [] }
        let count = min(photos.count, Self.visibleCardsBehind + 1)
        return (0..<count).map { photos[(clampedIndex + $0) % photos.count] }
    }

    private func card(for photo: NotePhoto, depth: Int) -> some View {
        let isTop = depth == 0
        let tilt: Double = depth == 0 ? 0 : (depth == 1 ? 4 : -4)
        return NoteImageView(data: photo.imageData, contentMode: .fill)
            .frame(width: Self.cardSize, height: Self.cardSize)
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.background, lineWidth: depth == 0 ? 0 : 1.5)
            }
            .shadow(color: .black.opacity(isTop ? 0.18 : 0.08), radius: isTop ? 4 : 2, y: 1)
            .rotationEffect(.degrees(tilt + (isTop ? Double(dragOffset) / 12 : 0)))
            .offset(x: isTop ? dragOffset : CGFloat(depth) * 3, y: isTop ? 0 : CGFloat(depth) * -2)
            .zIndex(Double(-depth))
    }

    private var flick: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                dragOffset = value.translation.width
            }
            .onEnded { value in
                let distance = value.predictedEndTranslation.width
                withAnimation(.snappy) {
                    if distance < -60 {
                        show(offset: 1)
                    } else if distance > 60 {
                        show(offset: -1)
                    }
                    dragOffset = 0
                }
            }
    }

    private func show(offset: Int) {
        guard !photos.isEmpty else { return }
        topIndex = (clampedIndex + offset + photos.count) % photos.count
    }
}
