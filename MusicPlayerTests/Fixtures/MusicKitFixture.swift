import Foundation
import MusicKit

enum MusicKitFixture {
    static func song(_ id: String, title: String? = nil) throws -> Song {
        let data = try JSONSerialization.data(withJSONObject: [
            "id": id,
            "type": "songs",
            "attributes": ["name": title ?? id, "artistName": "Fixture Artist"],
        ])
        return try JSONDecoder().decode(Song.self, from: data)
    }
}
