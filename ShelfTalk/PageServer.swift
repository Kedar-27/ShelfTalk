import Foundation
import Network

/// Serves the chat's page on http://localhost. AI Connect keeps the sign in under the page's origin and
/// comes back to its address, so the page needs a real one: a file URL or an HTML string has none.
/// It listens on the loopback interface alone and serves a fixed list of bundled files.
final class PageServer {
    struct Response: Equatable {
        var status: String
        var type = "text/plain; charset=utf-8"
        var body = Data()
    }

    private static let files = [
        "/": ("index", "html", "text/html; charset=utf-8"),
        "/bridge.js": ("bridge", "js", "text/javascript; charset=utf-8"),
        "/aiconnect-elements.js": ("aiconnect-elements", "js", "text/javascript; charset=utf-8"),
    ]

    private static let contentPolicy = [
        "default-src 'self'", "style-src 'self' 'unsafe-inline'", "img-src 'self' data: https:",
        "connect-src 'self' https://openrouter.ai https://plan.tensorpass.app", "frame-ancestors 'none'",
    ].joined(separator: "; ")

    private let port: UInt16
    private var listener: NWListener?
    private var isClosing = false
    private var onReady: (Result<Void, any Error>) -> Void = { _ in }

    init(port: UInt16) {
        self.port = port
    }

    /// Opens the server, or opens it again. The port is free only once the old listener reports that it is
    /// cancelled, so a restart waits for that report before it binds.
    func start(onReady: @escaping (Result<Void, any Error>) -> Void) {
        self.onReady = onReady
        if let old = listener {
            listener = nil
            isClosing = true
            old.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated {
                    guard case .cancelled = state, let self else { return }
                    self.isClosing = false
                    self.open()
                }
            }
            old.cancel()
        } else if !isClosing {
            open()
        }
    }

    private func open() {
        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .init(integerLiteral: port))
            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated {
                    switch state {
                    case .ready: self?.onReady(.success(()))
                    case .failed(let error): self?.onReady(.failure(error))
                    default: break
                    }
                }
            }
            listener.newConnectionHandler = { connection in
                MainActor.assumeIsolated {
                    connection.start(queue: .main)
                    Self.receive(on: connection, head: Data())
                }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            onReady(.failure(error))
        }
    }

    private static func receive(on connection: NWConnection, head: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, isComplete, error in
            MainActor.assumeIsolated {
                let head = head + (data ?? Data())
                if head.range(of: Data("\r\n\r\n".utf8)) != nil {
                    send(response(to: String(decoding: head, as: UTF8.self)), on: connection)
                } else if error != nil || isComplete || head.count > 65_536 {
                    connection.cancel()
                } else {
                    receive(on: connection, head: head)
                }
            }
        }
    }

    static func response(to head: String, siteKey: String = Config.siteKey) -> Response {
        let request = head.prefix { $0 != "\r\n" }.split(separator: " ")
        guard request.count == 3, request[0] == "GET" else { return Response(status: "405 Method Not Allowed") }
        let path = String(request[1].prefix { $0 != "?" })
        guard let (name, ext, type) = files[path],
              let url = Bundle.main.url(forResource: name, withExtension: ext),
              var body = try? Data(contentsOf: url)
        else { return Response(status: "404 Not Found") }
        if path == "/" {
            let html = String(decoding: body, as: UTF8.self).replacingOccurrences(of: "{{SITE_KEY}}", with: siteKey)
            body = Data(html.utf8)
        }
        return Response(status: "200 OK", type: type, body: body)
    }

    private static func send(_ response: Response, on connection: NWConnection) {
        let head = [
            "HTTP/1.1 \(response.status)", "Content-Type: \(response.type)", "Content-Length: \(response.body.count)",
            "Content-Security-Policy: \(contentPolicy)", "X-Content-Type-Options: nosniff",
            "Cache-Control: no-store", "Connection: close", "", "",
        ].joined(separator: "\r\n")
        connection.send(content: Data(head.utf8) + response.body, contentContext: .finalMessage,
                        completion: .contentProcessed { _ in connection.cancel() })
    }
}
