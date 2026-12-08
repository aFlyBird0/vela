import Foundation
import NIOCore
import NIOPosix
import NIOHTTP1
import NIOHTTP2
import NIOSSL
import RemoteCore

public struct RemoteRequest: Sendable {
    public let method: String
    public let path: String
    public let host: String
    public let origin: String?
    public let authorization: String?
    public let contentType: String?
    public let body: Data
    public let address: String
    public var cookie: String? = nil
}
public struct RemoteResponse: Sendable {
    public var status: Int
    public var body: Data
    public var contentType: String
    public var setCookie: String?
    public init(status: Int = 200, body: Data, contentType: String = "application/json; charset=utf-8", setCookie: String? = nil) {
        self.status = status; self.body = body; self.contentType = contentType; self.setCookie = setCookie
    }
    public static func json<T: Encodable>(_ value: T, status: Int = 200) -> Self {
        .init(status: status, body: (try? JSONEncoder().encode(value)) ?? Data("{}".utf8))
    }
    public static func error(_ message: String, status: Int) -> Self { .json(["error": message], status: status) }
}

private final class ConnectionSet: @unchecked Sendable {
    let lock = NSLock()
    var channels: [ObjectIdentifier: Channel] = [:]
    func insert(_ channel: Channel) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard channels.count < 64 else { return false }
        channels[ObjectIdentifier(channel)] = channel
        return true
    }
    func remove(_ channel: Channel) { lock.lock(); channels.removeValue(forKey: ObjectIdentifier(channel)); lock.unlock() }
    func closeAll() {
        lock.lock(); let old = Array(channels.values); channels.removeAll(); lock.unlock()
        for channel in old { channel.close(promise: nil) }
    }
}

private final class ConnectionDeadline: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer
    var deadline: Scheduled<Void>?
    let connections: ConnectionSet
    init(connections: ConnectionSet) { self.connections = connections }
    private func resetDeadline(context: ChannelHandlerContext) {
        deadline?.cancel()
        deadline = context.eventLoop.scheduleTask(in: .seconds(25)) { context.close(promise: nil) }
    }
    func handlerAdded(context: ChannelHandlerContext) {
        resetDeadline(context: context)
    }
    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        resetDeadline(context: context)
        context.fireChannelRead(data)
    }
    func channelInactive(context: ChannelHandlerContext) {
        deadline?.cancel(); connections.remove(context.channel); context.fireChannelInactive()
    }
    func errorCaught(context: ChannelHandlerContext, error: Error) { context.close(promise: nil) }
}

private final class RequestHandler: ChannelInboundHandler {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart
    let handler: @Sendable (RemoteRequest) async -> RemoteResponse
    let isHTTP2: Bool
    var head: HTTPRequestHead?
    var body = Data()
    var responding = false
    var requestCount = 0
    private static let maxKeepAliveRequests = 256
    init(handler: @escaping @Sendable (RemoteRequest) async -> RemoteResponse, isHTTP2: Bool = false) {
        self.handler = handler
        self.isHTTP2 = isHTTP2
    }
    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        guard !responding else {
            // Do not allow HTTP/1.1 pipelining while a response is in flight.
            context.close(promise: nil)
            return
        }
        switch unwrapInboundIn(data) {
        case .head(let head):
            guard self.head == nil, head.uri.utf8.count <= 2048,
                  head.headers["host"].count == 1,
                  head.headers["origin"].count <= 1,
                  head.headers["authorization"].count <= 1,
                  head.headers["cookie"].count <= 1 else {
                respond(.error("Invalid request.", status: 400), context: context, keepAlive: false); return
            }
            self.head = head
        case .body(var chunk):
            guard body.count + chunk.readableBytes <= 131072 else {
                respond(.error("Request too large.", status: 413), context: context, keepAlive: false); return
            }
            if let bytes = chunk.readBytes(length: chunk.readableBytes) { body.append(contentsOf: bytes) }
        case .end:
            guard let head else { respond(.error("Invalid request.", status: 400), context: context, keepAlive: false); return }
            responding = true
            requestCount += 1
            let keepAlive = !isHTTP2 && head.isKeepAlive && requestCount < Self.maxKeepAliveRequests
            let remoteAddress = context.channel.remoteAddress?.ipAddress ?? context.channel.parent?.remoteAddress?.ipAddress ?? "unknown"
            let request = RemoteRequest(method: head.method.rawValue, path: head.uri,
                host: head.headers.first(name: "Host") ?? "", origin: head.headers.first(name: "Origin"),
                authorization: head.headers.first(name: "Authorization"), contentType: head.headers.first(name: "Content-Type"),
                body: body, address: remoteAddress, cookie: head.headers.first(name: "Cookie"))
            let eventLoop = context.eventLoop
            let contextBox = NIOLoopBound(context, eventLoop: eventLoop)
            let handlerBox = NIOLoopBound(self, eventLoop: eventLoop)
            let handler = self.handler
            Task {
                let response = await handler(request)
                eventLoop.execute { handlerBox.value.respond(response, context: contextBox.value, keepAlive: keepAlive) }
            }
        }
    }
    private func respond(_ response: RemoteResponse, context: ChannelHandlerContext, keepAlive: Bool) {
        responding = true
        guard context.channel.isActive else { return }
        let shouldKeepAlive = !isHTTP2 && keepAlive && response.status < 400
        var headers = HTTPHeaders([
            ("Content-Type", response.contentType), ("Content-Length", String(response.body.count)),
            ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"),
            ("X-Frame-Options", "DENY"), ("Referrer-Policy", "no-referrer"),
            ("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; worker-src 'self'; connect-src 'self'; media-src 'self' blob:; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'self'")
        ])
        if !isHTTP2 {
            headers.add(name: "Connection", value: shouldKeepAlive ? "keep-alive" : "close")
            if shouldKeepAlive { headers.add(name: "Keep-Alive", value: "timeout=25, max=\(Self.maxKeepAliveRequests)") }
        }
        if let cookie = response.setCookie { headers.add(name: "Set-Cookie", value: cookie) }
        context.write(wrapOutboundOut(.head(HTTPResponseHead(version: isHTTP2 ? .http2 : .http1_1,
            status: HTTPResponseStatus(statusCode: response.status), headers: headers))), promise: nil)
        var buffer = context.channel.allocator.buffer(capacity: response.body.count)
        buffer.writeBytes(response.body)
        context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)
        if shouldKeepAlive {
            // Reset state before flushing `.end` so any synchronously delivered next HTTP/1.1 request is accepted.
            self.head = nil
            self.body.removeAll(keepingCapacity: true)
            self.responding = false
        }
        let writeFuture = context.writeAndFlush(wrapOutboundOut(.end(nil)))
        if isHTTP2 {
            // Each HTTP/2 stream finishes cleanly when `.end` is written; do not close the parent connection.
            return
        }
        writeFuture.whenComplete { result in
            if !shouldKeepAlive || (try? result.get()) == nil {
                context.close(promise: nil)
            }
        }
    }
    func errorCaught(context: ChannelHandlerContext, error: Error) { context.close(promise: nil) }
}

