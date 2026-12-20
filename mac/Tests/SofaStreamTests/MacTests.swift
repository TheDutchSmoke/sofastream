import Foundation
import Testing
@testable import SofaStreamMac

/// Uses a fake `tv` in a temporary folder: these tests can never reach an Apple TV.
@Suite struct MacTests {
    private func folder() throws -> URL {
        // Short path: a socket file name may be at most 103 bytes.
        let url = URL(fileURLWithPath: "/tmp/sofa-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func fakeTV(_ script: String, in folder: URL) throws -> TVCommand {
        let file = folder.appending(path: "tv")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return try #require(TVCommand(environment: ["SOFASTREAM_TV": file.path]))
    }

    @Test func passesChannelsAsLinks() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tv = try fakeTV(#"printf '%s|' "$@""#, in: folder)
        // "stop" is a real Twitch name, and also a command of tv.
        #expect(await tv.watch("stop").message == "https://www.twitch.tv/stop|")
        #expect(await tv.add("log").message == "fav|add|https://www.twitch.tv/log|")
        #expect(await tv.stop().message == "stop|")
    }

    @Test func reportsFailureWithCleanText() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tv = try fakeTV(#"printf '\033[31m❌ chess is offline.\033[0m\n' >&2; exit 1"#, in: folder)
        #expect(await tv.watch("chess") == .init(succeeded: false, message: "chess is offline."))
    }

    @Test func noCommandInstalled() {
        #expect(TVCommand(environment: ["SOFASTREAM_TV": "/bestaat/niet"]) == nil)
    }

    @Test func readsChannelFiles() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("Chess\nchess\n\nniet geldig\nohnepixel\n".utf8).write(to: folder.appending(path: "favorites"))
        let files = ChannelFiles(environment: ["TV_CONFIG_DIR": folder.path])
        #expect(files.channels() == ["chess", "ohnepixel"])
        #expect(files.starred().isEmpty)
    }

    @Test func noSocketMeansNoStream() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(await StreamMonitor(environment: ["TV_CACHE_DIR": folder.path]).status() == .stopped)
    }

    @Test func readsRelayAnswer() {
        let answer = #"{"ok": true, "channel": "chess", "quality": "1080p60", "pending": null, "viewers": 1, "version": "0.3.1"}"#
        #expect(StreamMonitor.decode(Data(answer.utf8)) == .running(.init(channel: "chess", quality: "1080p60", viewers: 1)))
        #expect(StreamMonitor.decode(Data("{}".utf8)) == .unknown)
    }
}
