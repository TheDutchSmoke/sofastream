import Foundation
import Testing
@testable import SofaStreamKit

@Suite struct KitTests {
    @Test(arguments: [
        ("ohnePixel", "ohnepixel"), (" @chess ", "chess"), ("https://www.twitch.tv/Chess?x=1", "chess"),
        ("m.twitch.tv/chess/", "chess"),
    ])
    func acceptsNamesAndLinks(input: String, login: String) {
        #expect(ChannelName.parse(input) == login)
    }

    @Test(arguments: [
        "", "twee woorden", "naam;rm", "https://example.com/chess", "https://twitch.tv/videos/123", "twitch.tv/directory",
        "https://twitch.tv@example.com/chess", "https://me@twitch.tv/chess", "--help", String(repeating: "a", count: 26),
    ])
    func refusesEverythingElse(input: String) {
        #expect(ChannelName.parse(input) == nil)
    }

    private func live(_ login: String, _ viewers: Int, star: Bool = false, game: String = "Chess") -> Channel {
        Channel(login: login, isStarred: star, details: .init(state: .live(.init(viewers: viewers, game: game))))
    }

    @Test func starsFirstThenViewers() {
        let groups = ChannelGroups([
            live("klein", 5), live("groot", 900), live("ster", 1, star: true),
            Channel(login: "weg", details: .init(state: .offline)), Channel(login: "nieuw"),
        ])
        #expect(groups.live.map(\.login) == ["ster", "groot", "klein"])
        #expect(groups.offline.map(\.login) == ["weg"])
        #expect(groups.unknown.map(\.login) == ["nieuw"])
    }

    @Test func searchesNameAndGame() {
        let channels = [live("een", 1, game: "Counter-Strike"), live("twee", 2)]
        #expect(ChannelGroups(channels, matching: " COUNTER ").live.map(\.login) == ["een"])
        #expect(ChannelGroups(channels, matching: "twe").live.map(\.login) == ["twee"])
    }

    @Test func readsTwitchAnswer() async throws {
        let json = """
            {"data":{"users":[
              {"login":"a","displayName":"A","profileImageURL":"https://example.com/a.png","stream":
                {"type":"live","viewersCount":12,"title":"Hoi\\n\\u202eallemaal","createdAt":"2026-12-20T19:00:00Z","game":{"name":"Chess"}}},
              {"login":"b","displayName":"B","profileImageURL":"file:///etc/passwd","stream":null},
              null]}}
            """
        let client = TwitchClient { _ in Data(json.utf8) }
        let result = try await client.details(for: ["a", "b", "c"])
        let start = try Date("2026-12-20T19:00:00Z", strategy: .iso8601)
        #expect(result["a"]?.state == .live(.init(viewers: 12, game: "Chess", title: "Hoi allemaal", startedAt: start)))
        #expect(result["b"]?.state == .offline)
        #expect(result["b"]?.avatar == nil)
        #expect(result["c"]?.state == .missing)
    }

    @Test func asksInBatchesOfFifty() async throws {
        actor Counter { var sizes: [Int] = []; func add(_ size: Int) { sizes.append(size) } }
        let counter = Counter()
        let client = TwitchClient { request in
            struct Body: Decodable { let variables: [String: [String]] }
            let body = try JSONDecoder().decode(Body.self, from: request.httpBody ?? Data())
            await counter.add(body.variables["logins"]?.count ?? 0)
            return Data(#"{"data":{"users":[]}}"#.utf8)
        }
        _ = try await client.details(for: (0..<79).map { "kanaal\($0)" })
        #expect(await counter.sizes == [50, 29])
    }

    @Test func searchesAllOfTwitch() async throws {
        let stream = #"{"type":"live","viewersCount":7,"title":"t","createdAt":"2026-12-20T19:00:00Z","game":{"name":"Chess"}}"#
        let json = """
            {"data":{
              "searchStreams":{"edges":[{"node":{"broadcaster":{"login":"a","displayName":"A","stream":\(stream)}}},{"node":{"broadcaster":null}}]},
              "searchUsers":{"edges":[{"node":{"login":"a","displayName":"A","stream":\(stream)}},{"node":{"login":"b","displayName":"B","stream":null}}]},
              "game":{"streams":{"edges":[{"node":{"broadcaster":{"login":"c","displayName":"C","stream":\(stream)}}}]}}}}
            """
        let found = try await TwitchClient { _ in Data(json.utf8) }.search("chess")
        #expect(found.map(\.login) == ["a", "c", "b"])
        #expect(found.map { $0.live?.viewers } == [7, 7, nil])
    }

    @Test func searchWithoutGameOrResults() async throws {
        let json = #"{"data":{"searchStreams":{"edges":[]},"searchUsers":{"edges":[]},"game":null}}"#
        #expect(try await TwitchClient { _ in Data(json.utf8) }.search("niets").isEmpty)
    }

    @Test func reportsBadAnswer() async {
        let client = TwitchClient { _ in Data(#"{"errors":[{"message":"nee"}]}"#.utf8) }
        await #expect(throws: (any Error).self) { try await client.details(for: ["a"]) }
    }

    @Test func showsUptime() {
        let now = Date(timeIntervalSince1970: 100_000)
        #expect(Display.uptime(since: now - 59 * 60, now: now) == "59m")
        #expect(Display.uptime(since: now - (2 * 60 + 4) * 60, now: now) == "2u 04m")
        #expect(Display.uptime(since: now + 60, now: now) == nil)
    }
}
