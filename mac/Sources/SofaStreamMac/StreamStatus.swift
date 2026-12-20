import Foundation

/// What this Mac is sending to the Apple TV.
public enum StreamStatus: Equatable, Sendable {
    case stopped
    case running(Running)
    case unknown

    public struct Running: Equatable, Sendable, Decodable {
        public var channel: String?
        public var quality: String?
        public var pending: String?  // the channel it is switching to
        public var viewers: Int  // 0 while no TV has the stream open

        public init(channel: String?, quality: String? = nil, pending: String? = nil, viewers: Int) {
            self.channel = channel
            self.quality = quality
            self.pending = pending
            self.viewers = viewers
        }
    }
}

/// Asks SofaStream's relay on this Mac for its status, through the socket file it opens while it
/// runs. This never contacts the Apple TV.
public struct StreamMonitor: Sendable {
    private let path: String

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let folder = environment["TV_CACHE_DIR"]
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".cache/tv").path
        path = folder + "/relay.sock"
    }

    public func status() async -> StreamStatus {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { continuation.resume(returning: ask()) }
        }
    }

    private func ask() -> StreamStatus {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return .unknown }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

        let connection = socket(AF_UNIX, SOCK_STREAM, 0)
        guard connection >= 0 else { return .unknown }
        defer { close(connection) }
        var limit = timeval(tv_sec: 2, tv_usec: 0)
        var noSignal: Int32 = 1
        setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(connection, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))

        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(connection, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        // No file, or a file nobody listens to any more: no stream.
        guard connected == 0 else { return [ENOENT, ECONNREFUSED].contains(errno) ? .stopped : .unknown }

        let question = Array("status\n".utf8)
        guard send(connection, question, question.count, 0) == question.count else { return .unknown }
        var answer = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while !answer.contains(UInt8(ascii: "\n")), answer.count < 65_536 {
            let count = recv(connection, &buffer, buffer.count, 0)
            guard count > 0 else { break }
            answer.append(contentsOf: buffer[..<count])
        }
        return Self.decode(answer)
    }

    static func decode(_ data: Data) -> StreamStatus {
        (try? JSONDecoder().decode(StreamStatus.Running.self, from: data)).map(StreamStatus.running) ?? .unknown
    }
}
