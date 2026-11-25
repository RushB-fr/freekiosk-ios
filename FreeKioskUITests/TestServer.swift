import Foundation
import Network

/// Minimal HTTP server for UI tests: serves fixed pages from the test runner, on 127.0.0.1 of the
/// simulator (shared with the app), and records the requested paths.
final class TestServer {
    private let listener: NWListener
    private let pages: [String: (body: String, cacheable: Bool)]
    private let queue = DispatchQueue(label: "TestServer")
    private var requests: [String] = []
    private(set) var port: UInt16 = 0

    init(pages: [String: (body: String, cacheable: Bool)]) throws {
        self.pages = pages
        listener = try NWListener(using: .tcp, on: .any)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { [weak self] in self?.serve($0) }
        listener.start(queue: queue)
        _ = ready.wait(timeout: .now() + 5)
        port = listener.port?.rawValue ?? 0
    }

    deinit { listener.cancel() }

    func url(_ path: String) -> String { "http://127.0.0.1:\(port)\(path)" }

    /// How many times `path` was requested.
    func count(_ path: String) -> Int { queue.sync { requests.filter { $0 == path }.count } }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self, let data, let head = String(data: data, encoding: .utf8) else { connection.cancel(); return }
            let target = head.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            let path = String(target.split(separator: "?").first ?? "/")
            requests.append(path)
            let page = pages[path]
            let body = Data((page?.body ?? "not found").utf8)
            let cache = page?.cacheable == true ? "public, max-age=3600" : "no-store"
            let header = "HTTP/1.1 \(page == nil ? "404 Not Found" : "200 OK")\r\nContent-Type: text/html; charset=utf-8\r\n"
                + "Cache-Control: \(cache)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(header.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
