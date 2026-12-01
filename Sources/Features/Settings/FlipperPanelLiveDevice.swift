import Foundation

/// No arbitrary storage access. All writes are validated by the SD-resident
/// Desktop Settings app in an explicitly opened, nonce-bound editing session.
@MainActor final class FlipperPanelLiveDevice: FlipperPanelDevice {
    private let ble = FlipperBLE.shared
    private let rpc = FlipperRPC.shared

    private func ready() throws {
        guard ble.state == .ready, ble.appBridgeV2 else { throw FlipperPanelError.notReady }
    }

    func supported() async throws -> Bool {
        try ready()
        do {
            let reply = try await ble.appBridgeRequest(appID: "runtime", command: "capabilities",
                                                       payload: Data(), timeout: 4)
            return AppBridgeParams.decode(reply)["p"] == "1"
        } catch AppBridgeError.firmwareError(let token) where token == "badcmd" {
            return false
        }
    }

    func open(session: String) async throws {
        try ready()
        _ = try FlipperPanelWire.session(session)
        let responses = try await rpc.command(timeout: 5) { main in
            main.content = .appLockStatusRequest(PBApp_LockStatusRequest())
        }
        var locked: Bool?
        for response in responses {
            if case .appLockStatusResponse(let status) = response.content { locked = status.locked }
        }
        guard let locked else { throw FlipperPanelError.invalidResponse }
        guard !locked else { throw FlipperPanelError.appBusy }
        _ = try await rpc.command(timeout: 8) { main in
            var request = PBApp_StartRequest()
            request.name = "Desktop"
            request.args = "panel_remote:" + session
            main.content = .appStartRequest(request)
        }
    }

    func read(session: String) async throws -> FlipperPanelSnapshot {
        let payload = try FlipperPanelWire.session(session)
        // The first read can race the FAP's subscription during startup. Reads
        // alone may retry; a write is NEVER replayed after an ambiguous outcome.
        for attempt in 0..<3 {
            do { return try FlipperPanelWire.decode(await request("get", payload: payload)) }
            catch AppBridgeError.timeout where attempt < 2 {
                try await Task.sleep(nanoseconds: 150_000_000)
            }
        }
        throw AppBridgeError.timeout
    }

    func saveLayout(session: String, generation: UInt32, layout: FlipperPanelLayout) async throws -> FlipperPanelSnapshot {
        let payload = try FlipperPanelWire.layout(session: session, generation: generation, layout: layout)
        return try FlipperPanelWire.decode(await request("layout", payload: payload))
    }

    func saveCycle(session: String, expected: Int, value: Int) async throws -> FlipperPanelSnapshot {
        let payload = try FlipperPanelWire.cycle(session: session, expected: expected, value: value)
        return try FlipperPanelWire.decode(await request("cycle", payload: payload))
    }

    func close(session: String) async throws {
        _ = try await request("close", payload: FlipperPanelWire.session(session))
    }

    private func request(_ command: String, payload: Data) async throws -> Data {
        try ready()
        guard payload.count <= 32 else { throw FlipperPanelError.invalidResponse }
        return try await ble.appBridgeRequest(appID: FlipperPanelWire.appID, command: command,
                                              payload: payload, timeout: command == "get" ? 2 : 8)
    }
}
