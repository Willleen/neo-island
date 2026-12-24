import Foundation

/// A file or staged screenshot parked on the island's shelf.
struct ShelfItem: Equatable, Codable, Sendable, Identifiable {
    var id: UUID
    var path: String
    var addedAt: Date
    var bookmark: Data? = nil
    /// True only when Neo Island materialized an in-flight screenshot/image
    /// into its managed staging folder (so removing it cleans up the temp copy).
    /// Regular user files always have `isManagedCopy == false` and stay in place.
    var isManagedCopy: Bool = false

    var url: URL { URL(fileURLWithPath: path) }
    var displayName: String { url.lastPathComponent }
    var isImage: Bool { ShelfImageUtility.isImageFile(url) }

    init(
        id: UUID,
        path: String,
        addedAt: Date,
        bookmark: Data? = nil,
        isManagedCopy: Bool = false
    ) {
        self.id = id
        self.path = path
        self.addedAt = addedAt
        self.bookmark = bookmark
        self.isManagedCopy = isManagedCopy
    }

    private enum CodingKeys: String, CodingKey {
        case id, path, addedAt, bookmark, isManagedCopy
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        path = try container.decode(String.self, forKey: .path)
        addedAt = try container.decode(Date.self, forKey: .addedAt)
        bookmark = try container.decodeIfPresent(Data.self, forKey: .bookmark)
        isManagedCopy = try container.decodeIfPresent(Bool.self, forKey: .isManagedCopy) ?? false
    }
}
