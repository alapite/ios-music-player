import Foundation

enum ArtistSpacingShuffle {
    static func order<Generator: RandomNumberGenerator>(
        _ entries: [LibraryEntry],
        using generator: inout Generator
    ) -> [LibraryEntry] {
        guard entries.count > 1 else { return entries }
        return interleave(groupByArtist(entries), using: &generator)
    }

    /// Orders every entry from the artist groups, keeping an artist's songs apart where possible.
    static func interleave<Generator: RandomNumberGenerator>(
        _ artistGroups: [[LibraryEntry]],
        using generator: inout Generator
    ) -> [LibraryEntry] {
        var groups = artistGroups
        for index in groups.indices {
            groups[index].shuffle(using: &generator)
        }

        var weights = ArtistGroupWeights(groups.map(\.count))
        var result: [LibraryEntry] = []
        result.reserveCapacity(weights.total)
        var previousGroup: ArtistGroupWeights.Group?
        while weights.total > 0 {
            let group = nextGroup(in: weights, after: previousGroup, using: &generator)
            result.append(groups[group.index].removeLast())
            weights.removeOne(from: group)
            // Decrementing a group does not move the start of its rank range.
            previousGroup = group
        }
        return result
    }

    static func groupByArtist(_ entries: [LibraryEntry]) -> [[LibraryEntry]] {
        var groups: [[LibraryEntry]] = []
        var indicesByArtist: [String: Int] = [:]
        let foldingLocale = Locale(identifier: "en_US_POSIX")

        for entry in entries {
            if let name = entry.artist?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                let key = name.folding(options: .caseInsensitive, locale: foldingLocale)
                if let index = indicesByArtist[key] {
                    groups[index].append(entry)
                    continue
                }
                indicesByArtist[key] = groups.count
            }
            // The array keeps first-appearance order; every unknown artist gets its own group.
            groups.append([entry])
        }
        return groups
    }

    private static func nextGroup<Generator: RandomNumberGenerator>(
        in weights: ArtistGroupWeights,
        after previousGroup: ArtistGroupWeights.Group?,
        using generator: inout Generator
    ) -> ArtistGroupWeights.Group {
        // Any group with more than half the songs must contain the midpoint rank.
        let halfway = weights.total / 2
        let middleGroup = weights.group(at: halfway)
        if middleGroup.index != previousGroup?.index, weights.count(in: middleGroup) > halfway {
            return middleGroup
        }

        let previousCount = previousGroup.map { weights.count(in: $0) } ?? 0
        let eligibleCount = weights.total - previousCount
        if eligibleCount == 0, let previousGroup {
            return previousGroup
        }

        // Draw from the eligible songs, then skip the previous group's range in the full index.
        let rank = Int.random(in: 0..<eligibleCount, using: &generator)
        let excludedStart = previousGroup?.firstRank ?? weights.total
        let fullRank = rank < excludedStart ? rank : rank + previousCount
        return weights.group(at: fullRank)
    }
}

/// A tree of remaining song counts. Leaves follow the input-derived artist group order.
private struct ArtistGroupWeights {
    struct Group {
        let index: Int
        let firstRank: Int
    }

    private let firstLeaf: Int
    private var totals: [Int]

    var total: Int { totals[1] }

    init(_ counts: [Int]) {
        var leafCount = 1
        while leafCount < counts.count {
            leafCount *= 2
        }
        firstLeaf = leafCount
        totals = Array(repeating: 0, count: 2 * leafCount)
        totals.replaceSubrange(leafCount..<(leafCount + counts.count), with: counts)
        for node in (1..<leafCount).reversed() {
            totals[node] = totals[2 * node] + totals[2 * node + 1]
        }
    }

    func count(in group: Group) -> Int {
        totals[firstLeaf + group.index]
    }

    func group(at rank: Int) -> Group {
        var node = 1
        var firstRank = 0
        while node < firstLeaf {
            let left = 2 * node
            let rightStart = firstRank + totals[left]
            if rank < rightStart {
                node = left
            } else {
                node = left + 1
                firstRank = rightStart
            }
        }
        return Group(index: node - firstLeaf, firstRank: firstRank)
    }

    mutating func removeOne(from group: Group) {
        var node = firstLeaf + group.index
        while node > 0 {
            totals[node] -= 1
            node /= 2
        }
    }
}
