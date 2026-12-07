import SwiftUI

struct LibraryStatusView: View {
    let phase: LibraryScreenModel.Phase
    let connect: () -> Void
    let retry: () -> Void
    let openSettings: () -> Void

    var body: some View {
        switch phase {
        case .loading:
            ProgressView("Loading songs…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
        case .connecting:
            ProgressView("Waiting for Apple Music…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
        case .connect:
            LibraryNotice(
                title: "Connect your music",
                symbol: "music.note",
                detail: Text("Allow access to see the songs in your library and play them in a new order."),
                action: .init(title: "Connect Music", perform: connect)
            )
        case .denied:
            LibraryNotice(
                title: "Music access is off",
                symbol: "lock",
                detail: Text("Allow access to Media & Apple Music in Settings, then return to your library."),
                action: .init(title: "Open Settings", perform: openSettings)
            )
        case .restricted:
            LibraryNotice(
                title: "Music access is restricted",
                symbol: "lock.shield",
                detail: Text("This device doesn’t allow Music Player to access the music library.")
            )
        case .empty:
            LibraryNotice(
                title: "No playable songs",
                symbol: "music.note",
                detail: Text("Add songs to your library in Music, then reload to see them here."),
                action: .init(title: "Reload Library", perform: retry)
            )
        case .failed(let message):
            LibraryNotice(
                title: "Couldn’t load the library",
                symbol: "exclamationmark.circle",
                detail: Text(verbatim: message),
                action: .init(title: "Retry Library", perform: retry)
            )
        case .ready:
            EmptyView()
        }
    }
}