public final class RemoteHTTPS {
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: 2)
    private let connections = ConnectionSet()
    private var listeners: [Channel] = []
    var listeningAddresses: [String] { listeners.compactMap { $0.localAddress?.ipAddress } }
    public init() {}
    public func start(addresses: [String], port: Int, files: RemoteFiles, bindAllInterfaces: Bool = false,
                      handler: @escaping @Sendable (RemoteRequest) async -> RemoteResponse) async throws {
        let certificates = try NIOSSLCertificate.fromPEMFile(files.certificateURL.path)
        let key = try NIOSSLPrivateKey(file: files.keyURL.path, format: .pem)
        var tls = TLSConfiguration.makeServerConfiguration(certificateChain: certificates.map { .certificate($0) }, privateKey: .privateKey(key))
        tls.minimumTLSVersion = .tlsv12
        tls.applicationProtocols = ["h2", "http/1.1"]
        let context = try NIOSSLContext(configuration: tls)
        let connections = self.connections
        do {
            let bindAddresses = bindAllInterfaces ? ["0.0.0.0", "::"] : Set(addresses + ["127.0.0.1", "::1"]).sorted()
            for address in bindAddresses {
                let bootstrap = ServerBootstrap(group: group)
                    .serverChannelOption(ChannelOptions.backlog, value: 32)
                    .serverChannelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
                    .childChannelOption(ChannelOptions.socketOption(.tcp_nodelay), value: 1)
                    .childChannelInitializer { channel in
                        guard connections.insert(channel) else { return channel.close() }
                        do {
                            try channel.pipeline.syncOperations.addHandlers(ConnectionDeadline(connections: connections), NIOSSLServerHandler(context: context))
                        } catch {
                            connections.remove(channel)
                            return channel.eventLoop.makeFailedFuture(error)
                        }
                        return channel.configureHTTP2SecureUpgrade(
                            h2ChannelConfigurator: { channel in
                                channel.configureHTTP2Pipeline(
                                    mode: .server,
                                    initialLocalSettings: [HTTP2Setting(parameter: .maxConcurrentStreams, value: 64)]
                                ) { streamChannel in
                                    do {
                                        let sync = streamChannel.pipeline.syncOperations
                                        try sync.addHandlers(HTTP2FramePayloadToHTTP1ServerCodec(), RequestHandler(handler: handler, isHTTP2: true))
                                        return streamChannel.eventLoop.makeSucceededVoidFuture()
                                    } catch {
                                        return streamChannel.eventLoop.makeFailedFuture(error)
                                    }
                                }.map { _ in () }
                            },
                            http1ChannelConfigurator: { channel in
                                do {
                                    let sync = channel.pipeline.syncOperations
                                    try sync.configureHTTPServerPipeline(withErrorHandling: true)
                                    try sync.addHandler(RequestHandler(handler: handler, isHTTP2: false))
                                    return channel.eventLoop.makeSucceededVoidFuture()
                                } catch {
                                    return channel.eventLoop.makeFailedFuture(error)
                                }
                            }
                        )
                    }
                let listenerBootstrap = address.contains(":")
                    ? bootstrap.serverChannelOption(ChannelOptions.Types.SocketOption(level: .ipv6, name: .ipv6_v6only), value: 1)
                    : bootstrap
                let listener = try await listenerBootstrap.bind(host: address, port: port).get()
                listeners.append(listener)
            }
        } catch { await stop(); throw error }
    }
    public func stop() async {
        let old = listeners; listeners.removeAll()
        connections.closeAll()
        for listener in old { try? await listener.close().get() }
    }
    deinit { connections.closeAll(); group.shutdownGracefully { _ in } }
}
