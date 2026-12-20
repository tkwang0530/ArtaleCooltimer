import Foundation

struct ReleaseVersion: Comparable, CustomStringConvertible {
    private let parts: [Int]

    init?(_ tag: String) {
        let number = tag.hasPrefix("v") ? tag.dropFirst() : tag[...]
        let fields = number.split(separator: ".", omittingEmptySubsequences: false)
        let parts = fields.compactMap { field -> Int? in
            guard !field.isEmpty, field.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(field)
        }
        guard fields.count == 3, parts.count == 3 else { return nil }
        self.parts = parts
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.parts.lexicographicallyPrecedes(rhs.parts)
    }
}

struct GitHubReleases {
    struct Update {
        let version: ReleaseVersion
        let page: URL
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let state: String
        }
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
    }

    private static let repository = "tkwang0530/ArtaleCooltimer"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func newest(after current: ReleaseVersion) async throws -> Update? {
        let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases?per_page=30")!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try Self.newest(in: data, after: current)
    }

    static func newest(in data: Data, after current: ReleaseVersion) throws -> Update? {
        let releases = try JSONDecoder().decode([Release].self, from: data)
        return releases.compactMap { release -> Update? in
            guard !release.draft, !release.prerelease,
                  let version = ReleaseVersion(release.tag_name),
                  version > current, version != ReleaseVersion("1.9.0"),
                  release.assets.contains(where: { asset in
                      asset.state == "uploaded" && ["zip", "dmg"].contains {
                          asset.name == "CooldownTimer-\(version)-macOS-universal.\($0)"
                      }
                  }),
                  let page = URL(string: "https://github.com/\(repository)/releases/tag/\(release.tag_name)") else { return nil }
            return Update(version: version, page: page)
        }.max { $0.version < $1.version }
    }
}
