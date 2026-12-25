import Foundation
@testable import MusicPlayer

/// A synthetic library with a fixed artist distribution. The same case always produces the same entries.
enum ShuffleFixture: String, CaseIterable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"
    case artistHeavy = "Artist-heavy"
    case unbalanced = "Highly unbalanced"
    case longTail = "Long tail"
    case extreme = "Extreme"

    /// Songs per artist, largest first.
    var artistCounts: [Int] {
        switch self {
        case .small: Self.skewed(songs: 100, artists: 15, exponent: 0.8)
        case .medium: Self.skewed(songs: 1_000, artists: 100, exponent: 0.8)
        case .large: Self.skewed(songs: 10_000, artists: 500, exponent: 0.8)
        case .artistHeavy: Self.skewed(songs: 5_000, artists: 50, exponent: 1)
        case .unbalanced: [500] + Array(repeating: 5, count: 100)
        case .longTail: Self.skewed(songs: 10_000, artists: 2_000, exponent: 1)
        case .extreme: Self.skewed(songs: 50_000, artists: 5_000, exponent: 0.8)
        }
    }

    /// Entries grouped by artist. Each `occurrenceID` is the entry's index in this array.
    var entries: [LibraryEntry] {
        var entries: [LibraryEntry] = []
        for (artist, count) in artistCounts.enumerated() {
            for song in 0..<count {
                entries.append(LibraryFixture.entry("\(entries.count)", title: "Song \(artist)-\(song)", artist: "Artist \(artist)"))
            }
        }
        return entries
    }

    /// Every artist gets one song; the rest follow a power law, using largest-remainder rounding.
    private static func skewed(songs: Int, artists: Int, exponent: Double) -> [Int] {
        let weights = (1...artists).map { pow(Double($0), -exponent) }
        let scale = Double(songs - artists) / weights.reduce(0, +)
        let exact = weights.map { $0 * scale }
        var counts = exact.map { 1 + Int($0) }
        let remainders = exact.indices.sorted { lhs, rhs in
            let left = exact[lhs].truncatingRemainder(dividingBy: 1)
            let right = exact[rhs].truncatingRemainder(dividingBy: 1)
            return left == right ? lhs < rhs : left > right
        }
        for index in remainders.prefix(songs - counts.reduce(0, +)) { counts[index] += 1 }
        return counts
    }
}
