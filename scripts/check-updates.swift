import AppKit
import Foundation

private final class StubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil,
                                       headerFields: ["Retry-After": "120"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@main
struct UpdateChecks {
    @MainActor static func main() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let url = URL(string: "https://api.github.com")!
        func limit(_ code: Int, _ headers: [String: String] = [:], _ body: String = "") -> GitHubReleases.RateLimit? {
            let response = HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: headers)!
            return GitHubReleases.rateLimit(in: response, data: Data(body.utf8), now: now)
        }
        let primary = limit(403, ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1800001200", "Retry-After": "60"])
        precondition(primary?.retryAt == now.addingTimeInterval(1200) && primary?.isEstimated == false)
        precondition(limit(429, ["Retry-After": "90"])?.retryAt == now.addingTimeInterval(90))
        let httpDate = limit(403, ["Retry-After": "Fri, 15 Jan 2027 08:02:00 GMT"])
        precondition(httpDate?.retryAt == now.addingTimeInterval(120) && httpDate?.isEstimated == false)
        let unknown = limit(403, [:], #"{"message":"You have exceeded a secondary rate limit"}"#)
        precondition(unknown?.retryAt == now.addingTimeInterval(60) && unknown?.isEstimated == true)
        precondition(limit(403, [:], #"{"message":"Forbidden"}"#) == nil)
        precondition(limit(500, ["Retry-After": "60"]) == nil)
        precondition(limit(200, ["X-RateLimit-Remaining": "0"]) == nil)

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        do {
            _ = try await GitHubReleases(session: URLSession(configuration: config)).newest(after: ReleaseVersion("1.13.1")!)
            preconditionFailure("Expected a rate limit error")
        } catch let limit as GitHubReleases.RateLimit {
            precondition(limit.retryAt.timeIntervalSinceNow > 100)
        }

        precondition(AppUpdates.automaticCheckDelay(lastCheck: nil, now: now) == 0)
        precondition(AppUpdates.automaticCheckDelay(lastCheck: now.addingTimeInterval(-60), now: now) == 86_340)
        precondition(AppUpdates.automaticCheckDelay(lastCheck: now.addingTimeInterval(-86_400), now: now) == 0)
        precondition(AppUpdates.automaticCheckDelay(lastCheck: now.addingTimeInterval(60), now: now) == 0)

        var opened: URL?
        AppUpdates.handleDownloadChoice(.alertSecondButtonReturn, page: GitHubReleases.downloadPage) { opened = $0 }
        precondition(opened == nil)
        AppUpdates.handleDownloadChoice(.alertFirstButtonReturn, page: GitHubReleases.downloadPage) { opened = $0 }
        precondition(opened?.absoluteString == "https://github.com/tkwang0530/ArtaleCooltimer/releases/latest")
        print("PASS: rate-limit headers and fallback, ordinary errors, URLSession, 24-hour interval, and download choice")
    }
}
