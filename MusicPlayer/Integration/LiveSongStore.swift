import MusicKit

@MainActor
final class LiveSongStore {
    enum ResolutionError: Error, Equatable {
        case staleGeneration
        case missingSong(String)
    }

    private var active: (generation: LibraryGeneration, songs: [String: Song])?

    func publish(_ songs: [Song]) -> LibraryGeneration {
        let generation = LibraryGeneration()
        let songsByID = Dictionary(songs.map { ($0.id.rawValue, $0) }, uniquingKeysWith: { _, latest in latest })
        active = (generation, songsByID)
        return generation
    }

    func invalidate() {
        active = nil
    }

    /// Resolve and assign the live queue in the same main-actor turn.
    func resolve(generation: LibraryGeneration, songIDs: [String]) throws -> [Song] {
        guard let active, active.generation == generation else {
            throw ResolutionError.staleGeneration
        }
        return try songIDs.map { id in
            guard let song = active.songs[id] else {
                throw ResolutionError.missingSong(id)
            }
            return song
        }
    }
}
