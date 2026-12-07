import SwiftUI

@main
struct MusicPlayerApp: App {
    @State private var model = MusicPlayerServices.make().makeModel()

    var body: some Scene {
        WindowGroup {
            LibraryScreen(model: model)
        }
    }
}
