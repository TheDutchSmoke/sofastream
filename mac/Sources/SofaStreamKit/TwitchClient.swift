import Foundation

/// Reads public channel status from Twitch. No account or token needed.
///
/// This is the endpoint of the Twitch website, which `tv` and Streamlink use too. It is not a
/// promised public API, so callers must keep working when it fails.
public struct TwitchClient: Sendable {
    /// Sends a request and returns the body. Tests replace it, so they never use the network.
    public typealias Transport = @Sendable (URLRequest) async throws -> Data

    public enum Failure: Error { case badAnswer }

    private static let endpoint = URL(string: "https://gql.twitch.tv/gql")!
    private static let webClientID = "kimne78kx3ncx6brgo4mv6wki5h1ko"
    private static let batchSize = 50
    private static let query = """
        query($logins: [String!]) { users(logins: $logins) { login displayName profileImageURL(width: 70) \
        stream { type viewersCount title createdAt game { name } } } }
        """

    private let transport: Transport

    public init(transport: @escaping Transport = TwitchClient.overNetwork) {
        self.transport = transport
    }

    public static let overNetwork: Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.badAnswer }
        return data
    }

    public func details(for logins: [String]) async throws -> [String: ChannelDetails] {
        var result: [String: ChannelDetails] = [:]
        for start in stride(from: 0, to: logins.count, by: Self.batchSize) {
            let batch = Array(logins[start..<min(start + Self.batchSize, logins.count)])
            let data = try await transport(Self.request(for: batch))
            result.merge(try Self.decode(data, asked: batch)) { _, new in new }
        }
        return result
    }

    static func request(for logins: [String]) throws -> URLRequest {
        struct Body: Encodable {
            let query: String
            let variables: [String: [String]]
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue(webClientID, forHTTPHeaderField: "Client-ID")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(query: query, variables: ["logins": logins]))
        return request
    }

    static func decode(_ data: Data, asked logins: [String]) throws -> [String: ChannelDetails] {
        struct Answer: Decodable {
            struct Payload: Decodable { let users: [User?] }
            struct User: Decodable {
                let login: String
                let displayName: String?
                let profileImageURL: String?
                let stream: Stream?
            }
            struct Stream: Decodable {
                struct Game: Decodable { let name: String? }
                let type: String?
                let viewersCount: Int?
                let title: String?
                let createdAt: String?
                let game: Game?
            }
            let data: Payload?
        }
        guard let users = try JSONDecoder().decode(Answer.self, from: data).data?.users else { throw Failure.badAnswer }

        var result: [String: ChannelDetails] = [:]
        for user in users.compactMap({ $0 }) {
            var state = ChannelState.offline
            if let stream = user.stream {
                // Reruns and other types are not live, and `tv` cannot promise them either.
                state = stream.type != "live" ? .unknown : .live(LiveInfo(
                    viewers: stream.viewersCount.flatMap { $0 >= 0 ? $0 : nil },
                    game: stream.game?.name.map(Display.clean),
                    title: stream.title.map(Display.clean),
                    startedAt: stream.createdAt.flatMap { try? Date($0, strategy: .iso8601) }))
            }
            let avatar = user.profileImageURL.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
            result[user.login.lowercased()] = ChannelDetails(
                displayName: user.displayName.map(Display.clean), avatar: avatar, state: state)
        }
        // Twitch answers null, in the same position, for a name that does not exist.
        if users.count == logins.count {
            for (login, user) in zip(logins, users) where user == nil && result[login] == nil {
                result[login] = ChannelDetails(state: .missing)
            }
        }
        return result
    }
}
