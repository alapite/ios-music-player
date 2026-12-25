import SwiftUI

struct QueueScreen: View {
    let model: LibraryScreenModel

    var body: some View {
        ScrollViewReader { scrolling in
            list
                .toolbar {
                    if let submission = model.submittedPlayback, case .current(let index) = model.submittedPosition {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Show Current Song", systemImage: "scope") {
                                scrolling.scrollTo(submission.entries[index].id, anchor: .center)
                            }
                            .accessibilityIdentifier("queue.showCurrent")
                        }
                    }
                }
        }
        .navigationTitle("Queue")
    }

    private var list: some View {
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
                let position = model.submittedPosition
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(submission.sourceTitle).font(.headline)
                        Text("^[\(submission.entries.count) song](inflect: true)").foregroundStyle(.secondary)
                        if submission.startFailed {
                            Label("Queue assigned. Playback didn’t start.", systemImage: "exclamationmark.circle")
                        }
                        if let description = describe(position, in: submission) {
                            Text(description)
                                .accessibilityIdentifier("queue.position")
                        }
                        Text("This is the order sent to Music. Changes made later aren’t shown.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(submission.entries.enumerated(), id: \.element.id) { offset, entry in
                        SubmittedSongRow(number: offset + 1, entry: entry, isCurrent: position == .current(index: offset))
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
    }

    /// Only claims a position the song ID can prove; the live system queue isn't visible to the app.
    private func describe(_ position: SubmittedPlayback.Position, in submission: SubmittedPlayback) -> LocalizedStringKey? {
        switch position {
        case .unknown:
            return nil
        case .notInOrder:
            return "The current song doesn’t match this order. Playback may have changed in Music."
        case .repeated:
            return "This song appears more than once, so its position isn’t known."
        case .current(let index):
            let count = submission.entries.count
            guard submission.entries.indices.contains(index + 1) else {
                return "Song \(index + 1) of \(count). This is the last song in this order."
            }
            return "Song \(index + 1) of \(count). Next in this order: \(submission.entries[index + 1].title)"
        }
    }
}

private struct SubmittedSongRow: View {
    let number: Int
    let entry: LibraryEntry
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").monospacedDigit().foregroundStyle(.secondary)
            VStack(alignment: .leading) {
                Text(entry.title).fontWeight(isCurrent ? .semibold : nil)
                if let artist = entry.artist {
                    Text(artist).font(.subheadline).foregroundStyle(.secondary)
                }
                if isCurrent {
                    Label("Now Playing", systemImage: "waveform")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(isCurrent ? "queue.current" : "")
    }
}
