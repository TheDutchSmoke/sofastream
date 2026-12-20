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
    private static let userFields = """
        login displayName profileImageURL(width: 70) \
        stream { type viewersCount title createdAt game { name } }
        """
    private static let statusQuery = "query($logins: [String!]) { users(logins: $logins) { \(userFields) } }"
    private static let searchQuery = """
        query($text: String!) { \
        searchStreams(userQuery: $text, first: 25) { edges { node { broadcaster { \(userFields) } } } } \
        searchUsers(userQuery: $text, first: 15) { edges { node { \(userFields) } } } \
        game(name: $text) { streams(first: 25) { edges { node { broadcaster { \(userFields) } } } } } }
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

    /// The status of channels you know by name.
    public func details(for logins: [String]) async throws -> [String: ChannelDetails] {
        var result: [String: ChannelDetails] = [:]
        for start in stride(from: 0, to: logins.count, by: Self.batchSize) {
            let batch = Array(logins[start..<min(start + Self.batchSize, logins.count)])
            let answer: StatusAnswer = try await ask(Self.statusQuery, ["logins": batch])
            for user in answer.users.compactMap(\.self) { result[user.login.lowercased()] = user.details }
            // Twitch answers null, in the same position, for a name that does not exist.
            if answer.users.count == batch.count {
                for (login, user) in zip(batch, answer.users) where user == nil && result[login] == nil {
                    result[login] = ChannelDetails(state: .missing)
                }
            }
        }
        return result
    }

    /// Channels anywhere on Twitch: live streams and names that match, and streams of a game with this name.
    public func search(_ text: String) async throws -> [Channel] {
        let answer: SearchAnswer = try await ask(Self.searchQuery, ["text": text])
        let streams = [answer.searchStreams, answer.game?.streams].compactMap(\.self).flatMap(\.nodes).map(\.broadcaster)
        var seen: Set<String> = []
        return (streams + (answer.searchUsers?.nodes ?? [])).compactMap { user in
            // Only names that `tv` accepts; a channel is listed once.
            guard let user, let login = ChannelName.parse(user.login), seen.insert(login).inserted else { return nil }
            return Channel(login: login, details: user.details)
        }
    }

    private func ask<Answer: Decodable>(_ query: String, _ variables: [String: some Encodable]) async throws -> Answer {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue(Self.webClientID, forHTTPHeaderField: "Client-ID")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Question(query: query, variables: variables))
        let reply = try JSONDecoder().decode(Reply<Answer>.self, from: try await transport(request))
        guard let data = reply.data else { throw Failure.badAnswer }
        return data
    }
}

// MARK: The shape of Twitch's answers

private struct Question<Value: Encodable>: Encodable {
    let query: String
    let variables: [String: Value]
}

private struct Reply<Answer: Decodable>: Decodable { let data: Answer? }

private struct StatusAnswer: Decodable { let users: [User?] }

private struct SearchAnswer: Decodable {
    struct Broadcast: Decodable { let broadcaster: User? }
    struct Game: Decodable { let streams: Edges<Broadcast>? }
    let searchStreams: Edges<Broadcast>?
    let searchUsers: Edges<User>?
    let game: Game?
}

private struct Edges<Node: Decodable>: Decodable {
    struct Edge: Decodable { let node: Node? }
    let edges: [Edge?]?
    var nodes: [Node] { (edges ?? []).compactMap { $0?.node } }
}

private struct User: Decodable {
    struct Stream: Decodable {
        struct Game: Decodable { let name: String? }
        let type: String?
        let viewersCount: Int?
        let title: String?
        let createdAt: String?
        let game: Game?
    }

    let login: String
    let displayName: String?
    let profileImageURL: String?
    let stream: Stream?

    var details: ChannelDetails {
        let avatar = profileImageURL.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        return ChannelDetails(displayName: displayName.map(Display.clean), avatar: avatar, state: state)
    }

    private var state: ChannelState {
        guard let stream else { return .offline }
        // Reruns and other types are not live, and `tv` cannot promise them either.
        guard stream.type == "live" else { return .unknown }
        return .live(LiveInfo(
            viewers: stream.viewersCount.flatMap { $0 >= 0 ? $0 : nil },
            game: stream.game?.name.map(Display.clean),
            title: stream.title.map(Display.clean),
            startedAt: stream.createdAt.flatMap { try? Date($0, strategy: .iso8601) }))
    }
}
