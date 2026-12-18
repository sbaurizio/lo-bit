// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Testing
import Foundation
import SwiftSonic
@testable import LoBit

@Suite("Server reachability — offline when the server does not answer")
@MainActor
struct ServerReachabilityTests {

    @Test func onlineNeedsBothNetworkAndServer() {
        let state = ServerState()
        state.isNetworkAvailable = true
        state.isServerReachable = false
        state.applyConnectivity()
        #expect(state.isOnline == false)

        state.isServerReachable = true
        state.applyConnectivity()
        #expect(state.isOnline == true)

        state.isNetworkAvailable = false
        state.applyConnectivity()
        #expect(state.isOnline == false)
    }

    @Test func transportFailuresMeanUnreachable() {
        #expect(ServerReachabilityMonitor.serverAnswered(URLError(.timedOut)) == false)
        #expect(ServerReachabilityMonitor.serverAnswered(SwiftSonicError.network(URLError(.cannotConnectToHost))) == false)
        #expect(ServerReachabilityMonitor.serverAnswered(
            SwiftSonicError.httpError(statusCode: 502, endpoint: "ping", serverHost: nil)) == false)
        #expect(ServerReachabilityMonitor.serverAnswered(
            SwiftSonicError.httpError(statusCode: 530, endpoint: "ping", serverHost: nil)) == false)
    }

    @Test func anyServerAnswerMeansReachable() {
        #expect(ServerReachabilityMonitor.serverAnswered(
            SwiftSonicError.httpError(statusCode: 401, endpoint: "ping", serverHost: nil)) == true)
        #expect(ServerReachabilityMonitor.serverAnswered(
            SwiftSonicError.invalidConfiguration("x")) == true)
    }
}
