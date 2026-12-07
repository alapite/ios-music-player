import SwiftUI

struct LibrarySongRow: View {
    let entry: LibraryEntry

    @ScaledMetric(relativeTo: .body) private var artworkSize = 38

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note")
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: artworkSize, height: artworkSize)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.body.weight(.medium))
                if let artist = entry.artist, !artist.isEmpty {
                    Text(artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
