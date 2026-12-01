import Darwin
import Foundation

/// Accepts on launchd's "Listener" socket (or binds agent.sock itself when run by hand), one request per connection.
/// Exits after 10 idle minutes; launchd starts it again on the next connect.
enum Server {
    static let idleLimit: TimeInterval = 600
    nonisolated(unsafe) static var lastActive = Date()
    nonisolated(unsafe) static var inFlight = 0
    static let lock = NSLock()

    static var socketPath: String { URL.applicationSupportDirectory.appending(path: "diaplus/agent.sock").path }

    static func run() -> Never {
        let fd = launchdSocket() ?? bindSocket()
        signal(SIGPIPE, SIG_IGN)
        Thread.detachNewThread {
            while true {
                Thread.sleep(forTimeInterval: 30)
                lock.lock(); let idle = inFlight == 0 && Date().timeIntervalSince(lastActive) > idleLimit; lock.unlock()
                if idle { exit(0) }
            }
        }
        // Off the main thread: handle() is main-actor isolated (top-level code), so main must stay free.
        Thread.detachNewThread {
            while true {
                let c = accept(fd, nil, nil)
                guard c >= 0 else { continue }
                busy(+1)
                Task {
                    if let line = readLine(c) { let out = await handle(line); out.withUnsafeBytes { _ = write(c, $0.baseAddress, $0.count) } }
                    close(c)
                    busy(-1)
                }
            }
        }
        dispatchMain()
    }

    static func busy(_ d: Int) { lock.withLock { inFlight += d; lastActive = Date() } }

    /// Reads up to the first newline (1 MB cap, 30 s timeout).
    static func readLine(_ c: Int32) -> Data? {
        var tv = timeval(tv_sec: 30, tv_usec: 0)
        setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var data = Data(), buf = [UInt8](repeating: 0, count: 65536)
        while data.count < 1 << 20 {
            let n = read(c, &buf, buf.count)
            if n <= 0 { break }
            data.append(contentsOf: buf[0..<n])
            if buf[0..<n].contains(0x0A) { break }
        }
        return data.isEmpty ? nil : data
    }

    static func launchdSocket() -> Int32? {
        let placeholder = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        defer { placeholder.deallocate() }
        var fds = placeholder, count = 0
        guard launch_activate_socket("Listener", &fds, &count) == 0, count > 0 else { return nil }
        defer { free(fds) }
        return fds[0]
    }

    /// Manual runs: bind the same path launchd would, mode 600.
    static func bindSocket() -> Int32 {
        let path = socketPath
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { p in _ = path.utf8CString.withUnsafeBytes { memcpy(p.baseAddress, $0.baseAddress, min($0.count, p.count - 1)) } }
        let old = umask(0o177)
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        umask(old)
        guard ok == 0, listen(fd, 8) == 0 else { perror("diaplus-agent: bind \(path)"); exit(1) }
        return fd
    }
}
