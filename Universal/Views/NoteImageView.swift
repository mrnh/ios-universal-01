import SwiftUI
import UIKit

/// A stored photo, decoded off the main thread once per change of the data.
/// Fits into (or fills) whatever frame the caller gives it.
struct NoteImageView: View {
    let data: Data
    var contentMode: ContentMode = .fit

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Rectangle().fill(.fill.tertiary)
            }
        }
        .task(id: data) {
            image = await Self.decode(data)
        }
    }

    private static func decode(_ data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            UIImage(data: data)?.preparingForDisplay()
        }.value
    }
}

/// Shows a note's photos full screen. Swipe sideways between photos, pinch or double-tap
/// to zoom, drag to pan when zoomed, swipe down or tap Close to dismiss.
struct PhotoViewer: View {
    let photos: [Data]
    /// The photo shown; kept in sync so the stack can show the same photo afterwards.
    @Binding var index: Int

    @Environment(\.dismiss) private var dismiss
    @State private var isZoomed = false
    @State private var dismissDrag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
                .opacity(1 - min(dismissDrag / 400, 0.6))
                .ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(photos.indices, id: \.self) { position in
                    ZoomablePhoto(
                        data: photos[position],
                        isZoomed: position == index ? $isZoomed : .constant(false),
                        dismissDrag: $dismissDrag,
                        onDismiss: { dismiss() }
                    )
                    .tag(position)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
            .scrollDisabled(isZoomed)
            .offset(y: dismissDrag)
            .ignoresSafeArea()

            Button("Close", systemImage: "xmark") {
                dismiss()
            }
            .labelStyle(.iconOnly)
            .font(.title3.weight(.semibold))
            .frame(width: 44, height: 44)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .padding()
        }
        .statusBarHidden()
    }
}

/// One photo in the viewer, with its own zoom state.
private struct ZoomablePhoto: View {
    let data: Data
    @Binding var isZoomed: Bool
    @Binding var dismissDrag: CGFloat
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    private static let maxScale: CGFloat = 5

    var body: some View {
        NoteImageView(data: data)
            .scaleEffect(scale)
            .offset(offset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(magnify)
            .simultaneousGesture(drag)
            .onTapGesture(count: 2, perform: toggleZoom)
            .onChange(of: scale) { _, newScale in isZoomed = newScale > 1 }
            .accessibilityElement()
            .accessibilityLabel(Text("Photo"))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("photo.viewer")
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), Self.maxScale)
            }
            .onEnded { _ in
                lastScale = scale
                if scale == 1 { resetZoom() }
            }
    }

    private var drag: some Gesture {
        DragGesture()
            .onChanged { value in
                if scale > 1 {
                    offset = CGSize(
                        width: lastOffset.width + value.translation.width,
                        height: lastOffset.height + value.translation.height
                    )
                } else if abs(value.translation.height) > abs(value.translation.width) {
                    // Mostly vertical: swipe down to dismiss. Sideways swipes page instead.
                    dismissDrag = max(value.translation.height, 0)
                }
            }
            .onEnded { value in
                if scale > 1 {
                    lastOffset = offset
                } else if dismissDrag > 120 || (dismissDrag > 0 && value.predictedEndTranslation.height > 300) {
                    onDismiss()
                } else {
                    withAnimation(.snappy) { dismissDrag = 0 }
                }
            }
    }

    private func toggleZoom() {
        withAnimation(.snappy) {
            if scale > 1 {
                resetZoom()
            } else {
                scale = 2.5
                lastScale = 2.5
            }
        }
    }

    private func resetZoom() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }
}
