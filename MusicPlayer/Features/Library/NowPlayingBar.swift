import SwiftUI

struct NowPlayingBar: View {
    let playback: PlaybackState?
    let failure: LibraryScreenModel.PlaybackFailure?
    let isBusy: Bool
    let canRetry: Bool
    let perform: (LibraryScreenModel.PlaybackAction) -> Void
    let retry: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var hasPlayback: Bool {
        guard let playback else { return false }
        return playback.title != nil || playback.songID != nil
            || (playback.status != .stopped && playback.status != .unknown)
    }

    private var layout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        } else {
            AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        }
    }

    var body: some View {
        if hasPlayback || failure != nil {
            VStack(spacing: 0) {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    if let failure {
                        layout {
                            VStack(alignment: .leading, spacing: 3) {
                                Label("Playback couldn’t finish", systemImage: "exclamationmark.circle")
                                    .font(.subheadline.weight(.semibold))
                                Text(failure.message)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Button(failure.retryAction == .play ? "Retry Playback" : "Retry", action: retry)
                                .buttonStyle(.bordered)
                                .disabled(!canRetry)
                        }
                    }

                    if hasPlayback, let playback {
                        layout {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("NOW PLAYING")
                                    .font(.caption2.weight(.semibold).monospaced())
                                    .tracking(1.5)
                                    .foregroundStyle(.secondary)
                                    .accessibilityAddTraits(.isHeader)
                                Text(playback.title ?? "Track details unavailable")
                                    .font(.headline)
                                if let artist = playback.artist, !artist.isEmpty {
                                    Text(artist)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Text(statusLabel(playback.status))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            HStack(spacing: 8) {
                                if playback.status != .unknown {
                                    let isPlaying = playback.status == .playing
                                        || playback.status == .seekingForward || playback.status == .seekingBackward
                                    Button {
                                        perform(isPlaying ? .pause : .play)
                                    } label: {
                                        Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill")
                                            .labelStyle(.iconOnly)
                                            .frame(minWidth: 44, minHeight: 44)
                                    }
                                }
                                if playback.title != nil || playback.songID != nil {
                                    Button {
                                        perform(.skip)
                                    } label: {
                                        Label("Next Track", systemImage: "forward.end.fill")
                                            .labelStyle(.iconOnly)
                                            .frame(minWidth: 44, minHeight: 44)
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(.primary)
                            .disabled(isBusy)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(.regularMaterial)
        }
    }

    private func statusLabel(_ status: PlaybackState.Status) -> LocalizedStringKey {
        switch status {
        case .stopped: "Stopped"
        case .playing: "Playing"
        case .paused: "Paused"
        case .interrupted: "Interrupted"
        case .seekingForward: "Seeking forward"
        case .seekingBackward: "Seeking backward"
        case .unknown: "Playback status unavailable"
        }
    }
}
