import SwiftUI

struct QueueScreen: View {
    let model: LibraryScreenModel

    var body: some View {
        List {
            Section("Now Playing") {
                if let playback = model.playback, let title = playback.title {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.headline)
                        if let artist = playback.artist {
                            Text(artist).foregroundStyle(.secondary)
                        }
                    }
                } else if let status = model.playback?.status, status != .stopped, status != .unknown {
                    Text("Track details unavailable")
                } else {
                    Text("Nothing playing").foregroundStyle(.secondary)
                }
            }

            if let submission = model.submittedPlayback {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(submission.sourceTitle).font(.headline)
                        Text("^[\(submission.entries.count) song](inflect: true)").foregroundStyle(.secondary)
                        if submission.startFailed {
                            Label("Queue assigned. Playback didn’t start.", systemImage: "exclamationmark.circle")
                        }
                        Text("This is the order sent to Music. Changes made later aren’t shown.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(submission.entries.enumerated(), id: \.element.id) { offset, entry in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(offset + 1)").monospacedDigit().foregroundStyle(.secondary)
                            VStack(alignment: .leading) {
                                Text(entry.title)
                                if let artist = entry.artist {
                                    Text(artist).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text(submission.mode == .smartShuffle ? "Last shuffle" : "Last play order")
                        .accessibilityIdentifier("queue.submission")
                        .textCase(nil)
                }
            } else {
                Section {
                    Text("No order submitted yet").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Queue")
    }
}
