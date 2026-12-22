import Foundation
import Network
import CoreMIDI
import Darwin
import KosaCore

final class RemoteServer {
    private let queue = DispatchQueue(label: "pl.kosa.http")
    private let stateLock = NSLock()
    private var listener: NWListener?
    private var state = Data("{}".utf8)
    private var feedback = Data("{}".utf8)
    private let capabilities: Data = {
        var value = RemoteCommandParser.capabilities
        value["feedbackEndpoint"] = "/api/feedback"; value["feedbackVersion"] = 1
        value["sessionEndpoint"] = "/api/session"
        value["accessRoles"] = ["operatorMonitor": "Read-only, optionally restricted to one camera", "director": "Read-only, all cameras", "companion": "Control and feedback", "legacyController": "Optional existing control token"]
        return (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
    }()
    // Loaded on the server queue on first request, then shared by every tablet.
    private lazy var operatorPage = AppResources.url("operator", extension: "html").flatMap { try? Data(contentsOf: $0) } ?? Data("Operator view unavailable".utf8)
    private var token = ""
    private var access = NetworkAccessConfiguration()
    private var stateRevision: UInt64 = 0
    private var monitorStates: [String: (UInt64, Data)] = [:]
    private var connections: [UUID: NWConnection] = [:]
    var onControl: ((String, Int?) -> Void)?
    var onCommand: ((RemoteCommand, @escaping (RemoteCommandResult) -> Void) -> Void)?
    var onError: ((String) -> Void)?
    var onReady: (() -> Void)?
    func start(port: UInt16, token: String, access: NetworkAccessConfiguration = .init()) throws {
        guard port > 0, !token.isEmpty else { throw NSError(domain: "KosaEdit.Network", code: 1, userInfo: [NSLocalizedDescriptionKey: "Choose a nonzero HTTP port and a nonempty access token."]) }
        stateLock.lock(); self.token = token; self.access = access; stateLock.unlock()
        let listener = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: port)!)
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            guard let self, let listener, self.listener === listener else { return }
            switch state {
            case .ready: self.onReady?()
            case .failed(let error):
                listener.cancel(); self.listener = nil
                self.connections.values.forEach { $0.cancel() }; self.connections.removeAll()
                self.onError?("HTTP server failed: \(error.localizedDescription)")
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self, self.listener != nil else { connection.cancel(); return }; guard self.connections.count < 64 else { connection.cancel(); return }
            let id = UUID(); self.connections[id] = connection; connection.start(queue: self.queue)
            self.receive(connection, id: id, accumulated: Data())
            self.queue.asyncAfter(deadline: .now() + 5) { self.connections.removeValue(forKey: id)?.cancel() }
        }
        self.listener = listener; listener.start(queue: queue)
    }
    func stop() { queue.async { self.listener?.cancel(); self.listener = nil; self.connections.values.forEach { $0.cancel() }; self.connections.removeAll() } }
    func updateAccess(_ value: NetworkAccessConfiguration) {
        stateLock.lock(); access = value; monitorStates.removeAll(); stateLock.unlock()
    }
    func updateState(_ data: Data) {
        // Immutable Data snapshots exchange in constant time. Network load must
        // not accumulate obsolete UI states on the request-processing queue.
        let feedback = CompanionFeedback.encode(state: data)
        stateLock.lock(); state = data; self.feedback = feedback; stateRevision &+= 1; monitorStates.removeAll(keepingCapacity: true); stateLock.unlock()
    }
    private func currentState(for principal: NetworkAccessPrincipal) -> Data {
        stateLock.lock()
        let revision = stateRevision, data = state
        if let cached = monitorStates[principal.cacheKey], cached.0 == revision { stateLock.unlock(); return cached.1 }
        stateLock.unlock()
        // JSON projection stays on the server queue, outside the main actor and snapshot lock.
        let projected = NetworkMonitorProjection.state(data, for: principal)
        stateLock.lock()
        if stateRevision == revision { monitorStates[principal.cacheKey] = (revision, projected) }
        stateLock.unlock()
        return projected
    }
    private func authenticate(_ credential: String) -> NetworkAccessPrincipal? {
        stateLock.lock(); defer { stateLock.unlock() }
        return access.authenticate(credential, legacyControllerToken: token)
    }
    private func currentFeedback() -> Data { stateLock.lock(); defer { stateLock.unlock() }; return feedback }
    private func receive(_ connection: NWConnection, id: UUID, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, complete, error in
            guard let self, self.connections[id] === connection else { return }
            var request = accumulated; if let data { request.append(data) }
            guard request.count <= RemoteCommandParser.maximumRequestBytes else { self.respond(connection, id: id, code: 413, type: "text/plain", body: Data("Request too large".utf8)); return }
            // Frame bytes before decoding UTF-8: an incomplete multibyte body
            // must not postpone header validation or grow the header budget.
            if let delimiter = request.range(of: Data([13, 10, 13, 10])) {
                let headerBytes = delimiter.upperBound
                guard headerBytes <= RemoteCommandParser.maximumHeaderBytes else { self.respond(connection, id: id, code: 413, type: "text/plain", body: Data("HTTP headers too large".utf8)); return }
                guard let header = String(data: request.prefix(delimiter.lowerBound), encoding: .utf8) else { self.respond(connection, id: id, code: 400, type: "text/plain", body: Data("Invalid HTTP headers".utf8)); return }
                let contentLength: Int
                do { contentLength = try HTTPRequestFraming.bodyLength(header: header, maximumBodyBytes: RemoteCommandParser.maximumRequestBytes - headerBytes) }
                catch {
                    let code = (error as? HTTPRequestFramingError) == .tooLarge ? 413 : 400
                    self.respond(connection, id: id, code: code, type: "text/plain", body: Data("Invalid HTTP request framing".utf8)); return
                }
                if request.count - headerBytes >= contentLength {
                    guard let exactBody = String(bytes: request[headerBytes..<(headerBytes + contentLength)], encoding: .utf8) else { self.respond(connection, id: id, code: 400, type: "text/plain", body: Data()); return }
                    self.route(connection, id: id, header: header, body: exactBody); return
                }
            } else if request.count > RemoteCommandParser.maximumHeaderBytes {
                self.respond(connection, id: id, code: 413, type: "text/plain", body: Data("HTTP headers too large".utf8)); return
            }
            if complete || error != nil { self.connections.removeValue(forKey: id)?.cancel() }
            else { self.receive(connection, id: id, accumulated: request) }
        }
    }
    private func route(_ connection: NWConnection, id: UUID, header: String, body: String) {
        let lines = header.components(separatedBy: "\r\n")
        let requestLine = (lines.first ?? "").split(separator: " ")
        guard requestLine.count == 3, requestLine[1].hasPrefix("/"), ["HTTP/1.0", "HTTP/1.1"].contains(String(requestLine[2])), let components = URLComponents(string: "http://localhost" + requestLine[1]), components.host == "localhost" else { jsonError(connection, id: id, code: 400, message: "Invalid HTTP request line."); return }
        let items = components.queryItems ?? []
        guard Set(items.map(\.name)).count == items.count else { jsonError(connection, id: id, code: 400, message: "Duplicate query fields are not allowed."); return }
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        let authHeaders = lines.filter { $0.lowercased().hasPrefix("authorization:") }
        guard authHeaders.count <= 1 else { jsonError(connection, id: id, code: 400, message: "Duplicate authorization headers are not allowed."); return }
        let auth = authHeaders.first?.dropFirst("authorization:".count).trimmingCharacters(in: .whitespaces)
        let bearer = auth.flatMap { $0.hasPrefix("Bearer ") ? String($0.dropFirst(7)) : nil }
        guard auth == nil || bearer != nil,
              query["token"] == nil || bearer == nil || query["token"] == bearer,
              let credential = bearer ?? query["token"], let principal = authenticate(credential) else {
            jsonError(connection, id: id, code: 401, message: "A valid access token is required."); return
        }
        let method = String(requestLine[0])
        if components.path == "/api/session" {
            guard method == "GET" else { jsonError(connection, id: id, code: 405, message: "Use GET for this endpoint."); return }
            respond(connection, id: id, code: 200, type: "application/json", body: (try? JSONSerialization.data(withJSONObject: principal.payload)) ?? Data("{}".utf8))
        } else if components.path == "/api/state" || components.path == "/api/capabilities" || components.path == "/api/feedback" {
            guard method == "GET" else { jsonError(connection, id: id, code: 405, message: "Use GET for this endpoint."); return }
            guard components.path != "/api/feedback" || principal.canControl else { jsonError(connection, id: id, code: 403, message: "This token permits monitoring only."); return }
            let payload = components.path == "/api/state" ? currentState(for: principal) : components.path == "/api/feedback" ? currentFeedback() : capabilities
            respond(connection, id: id, code: 200, type: "application/json", body: payload)
        } else if components.path == "/api/control" {
            guard principal.canControl else { jsonError(connection, id: id, code: 403, message: "This token permits monitoring only."); return }
            let command: RemoteCommand
            do {
                switch method {
                case "POST":
                    guard Set(query.keys).isSubset(of: ["token"]) else { throw RemoteCommandParseError("Put command fields in the JSON body for POST.") }
                    let contentTypes = lines.filter { $0.lowercased().hasPrefix("content-type:") }
                    let contentType = contentTypes.first?.dropFirst("content-type:".count).trimmingCharacters(in: .whitespaces).lowercased().split(separator: ";").first.map { String($0).trimmingCharacters(in: .whitespaces) }
                    guard contentTypes.count == 1, contentType == "application/json" else { jsonError(connection, id: id, code: 415, message: "POST requires Content-Type: application/json."); return }
                    command = try RemoteCommandParser.parseJSON(Data(body.utf8))
                case "GET":
                    guard body.isEmpty else { throw RemoteCommandParseError("GET control cannot contain a request body.") }
                    command = try RemoteCommandParser.parseQuery(query.filter { $0.key != "token" })
                default: jsonError(connection, id: id, code: 405, message: "Use POST JSON or legacy GET for control."); return
                }
            } catch { jsonError(connection, id: id, code: 400, message: error.localizedDescription); return }
            if let onCommand {
                var replied = false
                onCommand(command) { [weak self, weak connection] result in
                    guard let self, let connection else { return }
                    self.queue.async {
                        guard !replied, self.connections[id] === connection else { return }
                        replied = true
                        switch result {
                        case .accepted: self.respond(connection, id: id, code: 202, type: "application/json", body: Data("{\"accepted\":true}".utf8))
                        case .rejected(let message): self.jsonError(connection, id: id, code: 400, message: message)
                        case .conflict(let message): self.jsonError(connection, id: id, code: 409, message: message)
                        }
                    }
                }
            } else if let legacy = command.legacyControl, let onControl {
                onControl(legacy.action, legacy.argument)
                respond(connection, id: id, code: 202, type: "application/json", body: Data("{\"accepted\":true}".utf8))
            } else { jsonError(connection, id: id, code: 503, message: "Command handler unavailable.") }
        } else if components.path == "/" {
            guard method == "GET" else { jsonError(connection, id: id, code: 405, message: "Use GET for the operator page."); return }
            respond(connection, id: id, code: 200, type: "text/html; charset=utf-8", body: operatorPage)
        } else { respond(connection, id: id, code: 404, type: "text/plain", body: Data("Not found".utf8)) }
    }
    private func jsonError(_ connection: NWConnection, id: UUID, code: Int, message: String) {
        let body = (try? JSONSerialization.data(withJSONObject: ["accepted": false, "error": message])) ?? Data("{\"accepted\":false}".utf8)
        respond(connection, id: id, code: code, type: "application/json", body: body)
    }
    private func respond(_ connection: NWConnection, id: UUID, code: Int, type: String, body: Data) {
        let phrase = [200:"OK",202:"Accepted",400:"Bad Request",401:"Unauthorized",403:"Forbidden",404:"Not Found",405:"Method Not Allowed",409:"Conflict",413:"Payload Too Large",415:"Unsupported Media Type",503:"Service Unavailable"][code] ?? "Error"
        let header = "HTTP/1.1 \(code) \(phrase)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
        var data = Data(header.utf8); data.append(body)
        connection.send(content: data, completion: .contentProcessed { [weak self] _ in self?.connections.removeValue(forKey: id)?.cancel() })
    }
    static func localIPv4() -> String {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0 else { return "127.0.0.1" }; defer { freeifaddrs(addresses) }
        var pointer = addresses
        while let item = pointer {
            defer { pointer = item.pointee.ifa_next }
            guard let address = item.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET), String(cString: item.pointee.ifa_name).hasPrefix("en") else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 { return String(cString: buffer) }
        }
        return "127.0.0.1"
    }
}

