import Foundation
import MusicKit

enum MusicKitFixture {
    static func song(
        _ id: String,
        title: String? = nil,
        artist: String = "Fixture Artist",
        playable: Bool = false,
        metadata: [String: Any] = [:]
    ) throws -> Song {
        var attributes = metadata
        attributes["name"] = title ?? id
        attributes["artistName"] = artist
        if playable {
            attributes["playParams"] = ["id": id, "kind": "song", "isLibrary": true]
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "id": id,
            "type": "songs",
            "attributes": attributes,
        ])
        return try JSONDecoder().decode(Song.self, from: data)
    }
}
