import Foundation
import SwiftData

/// Sample data for SwiftUI previews.
///
/// Not limited to Debug builds: Release builds compile the `#Preview` blocks too.
@MainActor
enum PreviewData {
    static func container(withSamples: Bool = true) -> ModelContainer {
        do {
            let container = try NoteStore.makeContainer(inMemory: true)
            if withSamples {
                let now = Date.now
                let samples = [
                    Note(
                        title: "Weekend trip",
                        body: """
                        ## Packing
                        - [x] Rain jacket
                        - [ ] Hiking boots
                        - [ ] **Charger**

                        > Train leaves at *8:12* from platform 4.
                        """,
                        now: now
                    ),
                    Note(title: "Book ideas", body: "Ask Sam about *the novel* they mentioned.", now: now.addingTimeInterval(-86_400)),
                    Note(title: "", body: "A note without a title.", now: now.addingTimeInterval(-3 * 86_400)),
                    Note(title: "Recipe: Pancakes", body: "1. Flour\n2. Milk\n3. Eggs", now: now.addingTimeInterval(-20 * 86_400)),
                ]
                samples.forEach(container.mainContext.insert)
            }
            return container
        } catch {
            fatalError("Could not create the preview container: \(error)")
        }
    }
}
