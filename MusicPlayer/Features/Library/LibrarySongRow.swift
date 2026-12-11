import SwiftUI

struct LibrarySongRow: View {
    let entry: LibraryEntry
    var showsAlbum = true
    var trackNumber: Int? = nil
    var isCurrent = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var duration: String? {
        guard let seconds = entry.duration, seconds.isFinite, seconds > 0 else { return nil }
        return Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }

    var body: some View {
        HStack(spacing: 12) {
            if let trackNumber {
                Text("\(trackNumber)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Track \(trackNumber)")
            }
            ArtworkTile(url: entry.thumbnailURL)
                .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.body.weight(.medium))
                let metadata = [entry.artist, showsAlbum ? entry.albumTitle : nil]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                if !metadata.isEmpty {
                    Text(metadata)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if isCurrent {
                    Label("Now Playing", systemImage: "waveform")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if dynamicTypeSize.isAccessibilitySize, let duration {
                    Text(duration).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize, let duration {
                Spacer(minLength: 4)
                Text(duration).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
