import Combine
import MusicKit

@MainActor
protocol SystemPlaybackDriving {
    var playbackStatus: MusicKit.MusicPlayer.PlaybackStatus { get }
    var currentEntry: MusicKit.MusicPlayer.Queue.Entry? { get }

    func disableShuffle()
    func replaceQueue(with songs: [Song])
    func play() async throws
    func pause()
    func skipToNextEntry() async throws
    func skipToPreviousEntry() async throws

    func observeChanges(_ onChange: @escaping @MainActor () -> Void) -> AnyCancellable
    func refreshObservation()
}
