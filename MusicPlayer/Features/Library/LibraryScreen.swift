import SwiftUI
import UIKit

struct LibraryScreen: View {
    let model: LibraryScreenModel

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                LibrarySleeve(
                    canShuffle: model.canShuffle,
                    isShuffling: model.isShuffling,
                    shuffle: { perform(.shuffle) }
                )
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if model.isRefreshingLibrary {
                    ProgressView("Refreshing library…")
                        .controlSize(.small)
                        .font(.footnote)
                } else if let message = model.refreshFailure {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Couldn’t refresh the library")
                            .font(.subheadline.weight(.semibold))
                        Text(verbatim: message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Retry Library", action: refresh)
                    }
                }

                if model.phase == .ready {
                    Section {
                        ForEach(model.entries) { entry in
                            LibrarySongRow(entry: entry)
                        }
                    } header: {
                        HStack {
                            Text("Songs")
                                .foregroundStyle(.primary)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            Text("\(model.entries.count)")
                                .monospacedDigit()
                                .accessibilityLabel("\(model.entries.count) songs")
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                } else {
                    LibraryStatusView(
                        phase: model.phase,
                        connect: connect,
                        retry: refresh,
                        openSettings: openMusicSettings
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Library")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                NowPlayingBar(
                    playback: model.playback,
                    failure: model.playbackFailure,
                    isBusy: model.isPlaybackBusy,
                    canRetry: model.canRetryPlayback,
                    perform: perform,
                    retry: retryPlayback
                )
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await model.refreshAuthorization()
        }
        .task { await model.observePlayback() }
    }

    private func connect() {
        Task { await model.connect() }
    }

    private func refresh() {
        Task { await model.refreshAuthorization() }
    }

    private func perform(_ action: LibraryScreenModel.PlaybackAction) {
        Task { await model.performPlayback(action) }
    }

    private func retryPlayback() {
        Task { await model.retryPlayback() }
    }

    private func openMusicSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}
