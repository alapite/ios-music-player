#if DEBUG
import Foundation
import MusicKit
import OSLog

struct QueueSubmissionTrace {
    private struct Submission: Encodable {
        struct Track: Encodable {
            let songID: String
            let title: String
        }

        let submittedAt: Date
        let count: Int
        let songs: [Track]
    }

    let fileURL: URL

    static func requested(arguments: [String], directory: URL = .cachesDirectory) -> Self? {
        guard arguments.contains("-traceShuffleQueue") else { return nil }
        return Self(fileURL: directory.appending(path: "MusicPlayerShuffleTrace.json"))
    }

    func record(_ songs: [Song], submittedAt: Date) {
        let submission = Submission(
            submittedAt: submittedAt,
            count: songs.count,
            songs: songs.map { Submission.Track(songID: $0.id.rawValue, title: $0.title) }
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(submission).write(to: fileURL, options: .atomic)
        } catch {
            let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "MusicPlayer", category: "QueueTrace")
            logger.error("Could not save the shuffle trace: \(error.localizedDescription, privacy: .private)")
        }
    }
}
#endif
