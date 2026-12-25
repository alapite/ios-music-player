import Combine
import Foundation
import MusicKit
import SwiftUI
import Testing
import UIKit
@testable import MusicPlayer

/// The default run checks that each stage works at small sizes. Set `LIBRARY_BENCHMARKS=1` in an optimized
/// build to measure every size and enforce the computation targets, as `PERFORMANCE_REPORT.md` describes.
@MainActor
@Suite(.serialized)
struct LibraryBenchmarks {
    private nonisolated static let isMeasuring = ProcessInfo.processInfo.environment["LIBRARY_BENCHMARKS"] == "1"
    private nonisolated static let sizes = isMeasuring ? [100, 1_000, 5_000, 10_000, 50_000] : [100, 1_000]
    private nonisolated static let targets: [Int: Double] = [100: 10, 1_000: 50, 5_000: 150, 10_000: 300, 50_000: 1_500]

    @Test(arguments: sizes)
    func queuePipelineKeepsEveryEntry(_ size: Int) async throws {
        let entries = Self.library(size)
        let songs = try entries.map {
            try MusicKitFixture.song($0.songID, title: $0.title, artist: $0.artist ?? "", playable: true)
        }
        let store = LiveSongStore()
        let generation = store.publish(songs)
        let driver = CountingDriver()
        let player = LiveSystemMusicPlayer(store: store, driver: driver, notifications: NotificationCenter())
        var grouping: [Double] = [], ordering: [Double] = [], shuffle: [Double] = []
        var resolution: [Double] = [], submission: [Double] = [], queueBuild: [Double] = []
        var indexing: [Double] = [], searching: [Double] = []

        for seed in 0..<UInt64(Self.isMeasuring ? 15 : 1) {
            var generator = SplitMix64(seed: seed)
            let groups = Self.time(&grouping) { ArtistSpacingShuffle.groupByArtist(entries) }
            _ = Self.time(&ordering) { ArtistSpacingShuffle.interleave(groups, using: &generator) }
            let order = Self.time(&shuffle) { ArtistSpacingShuffle.order(entries, using: &generator) }
            let resolved = try Self.time(&resolution) { try store.resolve(generation: generation, songIDs: order.map(\.songID)) }
            _ = Self.time(&queueBuild) { MusicKit.MusicPlayer.Queue(for: resolved) }
            let start = ContinuousClock.now
            try await player.submitQueue(order, generation: generation)
            submission.append(Self.milliseconds(since: start))
            let query = Self.time(&indexing) { LibraryQuery(entries: entries) }
            _ = Self.time(&searching) { query.songs(matching: "track 1") }
            #expect(order.count == size)
            #expect(driver.lastCount == size)
        }

        if Self.isMeasuring {
            let median = Self.median(shuffle)
            #expect(median < Self.targets[size]!)
            let cells = [grouping, ordering, shuffle, resolution, queueBuild, submission, indexing, searching].map(Self.summary)
            print("BENCHMARK | \(size) | " + cells.joined(separator: " | ") + " |")
            let memory = Self.footprint()
            print("MEMORY | \(size) | " + String(format: "%.0f | %.0f |", memory.current, memory.peak))
        }
    }

    @Test func largeListsScrollWithoutLongStalls() async throws {
        let size = Self.isMeasuring ? 10_000 : 1_000
        let services = ListServices(entries: Self.library(size))
        let model = LibraryScreenModel(authorization: services, library: services, player: services,
                                       orderEntries: { Array($0.reversed()) })
        await model.refreshAuthorization()
        await model.performPlayback(.shuffle)
        await model.songSearch.search("")
        #expect(model.submittedPlayback?.entries.count == size)

        let frames = Self.isMeasuring ? 300 : 60
        let songs = try await ScrollProbe.run(NavigationStack { SongsScreen(model: model) }, frames: frames)
        let queue = try await ScrollProbe.run(NavigationStack { QueueScreen(model: model) }, frames: frames)

        #expect(songs.distance > 0)
        #expect(queue.distance > 0)
        if Self.isMeasuring {
            print("SCROLL | Songs | \(size) | \(songs) |")
            print("SCROLL | Queue | \(size) | \(queue) |")
        }
    }

    private static func library(_ size: Int) -> [LibraryEntry] {
        (0..<size).map {
            LibraryFixture.entry("\($0)", title: "Track \($0)", artist: "Artist \($0 % max(1, size / 20))", albumTitle: "Album \($0 / 12)")
        }
    }

