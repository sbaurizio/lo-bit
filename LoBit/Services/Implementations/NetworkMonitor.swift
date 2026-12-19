// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import Network
import OSLog

/// Wraps NWPathMonitor and keeps ServerState.isOnline in sync.
/// Start once from AppContainer; safe to call from any context.
final class NetworkMonitor: Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.sbaurizio.lobit.network", qos: .utility)

    /// `onPathChange` runs on the main actor after each update, so the server reachability can be
    /// re-checked when the device changes network (home Wi-Fi to cellular, for instance).
    func start(serverState: ServerState, onPathChange: (@MainActor @Sendable () -> Void)? = nil) {
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            let expensive = path.isExpensive
            // Cellular alone cannot reach a server on a private home address; Wi-Fi, Ethernet or a
            // VPN tunnel (reported as `.other`) can.
            let local = path.usesInterfaceType(.wifi)
                || path.usesInterfaceType(.wiredEthernet)
                || path.usesInterfaceType(.other)
            Task { @MainActor in
                serverState.hasLocalNetworkPath = local
                serverState.isNetworkAvailable = online
                serverState.applyConnectivity()
                serverState.isExpensive = expensive
                serverState.hasResolvedNetworkPath = true
                onPathChange?()
            }
        }
        monitor.start(queue: queue)
        Logger.network.debug("NetworkMonitor started.")
    }

    func stop() {
        monitor.cancel()
    }
}
