import MusicKit
@testable import MusicPlayer

struct PaginatedLibraryFixture {
    static let pageSize = 100
    static let entryCount = 10_000

    let entryPages: [[LibraryEntry]] = stride(from: 0, to: Self.entryCount, by: Self.pageSize).map { offset in
        (offset..<offset + Self.pageSize).map { index in
            LibraryFixture.entry("fixture-song-\(index)", title: "Track \(index)", artist: "Artist \(index % 600)")
        }
    }

    func songPages() throws -> [[Song]] {
        try entryPages.map { page in
            try page.map { entry in
                try MusicKitFixture.song(entry.songID, title: entry.title, artist: entry.artist ?? "", playable: true)
            }
        }
    }
}
