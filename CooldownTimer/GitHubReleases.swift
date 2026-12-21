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

    struct RateLimit: Error {
        let retryAt: Date
        let isEstimated: Bool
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
    static let downloadPage = URL(string: "https://github.com/\(repository)/releases/latest")!
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func newest(after current: ReleaseVersion) async throws -> Update? {
        let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases?per_page=30")!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if let limit = Self.rateLimit(in: http, data: data) { throw limit }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try Self.newest(in: data, after: current)
    }

    static func rateLimit(in response: HTTPURLResponse, data: Data, now: Date = Date()) -> RateLimit? {
        guard response.statusCode == 403 || response.statusCode == 429 else { return nil }
        let primaryLimit = response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0"
        let retryAfter = response.value(forHTTPHeaderField: "Retry-After")
        struct ErrorBody: Decodable { let message: String }
        let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.message.lowercased() ?? ""
        guard primaryLimit || response.statusCode == 429 || retryAfter != nil ||
              message.contains("rate limit") || message.contains("abuse detection") else { return nil }

        let dateFormat = DateFormatter()
        dateFormat.locale = Locale(identifier: "en_US_POSIX")
        dateFormat.timeZone = TimeZone(secondsFromGMT: 0)
        dateFormat.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss zzz"
        var deadlines: [Date] = []
        if let retryAfter {
            if let seconds = Int(retryAfter), seconds >= 0 {
                deadlines.append(now.addingTimeInterval(TimeInterval(seconds)))
            } else if let date = dateFormat.date(from: retryAfter) {
                deadlines.append(date)
            }
        }
        if primaryLimit, let value = response.value(forHTTPHeaderField: "X-RateLimit-Reset"),
           let seconds = Int(value), seconds > 0 {
            deadlines.append(Date(timeIntervalSince1970: TimeInterval(seconds)))
        }
        if let deadline = deadlines.max(), deadline > now {
            return RateLimit(retryAt: deadline, isEstimated: false)
        }
        return RateLimit(retryAt: now.addingTimeInterval(60), isEstimated: true)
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
