import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DoYourWorkCore

/// Job: when I join a family by QR, I want the real reason it failed, so I can fix it.
/// Each test is Given (a family and a fresh code) / When (the scanning phone's join meets one kind of
/// failure) / Then (the message names that failure, and only a real network failure says "Can't reach").
final class JoinFailureTests: XCTestCase {
    /// The in-memory relay, except where `rule` answers a request itself (or throws, like a dropped connection).
    final class Scripted: RelayHTTP, @unchecked Sendable {
        let real: MemoryRelay
        let rule: @Sendable (URLRequest) throws -> (Data, Int)?
        init(_ real: MemoryRelay, _ rule: @escaping @Sendable (URLRequest) throws -> (Data, Int)?) { self.real = real; self.rule = rule }
        func send(_ req: URLRequest) async throws -> (Data, Int) {
            if let out = try rule(req) { return out }
            return try await real.send(req)
        }
    }

    /// Given a family with a fresh code, when another phone joins through `rule`, then this is why it failed (nil: it joined).
    func joinFailure(sessions: RelaySessionStore = MemorySessionStore(),
                     _ rule: @escaping @Sendable (URLRequest) throws -> (Data, Int)?) async throws -> JoinFailure? {
        let server = MemoryRelay()
        let admin = RelayClient(keys: FamilyKeys.generate(), config: MemoryRelay.config, sessions: MemorySessionStore(), http: server)
        try await admin.createHousehold()
        let code = try JoinCode(scanned: try await admin.makeJoinCode().code.text)
        let phone = RelayClient(keys: code.keys, config: MemoryRelay.config, sessions: sessions, http: Scripted(server, rule))
        do { _ = try await phone.join(code); return nil } catch { return JoinFailure(error) }
    }

    static func path(_ r: URLRequest) -> String { r.url?.path ?? "" }
    static func body(_ s: String) -> Data { Data(s.utf8) }

    func testNoConnectionStillSaysCantReach() async throws {
        let why = try await joinFailure { _ in throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(why, .offline)
        XCTAssertEqual(why?.message, "Can't reach the server. Check the connection and try again.")
    }

    func testTimeoutAndLostConnectionSayCantReach() async throws {
        for code in [URLError.Code.timedOut, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed] {
            let why = try await joinFailure { _ in throw URLError(code) }
            XCTAssertEqual(why, .offline, "\(code)")
        }
    }

    func testRateLimitedSignInSaysWait() async throws {
        let why = try await joinFailure { r in
            Self.path(r) == "/auth/v1/signup" ? (Self.body(#"{"code":429,"error_code":"over_request_rate_limit"}"#), 429) : nil
        }
        XCTAssertEqual(why, .busy)
        XCTAssertTrue(why!.message.contains("too many tries"))
        XCTAssertFalse(why!.message.contains("Can't reach"))
    }

    func testRefusedSignInSaysSignIn() async throws {
        let why = try await joinFailure { r in
            Self.path(r) == "/auth/v1/signup" ? (Self.body(#"{"error_code":"anonymous_provider_disabled"}"#), 422) : nil
        }
        XCTAssertEqual(why, .signInRefused(422))
        XCTAssertTrue(why!.message.contains("sign-in"))
        XCTAssertTrue(why!.message.contains("422"))
    }

    /// A phone left with an expired sign-in whose refresh the server no longer accepts.
    func testStaleSignInThatCantRefreshSaysSignIn() async throws {
        let stale = MemorySessionStore(RelaySession(accessToken: "old", refreshToken: "gone", expiresAt: 0, userId: "u-old"))
        let why = try await joinFailure(sessions: stale) { r in
            Self.path(r) == "/auth/v1/token" ? (Self.body(#"{"error_code":"refresh_token_not_found"}"#), 400) : nil
        }
        XCTAssertEqual(why, .signInRefused(400))
    }

    func testRefusedJoinSaysTheJoinWasTurnedDown() async throws {
        let why = try await joinFailure { r in
            Self.path(r) == "/rest/v1/rpc/join_household" ? (Self.body(#"{"code":"42501","message":"permission denied"}"#), 403) : nil
        }
        XCTAssertEqual(why, .refused(403))
        XCTAssertTrue(why!.message.contains("turned down the join"))
    }

    func testServerErrorSaysTryLater() async throws {
        for code in [500, 503, 544] {
            let why = try await joinFailure { r in
                Self.path(r) == "/rest/v1/rpc/join_household" ? (Self.body("upstream error"), code) : nil
            }
            XCTAssertEqual(why, .serverError(code))
            XCTAssertTrue(why!.message.contains("error \(code)"))
        }
    }

    func testUnreadableAnswerSaysSo() async throws {
        let join = try await joinFailure { r in Self.path(r) == "/rest/v1/rpc/join_household" ? (Self.body(#"{"x":1}"#), 200) : nil }
        XCTAssertEqual(join, .badResponse)
        let signIn = try await joinFailure { r in Self.path(r) == "/auth/v1/signup" ? (Self.body("<html>portal</html>"), 200) : nil }
        XCTAssertEqual(signIn, .badResponse, "a sign-in page in the way (hotel Wi-Fi) isn't a refused sign-in")
    }

    func testAHealthyJoinStillWorks() async throws {
        let why = try await joinFailure { _ in nil }
        XCTAssertNil(why)
    }

    func testEveryMessageIsDistinct() {
        let all: [JoinFailure] = [.offline, .busy, .signInRefused(400), .refused(403), .serverError(500), .badResponse]
        XCTAssertEqual(Set(all.map(\.message)).count, all.count)
        XCTAssertEqual(all.filter { $0.message.hasPrefix("Can't reach") }, [.offline])
    }
}