final class OSCReceiver {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "pl.kosa.osc")
    private var connections: [NWConnection] = []
    private let accessLock = NSLock()
    private var access = NetworkAccessConfiguration()
    private var legacyToken = ""
    var onControl: ((String, Int?) -> Void)?
    var onError: ((String) -> Void)?
    var onReady: (() -> Void)?
    func start(port: UInt16, token: String, access: NetworkAccessConfiguration = .init()) throws {
        guard port > 0, !token.isEmpty else { throw NSError(domain: "KosaEdit.Network", code: 2, userInfo: [NSLocalizedDescriptionKey: "Choose a nonzero OSC port and a nonempty access token."]) }
        accessLock.lock(); legacyToken = token; self.access = access; accessLock.unlock()
        let listener = try NWListener(using: .udp, on: NWEndpoint.Port(rawValue: port)!)
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            guard let self, let listener, self.listener === listener else { return }
            switch state {
            case .ready: self.onReady?()
            case .failed(let error):
                listener.cancel(); self.listener = nil
                self.connections.forEach { $0.cancel() }; self.connections.removeAll()
                self.onError?("OSC listener failed: \(error.localizedDescription)")
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self, self.listener != nil, self.connections.count < 32 else { connection.cancel(); return }
            self.connections.append(connection); connection.start(queue: self.queue); self.receive(connection)
        }
        self.listener = listener; listener.start(queue: queue)
    }
    func updateAccess(_ value: NetworkAccessConfiguration) { accessLock.lock(); access = value; accessLock.unlock() }
    private func canControl(_ credential: String) -> Bool {
        accessLock.lock(); defer { accessLock.unlock() }
        return access.authenticate(credential, legacyControllerToken: legacyToken)?.canControl == true
    }
    private func receive(_ connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, complete, error in
            guard let self, self.connections.contains(where: { $0 === connection }) else { return }
            if let data, data.count <= 4096, let parsed = Self.parse(data), self.canControl(parsed.token) { self.onControl?(parsed.action, parsed.argument) }
            if error == nil { self.receive(connection) }
            else { connection.cancel(); self.connections.removeAll { $0 === connection } }
        }
    }
    static func parse(_ data: Data) -> (action: String, token: String, argument: Int?)? {
        let bytes = [UInt8](data); var offset = 0
        func string() -> String? {
            guard offset < bytes.count, let end = bytes[offset...].firstIndex(of: 0) else { return nil }
            let paddedEnd = (end + 4) & ~3
            guard paddedEnd <= bytes.count, bytes[end..<paddedEnd].allSatisfy({ $0 == 0 }) else { return nil }
            let result = String(bytes: bytes[offset..<end], encoding: .utf8); offset = paddedEnd; return result
        }
        guard let address = string(), address.hasPrefix("/kosa/"), let tags = string(), tags == ",s" || tags == ",si", let token = string() else { return nil }
        var argument: Int?
        if tags == ",si" { guard offset + 4 <= bytes.count else { return nil }; let unsigned = bytes[offset..<offset+4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }; argument = Int(Int32(bitPattern: unsigned)); offset += 4 }
        guard offset == bytes.count else { return nil }
        let action = String(address.dropFirst(6))
        var query = ["action": action]; if let argument { query["argument"] = String(argument) }
        guard let command = try? RemoteCommandParser.parseQuery(query), command.legacyControl != nil else { return nil }
        return (action, token, argument)
    }
    func stop() { queue.async { self.listener?.cancel(); self.listener = nil; self.connections.forEach { $0.cancel() }; self.connections.removeAll() } }
}

