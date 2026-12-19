// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import OSLog
import SwiftSonic

/// Keeps `ServerState.isServerReachable` true only while the active server answers.
///
/// A network path alone is not enough: away from home, or with the server switched off, the
/// device is online but every library request fails, and the app showed errors instead of the
/// downloaded music. With the server marked unreachable, `isOnline` goes false and the app takes
/// the same offline paths as in airplane mode.
///
/// Checks run at launch (after the active server is restored), on every network path change and
/// when the app returns to the foreground. While the server is unreachable it is re-checked on a
/// fixed interval, so the library comes back by itself when the server does.
@MainActor
final class ServerReachabilityMonitor {
    /// A ping slower than this counts as no answer. Short, because the UI waits on the verdict.
    static let probeTimeout: Duration = .seconds(3)
    /// Last verdict, so the next launch starts from it (offline → downloads show at once).
    private static let lastReachableKey = "serverReachability.lastReachable"
    /// How often an unreachable server is tried again.
    static let retryInterval: Duration = .seconds(20)

    private let serverService: any ServerServiceProtocol
    private var probeTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?

    init(serverService: any ServerServiceProtocol) {
        self.serverService = serverService
    }

    /// Starts from the verdict of the previous session: if the server did not answer last time,
    /// the app opens offline and shows the downloaded music at once, then goes online by itself
    /// as soon as the server answers. Call once at launch, before the UI loads data.
    func restoreLastVerdict() {
        guard let last = UserDefaults.standard.object(forKey: Self.lastReachableKey) as? Bool,
              !last else { return }
        let state = serverService.state
        state.isServerReachable = false
        state.applyConnectivity()
    }

    /// Starts a fresh check, replacing any check or retry in flight.
    func check() {
        retryTask?.cancel()
        retryTask = nil
        probeTask?.cancel()
        probeTask = Task { [weak self] in await self?.probe() }
    }

    private func probe() async {
        let state = serverService.state
        guard state.activeServer != nil else {
            // Nothing to reach: never block the app on a missing server.
            setReachable(true)
            return
        }
        // Without a network path `isOnline` is already false; the path change re-checks.
        guard state.isNetworkAvailable else { return }

        // A server on a private home address cannot answer over cellular alone: no need to wait
        // for the ping to time out. Retried on the next path change (e.g. back on Wi-Fi).
        if !state.hasLocalNetworkPath,
           let host = URL(string: state.activeServer?.baseURL ?? "")?.host(),
           Self.isPrivateNetworkHost(host) {
            setReachable(false)
            return
        }

        let reachable = await Self.ping(serverService, timeout: Self.probeTimeout)
        guard !Task.isCancelled else { return }
        setReachable(reachable)
        if !reachable { scheduleRetry() }
    }

    private func setReachable(_ reachable: Bool) {
        let state = serverService.state
        if state.isServerReachable != reachable {
            Logger.network.notice("Server reachability → \(reachable, privacy: .public)")
            state.isServerReachable = reachable
        }
        UserDefaults.standard.set(reachable, forKey: Self.lastReachableKey)
        state.applyConnectivity()
    }

    /// True for hosts only reachable from a local network: private IPv4 ranges, link-local and
    /// unique-local IPv6, `.local` names and single-label names. Internal for tests.
    nonisolated static func isPrivateNetworkHost(_ rawHost: String) -> Bool {
        let host = rawHost.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host.hasSuffix(".local") { return true }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        if octets.count == 4, host.split(separator: ".").count == 4 {
            switch (octets[0], octets[1]) {
            case (10, _), (192, 168), (169, 254), (127, _): return true
            case (172, 16...31): return true
            default: return false
            }
        }
        if host.contains(":") {
            return host.hasPrefix("fe80") || host.hasPrefix("fc") || host.hasPrefix("fd")
        }
        return !host.contains(".")
    }

    private func scheduleRetry() {
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: Self.retryInterval)
            guard !Task.isCancelled else { return }
            self?.check()
        }
    }

    /// True when the server answered in time. An answer that is an error (wrong password, an API
    /// error) still proves the server is there; only transport failures and gateway errors from a
    /// reverse proxy in front of a stopped server count as unreachable.
    nonisolated private static func ping(_ service: any ServerServiceProtocol, timeout: Duration) async -> Bool {
        await withTaskGroup(of: Bool?.self) { group in
            group.addTask {
                do {
                    try await service.testConnection()
                    return true
                } catch {
                    return serverAnswered(error)
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? false
        }
    }

    /// Internal for tests.
    nonisolated static func serverAnswered(_ error: Error) -> Bool {
        if error is URLError { return false }
        guard let sonic = error as? SwiftSonicError else { return true }
        switch sonic {
        case .network:
            return false
        case .httpError(let statusCode, _, _):
            // 502/503/504 and the Cloudflare 52x/530 family: a proxy answered for a server that did not.
            return !(statusCode == 502 || statusCode == 503 || statusCode == 504
                     || (520...527).contains(statusCode) || statusCode == 530)
        default:
            return true
        }
    }
}
