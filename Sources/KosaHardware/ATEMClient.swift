import Foundation
import CATEM
import KosaCore

public struct ATEMError: LocalizedError, Equatable {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

/// A real Blackmagic SDK session. Rehearsal/simulation is deliberately outside this adapter.
/// SDK operations may block; call from a dedicated serial worker queue, not the UI thread.
public final class ATEMClient: @unchecked Sendable {
    private let session: OpaquePointer?
    private let lock = NSRecursiveLock()
    private let decoder = JSONDecoder()
    private var cachedSnapshot: ATEMSnapshot?
    private var metadataRevision: UInt64?
    private var metadataEvents = false
    private var lastMetadataRefresh = -Double.infinity

    public init() { session = CATEMCreate() }
    deinit { if let session { CATEMDestroy(session) } }

    public var isConnected: Bool {
        lock.lock(); defer { lock.unlock() }
        return CATEMIsConnected(session) != 0
    }

    @discardableResult
    public func connect(host: String) throws -> ATEMSnapshot {
        lock.lock(); defer { lock.unlock() }
        let address = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { throw ATEMError("Podaj adres IP lub nazwę hosta ATEM.") }
        var error: UnsafeMutablePointer<CChar>?
        clearSnapshotCache()
        let success = address.withCString { CATEMConnect(session, $0, &error) }
        try requireSuccess(success, error: error)
        do { return try snapshot(refreshMetadata: true) }
        catch { clearSnapshotCache(); CATEMDisconnect(session); throw error }
    }

    public func disconnect() {
        lock.lock(); defer { lock.unlock() }
        clearSnapshotCache(); CATEMDisconnect(session)
    }

    /// Regular polling reads only changing routing/transition state. Input
    /// names, capability matrices and macro descriptors retain their storage
    /// until SDK metadata callbacks invalidate them. The explicit operator
    /// refresh bypasses this cache; unsupported callbacks use a 1 s fallback.
    /// A 5 s safety refresh also covers SDK properties without change events
    /// (including AUX availability masks). Dispatch always checks availability.
    public func snapshot(refreshMetadata: Bool = false) throws -> ATEMSnapshot {
        lock.lock(); defer { lock.unlock() }
        do {
            if refreshMetadata || cachedSnapshot == nil { return try fullSnapshot() }
            var error: UnsafeMutablePointer<CChar>?
            guard let json = CATEMCopyOutputStateJSON(session, &error) else { throw consumeError(error) }
            defer { CATEMFreeString(json); if let error { CATEMFreeString(error) } }
            let value = try decoder.decode(WireOutputState.self, from: Data(bytes: json, count: strlen(json)))
            guard let cached = cachedSnapshot else { return try fullSnapshot() }
            let shapeMatches = value.program.count == cached.program.count && value.preview.count == cached.preview.count
                && value.aux.count == cached.aux.count && value.inTransition.count == cached.meCapabilities.count
            let metadataExpired = ProcessInfo.processInfo.systemUptime - lastMetadataRefresh >= (metadataEvents ? 5 : 1)
            guard shapeMatches, value.videoModeCode == cached.videoModeCode, value.metadataRevision == metadataRevision,
                  value.metadataEvents == metadataEvents, !metadataExpired else { return try fullSnapshot() }
            guard value.connected else { throw ATEMError("Brak połączenia z ATEM.") }
            var result = cached
            result.program = value.program; result.preview = value.preview; result.aux = value.aux
            for index in result.meCapabilities.indices where result.meCapabilities[index].inTransition != value.inTransition[index] {
                result.meCapabilities[index].inTransition = value.inTransition[index]
            }
            cachedSnapshot = result
            return result
        } catch {
            clearSnapshotCache()
            if let error = error as? ATEMError { throw error }
            throw ATEMError("Nie można odczytać stanu zwróconego przez ATEM SDK: \(error.localizedDescription)")
        }
    }
    private func fullSnapshot() throws -> ATEMSnapshot {
        var error: UnsafeMutablePointer<CChar>?
        guard let json = CATEMCopySnapshotJSON(session, &error) else { throw consumeError(error) }
        defer { CATEMFreeString(json); if let error { CATEMFreeString(error) } }
        let value = try decoder.decode(WireSnapshot.self, from: Data(bytes: json, count: strlen(json)))
        let result = value.snapshot
        guard result.connected else { throw ATEMError("Brak połączenia z ATEM.") }
        cachedSnapshot = result; metadataRevision = value.metadataRevision
        metadataEvents = value.metadataEvents ?? false; lastMetadataRefresh = ProcessInfo.processInfo.systemUptime
        return result
    }
    private func clearSnapshotCache() {
        cachedSnapshot = nil; metadataRevision = nil; metadataEvents = false; lastMetadataRefresh = -Double.infinity
    }

    /// Drains callback-captured local values only. This method deliberately does
    /// not take the SDK lock or perform SDK reads, and is safe on the clock queue.
    public func drainRoutingEvents() -> ATEMRoutingEvents {
        var error: UnsafeMutablePointer<CChar>?
        guard let json = CATEMCopyRoutingEventsJSON(session, &error) else {
            if let error { CATEMFreeString(error) }; return .init()
        }
        defer { CATEMFreeString(json); if let error { CATEMFreeString(error) } }
        struct Wire: Decodable {
            struct Event: Decodable { let kind: Int; let index: Int; let inputID: UInt64; let uptime: Double }
            let supported: Bool; let droppedCount: UInt64; let events: [Event]
        }
        guard let value = try? JSONDecoder().decode(Wire.self, from: Data(bytes: json, count: strlen(json))) else { return .init() }
        return .init(events: value.events.compactMap { event in
            guard (0...2).contains(event.kind), event.index >= 0, event.uptime.isFinite else { return nil }
            return .init(route: .init(kind: event.kind == 0 ? .program : event.kind == 1 ? .preview : .aux, index: event.index),
                         inputID: event.inputID, uptime: event.uptime)
        }, droppedCount: value.droppedCount, supported: value.supported)
    }