final class MIDIController {
    private var client: MIDIClientRef = 0
    private var port: MIDIPortRef = 0
    private var destination: MIDIEndpointRef = 0
    private let lock = NSLock()
    private var runningStatus: UInt8 = 0
    private var message: [UInt8] = []
    var onControl: ((String, Int?) -> Void)?
    func start() throws {
        let status = MIDIClientCreateWithBlock("KosaEdit" as CFString, &client, nil)
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        let process: MIDIReadBlock = { [weak self] list, _ in self?.read(list) }
        let result = MIDIInputPortCreateWithBlock(client, "KosaEdit controls" as CFString, &port, process)
        guard result == noErr else { stop(); throw NSError(domain: NSOSStatusErrorDomain, code: Int(result)) }
        for index in 0..<MIDIGetNumberOfSources() { MIDIPortConnectSource(port, MIDIGetSource(index), nil) }
        MIDIDestinationCreateWithBlock(client, "KosaEdit Input" as CFString, &destination, process)
    }
    private func read(_ list: UnsafePointer<MIDIPacketList>) {
        lock.lock(); defer { lock.unlock() }
        let first = UnsafeRawPointer(list).advanced(by: MemoryLayout<MIDIPacketList>.offset(of: \.packet)!).assumingMemoryBound(to: MIDIPacket.self)
        do {
            var packet = first
            for _ in 0..<list.pointee.numPackets {
                let offset = MemoryLayout<MIDIPacket>.offset(of: \.data)!
                let bytes = UnsafeRawPointer(packet).advanced(by: offset).assumingMemoryBound(to: UInt8.self)
                for i in 0..<Int(packet.pointee.length) {
                    let byte = bytes[i]
                    if byte >= 0xF8 { continue }
                    if byte & 0x80 != 0 { runningStatus = byte; message = []; continue }
                    guard runningStatus & 0xF0 == 0x90 else { continue }
                    message.append(byte)
                    if message.count == 2 {
                        if message[1] > 0 { let note = Int(message[0]); if note < 40 { onControl?("camera", note + 1) } else if let action = [60:"arm",61:"disarm",62:"play",63:"stop",64:"resume",65:"next"][note] { onControl?(action, nil) } }
                        message = []
                    }
                }
                packet = UnsafePointer(MIDIPacketNext(packet))
            }
        }
    }
    func stop() { if destination != 0 { MIDIEndpointDispose(destination); destination = 0 }; if port != 0 { MIDIPortDispose(port); port = 0 }; if client != 0 { MIDIClientDispose(client); client = 0 } }
    deinit { stop() }
}
