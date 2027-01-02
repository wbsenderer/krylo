import Darwin
import Foundation

/// The door the browser's relays knock at: a unix socket in Krylo's folder
/// that only this user can open. Chrome's own framing travels over it as is,
/// four bytes of length and then JSON.
///
/// Everything here happens on one queue of its own.
final class ClaudeSocket: @unchecked Sendable {
    static let path = Support.file("claude.sock").path
    /// A list of chats is a few kilobytes; a megabyte is somebody else.
    private static let limit = 1_048_576

    private final class Guest {
        let id: Int
        let descriptor: Int32
        /// The browser that started the relay.
        let browser: pid_t
        var source: DispatchSourceRead?
        var bytes = Data()

        init(id: Int, descriptor: Int32, browser: pid_t) {
            self.id = id
            self.descriptor = descriptor
            self.browser = browser
        }
    }

    private let queue = DispatchQueue(label: "com.prspkn.krylo.claude")
    private let greeting: Data
    private let heard: @Sendable (Int, pid_t, Data) -> Void
    private let left: @Sendable (Int) -> Void
    private var door: DispatchSourceRead?
    private var guests: [Int: Guest] = [:]
    private var count = 0

    init(
        greeting: Data,
        heard: @escaping @Sendable (Int, pid_t, Data) -> Void,
        left: @escaping @Sendable (Int) -> Void
    ) {
        self.greeting = greeting
        self.heard = heard
        self.left = left
    }

    func open() {
        queue.async { [self] in
            guard door == nil else { return }
            guard var address = Self.address(Self.path) else { return }
            unlink(Self.path)
            let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
            guard descriptor >= 0 else { return }
            let size = socklen_t(MemoryLayout<sockaddr_un>.size)
            let bound = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, size) }
            }
            guard bound == 0, chmod(Self.path, 0o600) == 0, listen(descriptor, 8) == 0 else {
                close(descriptor)
                return
            }
            _ = fcntl(descriptor, F_SETFL, O_NONBLOCK)
            _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
            let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
            source.setEventHandler { [weak self] in self?.welcome(descriptor) }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            door = source
        }
    }

    func shut() {
        queue.async { [self] in
            guard let door else { return }
            door.cancel()
            self.door = nil
            unlink(Self.path)
            for id in Array(guests.keys) { part(id) }
        }
    }

    func send(_ message: Data, to id: Int) {
        queue.async { [self] in
            guard let guest = guests[id] else { return }
            write(message, to: guest)
        }
    }

    private static func address(_ path: String) -> sockaddr_un? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return address
    }

    private func welcome(_ listener: Int32) {
        while true {
            let descriptor = accept(listener, nil, nil)
            guard descriptor >= 0 else { return }
            _ = fcntl(descriptor, F_SETFL, O_NONBLOCK)
            _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
            var on: Int32 = 1
            setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            count += 1
            let id = count
            let guest = Guest(id: id, descriptor: descriptor, browser: Self.parent(ofPeer: descriptor))
            let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
            source.setEventHandler { [weak self] in self?.read(id) }
            source.setCancelHandler { close(descriptor) }
            guest.source = source
            guests[id] = guest
            source.resume()
            write(greeting, to: guest)
        }
    }

    private func read(_ id: Int) {
        guard let guest = guests[id] else { return }
        var chunk = [UInt8](repeating: 0, count: 65_536)
        let count = Darwin.read(guest.descriptor, &chunk, chunk.count)
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0 else { return part(id) }
        guest.bytes.append(contentsOf: chunk[0..<count])
        while let length = Self.length(guest.bytes) {
            guard length <= Self.limit else { return part(id) }
            guard guest.bytes.count >= 4 + length else { return }
            let message = Data(guest.bytes.dropFirst(4).prefix(length))
            guest.bytes = Data(guest.bytes.dropFirst(4 + length))
            heard(id, guest.browser, message)
        }
    }

    private static func length(_ bytes: Data) -> Int? {
        guard bytes.count >= 4 else { return nil }
        return Int(bytes.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
    }

    private func write(_ message: Data, to guest: Guest) {
        var framed = withUnsafeBytes(of: UInt32(message.count)) { Data($0) }
        framed.append(message)
        // A few dozen bytes into an empty buffer: it fits or nobody reads.
        let sent = framed.withUnsafeBytes { Darwin.write(guest.descriptor, $0.baseAddress, $0.count) }
        if sent != framed.count { part(guest.id) }
    }

    private func part(_ id: Int) {
        guard let guest = guests.removeValue(forKey: id) else { return }
        guest.source?.cancel()
        left(id)
    }

    private static func parent(ofPeer descriptor: Int32) -> pid_t {
        var peer: pid_t = 0
        var size = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERPID, &peer, &size) == 0 else { return 0 }
        var info = proc_bsdinfo()
        let length = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(peer, PROC_PIDTBSDINFO, 0, &info, length) == length else { return 0 }
        return pid_t(info.pbi_ppid)
    }
}
