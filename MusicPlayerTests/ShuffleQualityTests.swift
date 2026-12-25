import Foundation
import Testing
@testable import MusicPlayer

/// The default run uses fewer seeds for large fixtures. Set `SHUFFLE_FULL_STUDY=1` to use 100 seeds
/// everywhere, as `SHUFFLE_QUALITY_REPORT.md` describes.
struct ShuffleQualityTests {
    private static let isFullStudy = ProcessInfo.processInfo.environment["SHUFFLE_FULL_STUDY"] == "1"

    @Test func fixturesMatchTheDocumentedSizes() {
        let sizes = ShuffleFixture.allCases.map { [$0.artistCounts.reduce(0, +), $0.artistCounts.count] }

        #expect(sizes == [[100, 15], [1_000, 100], [10_000, 500], [5_000, 50], [1_000, 101], [10_000, 2_000], [50_000, 5_000]])
    }

    @Test func metricsMatchAHandCheckedOrder() {
        // A B A C C A A B
        let metrics = OrderMetrics(artists: [0, 1, 0, 2, 2, 0, 0, 1], largestArtist: 0)

        #expect(metrics.adjacentRepeats == 2)
        #expect(metrics.returnsWithinThree == 4)
        #expect(metrics.returnsWithinFive == 4)
        #expect(metrics.distinctInFirst25 == 3)
        #expect(metrics.largestArtistByQuarter == [0.25, 0.25, 0.25, 0.25])
    }

    @Test(arguments: ShuffleFixture.allCases)
    func everySeedPreservesTheLibraryWithMinimumRepeats(_ fixture: ShuffleFixture) {
        let entries = fixture.entries
        let counts = fixture.artistCounts
        let artistByIndex = counts.enumerated().flatMap { Array(repeating: $0.offset, count: $0.element) }
        let minimumRepeats = max(0, 2 * counts[0] - entries.count - 1)
        let seeds = Self.isFullStudy || entries.count <= 1_000 ? 100 : 3
        var smart = StudySummary(entryCount: entries.count)
        var random = StudySummary(entryCount: entries.count)

        for seed in 0..<UInt64(seeds) {
            var generator = SplitMix64(seed: seed)
            let order = ArtistSpacingShuffle.order(entries, using: &generator).map { Int($0.id)! }
            var baselineGenerator = SplitMix64(seed: seed)
            let baseline = Array(entries.indices).shuffled(using: &baselineGenerator)

            var seen = Array(repeating: false, count: entries.count)
            for index in order { seen[index] = true }
            #expect(order.count == entries.count && seen.allSatisfy { $0 }, "\(fixture.rawValue), seed \(seed)")

            let metrics = OrderMetrics(artists: order.map { artistByIndex[$0] }, largestArtist: 0)
            #expect(metrics.adjacentRepeats == minimumRepeats, "\(fixture.rawValue), seed \(seed)")
            smart.add(metrics, order: order)
            random.add(OrderMetrics(artists: baseline.map { artistByIndex[$0] }, largestArtist: 0), order: baseline)
        }

        var replay = SplitMix64(seed: 0)
        #expect(ArtistSpacingShuffle.order(entries, using: &replay).map { Int($0.id)! } == smart.firstOrder)
        #expect(smart.distinctOrders == seeds)
        print(smart.row(fixture: fixture.rawValue, algorithm: "Smart", seeds: seeds))
        print(random.row(fixture: fixture.rawValue, algorithm: "Random", seeds: seeds))
    }
}

struct OrderMetrics {
    private(set) var adjacentRepeats = 0
    /// Tracks whose artist already played one to three positions earlier.
    private(set) var returnsWithinThree = 0
    private(set) var returnsWithinFive = 0
    let distinctInFirst25: Int
    let distinctInFirst50: Int
    /// The share of the largest artist's songs that falls in each quarter of the queue.
    let largestArtistByQuarter: [Double]

    init(artists: [Int], largestArtist: Int) {
        var lastPosition = Array(repeating: -1, count: (artists.max() ?? 0) + 1)
        var quarters = [0, 0, 0, 0]
        for (position, artist) in artists.enumerated() {
            if lastPosition[artist] >= 0 {
                let distance = position - lastPosition[artist]
                if distance == 1 { adjacentRepeats += 1 }
                if distance <= 3 { returnsWithinThree += 1 }
                if distance <= 5 { returnsWithinFive += 1 }
            }
            lastPosition[artist] = position
            if artist == largestArtist { quarters[4 * position / artists.count] += 1 }
        }
        distinctInFirst25 = Set(artists.prefix(25)).count
        distinctInFirst50 = Set(artists.prefix(50)).count
        let total = Double(max(1, quarters.reduce(0, +)))
        largestArtistByQuarter = quarters.map { Double($0) / total }
    }
}

private struct StudySummary {
    let entryCount: Int
    private(set) var firstOrder: [Int] = []
    private var metrics: [OrderMetrics] = []
    private var orders: Set<[Int]> = []
    private var openings: [Set<Int>] = []

    init(entryCount: Int) { self.entryCount = entryCount }

    var distinctOrders: Int { orders.count }

    mutating func add(_ value: OrderMetrics, order: [Int]) {
        if metrics.isEmpty { firstOrder = order }
        metrics.append(value)
        orders.insert(order)
        openings.append(Set(order.prefix(25)))
    }

    /// A Markdown row: rates are percentages of all tracks, averaged over seeds.
    func row(fixture: String, algorithm: String, seeds: Int) -> String {
        func mean(_ value: (OrderMetrics) -> Double) -> Double { metrics.map(value).reduce(0, +) / Double(metrics.count) }
        func rate(_ value: (OrderMetrics) -> Int) -> String { format(100 * mean { Double(value($0)) } / Double(entryCount)) }
        let quarters = (0..<4).map { quarter in format(100 * mean { $0.largestArtistByQuarter[quarter] }) }
        let overlaps = zip(openings, openings.dropFirst()).map { Double($0.intersection($1).count) }
        let overlap = overlaps.reduce(0, +) / Double(max(1, overlaps.count))
        let cells = [
            fixture, algorithm, "\(seeds)", format(mean { Double($0.adjacentRepeats) }),
            rate(\.returnsWithinThree), rate(\.returnsWithinFive),
            format(mean { Double($0.distinctInFirst25) }), format(mean { Double($0.distinctInFirst50) }),
            quarters.joined(separator: " / "), format(overlap),
        ]
        return "QUALITY | " + cells.joined(separator: " | ") + " |"
    }

    private func format(_ value: Double) -> String { String(format: "%.1f", value) }
}
