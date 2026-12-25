import SwiftUI

struct NowPlayingBar: View {
    let playback: PlaybackState?
    let failure: LibraryScreenModel.PlaybackFailure?
    let isBusy: Bool
    let canRetry: Bool
    let perform: (LibraryScreenModel.PlaybackAction) -> Void
    let retry: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var isVisible: Bool { failure != nil || playback.map(hasPlayback) == true }

    var body: some View {
        if let failure {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Playback couldn’t finish").font(.subheadline.weight(.semibold))
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text(failure.message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Playback couldn’t finish. \(failure.message)")

                Spacer(minLength: 0)
                Button(failure.retryStartsPlayback ? "Retry Playback" : "Retry", action: retry)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .disabled(!canRetry)
            }
            .padding(.horizontal, 14)
        } else if let playback, hasPlayback(playback) {
            HStack(spacing: 4) {
                if !dynamicTypeSize.isAccessibilitySize {
                    ArtworkTile(url: playback.artworkURL)
                        .frame(width: 34, height: 34)
                        .padding(.trailing, 4)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(playback.title ?? "Track details unavailable")
                        .font(.headline)
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text(playback.artist ?? statusLabel(playback.status))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(trackDescription(playback))
                .accessibilityIdentifier("player.track")

                Spacer(minLength: 0)
                controls(playback)
            }
            .padding(.horizontal, 10)
        }
    }

    private func hasPlayback(_ playback: PlaybackState) -> Bool {
        playback.title != nil || playback.songID != nil
            || (playback.status != .stopped && playback.status != .unknown)
    }

    private func controls(_ playback: PlaybackState) -> some View {
        HStack(spacing: 0) {
            if playback.title != nil || playback.songID != nil {
                Button {
                    perform(.previous)
                } label: {
                    Label("Previous Track", systemImage: "backward.end.fill")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
            }
            if playback.status != .unknown {
                let playing = playback.status == .playing
                    || playback.status == .seekingForward || playback.status == .seekingBackward
                Button {
                    perform(playing ? .pause : .play)
                } label: {
                    Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
            }
            if playback.title != nil || playback.songID != nil {
                Button {
                    perform(.skip)
                } label: {
                    Label("Next Track", systemImage: "forward.end.fill")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }

    private func trackDescription(_ playback: PlaybackState) -> String {
        let title = playback.title ?? String(localized: "Track details unavailable")
        return [title, playback.artist, statusLabel(playback.status)].compactMap { $0 }.joined(separator: ", ")
    }

    private func statusLabel(_ status: PlaybackState.Status) -> String {
        switch status {
        case .stopped: String(localized: "Stopped")
        case .playing: String(localized: "Playing")
        case .paused: String(localized: "Paused")
        case .interrupted: String(localized: "Interrupted")
        case .seekingForward: String(localized: "Seeking forward")
        case .seekingBackward: String(localized: "Seeking backward")
        case .unknown: String(localized: "Playback status unavailable")
        }
    }
}