    private static func time<Value>(_ samples: inout [Double], _ work: () throws -> Value) rethrows -> Value {
        let start = ContinuousClock.now
        let value = try work()
        samples.append(milliseconds(since: start))
        return value
    }

    private static func milliseconds(since start: ContinuousClock.Instant) -> Double {
        (ContinuousClock.now - start) / .milliseconds(1)
    }

    private static func median(_ samples: [Double]) -> Double { samples.sorted()[samples.count / 2] }

    private static func summary(_ samples: [Double]) -> String {
        String(format: "%.2f (%.2f)", median(samples), samples.max() ?? 0)
    }

    /// Current and lifetime-peak physical footprint of the test process, in megabytes.
    private static func footprint() -> (current: Double, peak: Double) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return (.nan, .nan) }
        return (Double(info.phys_footprint) / 1_048_576, Double(info.ledger_phys_footprint_peak) / 1_048_576)
    }
}

/// Scrolls the first scroll view in a hosted screen by a fixed step per frame and records main-thread frame gaps.
@MainActor
private final class ScrollProbe: NSObject {
    struct Result: CustomStringConvertible {
        let distance: Double
        let frames: Int
        let worstGap: Double
        let gapsOver50: Int

        var description: String {
            "\(frames) frames | worst gap \(String(format: "%.1f", worstGap)) ms | \(gapsOver50) gaps over 50 ms"
        }
    }

    private let scrollView: UIScrollView
    private var gaps: [Double] = []
    private var previous: CFTimeInterval?
    private var completion: CheckedContinuation<Void, Never>?

    private let frameLimit: Int

    private init(_ scrollView: UIScrollView, frames: Int) {
        self.scrollView = scrollView
        frameLimit = frames
    }

    static func run(_ screen: some View, frames: Int) async throws -> Result {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: screen)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var candidate: UIScrollView?
        for _ in 0..<50 where candidate == nil {
            try await Task.sleep(for: .milliseconds(100))
            candidate = scrollable(in: window)
        }
        let probe = ScrollProbe(try #require(candidate), frames: frames)
        let start = probe.scrollView.contentOffset.y
        await probe.scroll()
        return Result(distance: probe.scrollView.contentOffset.y - start, frames: probe.gaps.count,
                      worstGap: probe.gaps.max() ?? 0, gapsOver50: probe.gaps.count { $0 > 50 })
    }

    private static func scrollable(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView, scroll.contentSize.height > 2 * scroll.bounds.height, scroll.bounds.height > 0 {
            return scroll
        }
        return view.subviews.lazy.compactMap(scrollable).first
    }

    private func scroll() async {
        let link = CADisplayLink(target: self, selector: #selector(step))
        await withCheckedContinuation { continuation in
            completion = continuation
            link.add(to: .main, forMode: .common)
        }
        link.invalidate()
    }

    @objc private func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if let previous { gaps.append(1_000 * (now - previous)) }
        previous = now
        scrollView.contentOffset.y += 90
        if gaps.count >= frameLimit {
            completion?.resume()
            completion = nil
        }
    }
}

@MainActor
private final class ListServices: LibraryAuthorizing, LibraryLoading, MusicPlaying {
    let status: LibraryAuthorizationStatus = .authorized
    private let snapshot: LibrarySnapshot

    init(entries: [LibraryEntry]) { snapshot = LibraryFixture.snapshot(entries) }

    func request() async -> LibraryAuthorizationStatus { status }
    func load() async throws -> LibrarySnapshot { snapshot }
    func invalidate() {}
    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {}
    func playbackStates() -> AsyncStream<PlaybackState> { AsyncStream { $0.finish() } }
    func play() async throws {}
    func pause() {}
    func skipToNextEntry() async throws {}
    func skipToPreviousEntry() async throws {}
}

@MainActor
private final class CountingDriver: SystemPlaybackDriving {
    private(set) var lastCount = 0
    let playbackStatus: MusicKit.MusicPlayer.PlaybackStatus = .stopped
    let currentEntry: MusicKit.MusicPlayer.Queue.Entry? = nil

    func disableShuffle() {}
    func replaceQueue(with songs: [Song]) { lastCount = songs.count }
    func play() async throws {}
    func pause() {}
    func skipToNextEntry() async throws {}
    func skipToPreviousEntry() async throws {}
    func observeChanges(_ onChange: @escaping @MainActor () -> Void) -> AnyCancellable { AnyCancellable {} }
    func refreshObservation() {}
}