    public func execute(_ command: SwitcherCommand) throws {
        lock.lock(); defer { lock.unlock() }
        switch command {
        case let .source(inputID, route, transition, frames):
            guard route.index >= 0, let index = UInt32(exactly: route.index) else {
                throw ATEMError("Nieprawidłowy indeks wyjścia ATEM.")
            }
            // Preview and AUX are immediate routes; do not silently reinterpret an AUTO cue.
            guard route.kind == .program || transition == .cut else {
                throw ATEMError("Preview i AUX obsługują wybór źródła CUT. Przejścia AUTO wykonuje Program.")
            }
            let duration: UInt32
            if transition == .cut { duration = 0 }
            else {
                guard (1...250).contains(frames) else { throw ATEMError("Przejście musi trwać 1–250 klatek.") }
                duration = UInt32(frames)
            }
            let kind = route.kind == .program ? CATEMCommandProgram : route.kind == .preview ? CATEMCommandPreview : CATEMCommandAux
            try send(kind: kind, index: index, inputID: inputID, transition: transition.native, frames: duration)
        case let .macro(index):
            guard index >= 0, let nativeIndex = UInt32(exactly: index) else { throw ATEMError("Nieprawidłowy indeks makra ATEM.") }
            try send(kind: CATEMCommandMacro, index: nativeIndex)
        }
    }

    /// Execute the hardware CUT/AUTO using the operator's current Preview and key selection.
    public func performCut(meIndex: Int) throws { try performManual(kind: CATEMCommandCut, meIndex: meIndex) }
    public func performAuto(meIndex: Int) throws { try performManual(kind: CATEMCommandAuto, meIndex: meIndex) }

    private func performManual(kind: CATEMCommandKind, meIndex: Int) throws {
        lock.lock(); defer { lock.unlock() }
        guard meIndex >= 0, let index = UInt32(exactly: meIndex) else { throw ATEMError("Nieprawidłowy indeks M/E ATEM.") }
        try send(kind: kind, index: index)
    }

    private func send(kind: CATEMCommandKind, index: UInt32, inputID: UInt64 = 0, transition: CATEMTransition = CATEMTransitionCut, frames: UInt32 = 0) throws {
        var error: UnsafeMutablePointer<CChar>?
        let result = CATEMExecute(session, kind, index, inputID, transition, frames, &error)
        try requireSuccess(result, error: error)
    }

    private func requireSuccess(_ result: Int32, error: UnsafeMutablePointer<CChar>?) throws {
        if result == 0 { throw consumeError(error) }
        if let error { CATEMFreeString(error) }
    }
    private func consumeError(_ error: UnsafeMutablePointer<CChar>?) -> ATEMError {
        guard let error else { return ATEMError("Nieznany błąd ATEM SDK.") }
        defer { CATEMFreeString(error) }
        return ATEMError(String(cString: error))
    }
}

private extension TransitionKind {
    var native: CATEMTransition {
        switch self {
        case .cut: return CATEMTransitionCut
        case .mix: return CATEMTransitionMix
        case .dip: return CATEMTransitionDip
        case .wipe: return CATEMTransitionWipe
        case .dve: return CATEMTransitionDVE
        case .stinger: return CATEMTransitionStinger
        }
    }
}

private struct WireOutputState: Decodable {
    let connected: Bool
    let videoModeCode: UInt32
    let metadataRevision: UInt64
    let metadataEvents: Bool
    let program: [UInt64]
    let preview: [UInt64]
    let aux: [UInt64]
    let inTransition: [Bool]
}

private struct WireSnapshot: Decodable {
    let metadataRevision: UInt64?
    let metadataEvents: Bool?
    struct Input: Decodable { let id: UInt64; let name: String; let shortName: String; let type: String; let availabilityMask: UInt32 }
    struct ME: Decodable { let index: Int; let program: UInt64; let preview: UInt64; let inTransition: Bool; let inputIDs: [UInt64]; let transitions: [String] }
    struct Aux: Decodable { let index: Int; let sdkID: UInt64; let name: String; let source: UInt64; let inputIDs: [UInt64] }
    struct Macro: Decodable { let index: Int; let name: String; let valid: Bool; let hasUnsupportedOps: Bool }
    let model: String
    let videoModeCode: UInt32
    let connected: Bool
    let inputs: [Input]
    let meBlocks: [ME]
    let auxiliaries: [Aux]
    let macros: [Macro]
    var snapshot: ATEMSnapshot {
        ATEMSnapshot(model: model,
                     inputs: inputs.map { ATEMInput(id: $0.id, name: $0.name, shortName: $0.shortName, type: $0.type, availabilityMask: $0.availabilityMask) },
                     program: meBlocks.map(\.program), preview: meBlocks.map(\.preview), aux: auxiliaries.map(\.source), connected: connected,
                     meCapabilities: meBlocks.map { ATEMMECapabilities(index: $0.index, inputIDs: $0.inputIDs, transitions: $0.transitions.compactMap(TransitionKind.init(rawValue:)), inTransition: $0.inTransition) },
                     auxCapabilities: auxiliaries.map { ATEMAuxCapabilities(index: $0.index, sdkID: $0.sdkID, name: $0.name, inputIDs: $0.inputIDs) },
                     macros: macros.map { ATEMMacro(index: $0.index, name: $0.name, valid: $0.valid, hasUnsupportedOps: $0.hasUnsupportedOps) },
                     videoModeCode: videoModeCode)
    }
}
