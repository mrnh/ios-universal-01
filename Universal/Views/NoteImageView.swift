import SwiftUI
import UIKit

/// The image attached to a note, decoded once per change of the image data.
struct NoteImageView: View {
    let data: Data

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 420)
                    .clipShape(.rect(cornerRadius: 12))
                    .accessibilityLabel(Text("Photo"))
            } else {
                Color.clear
                    .frame(height: 160)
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
