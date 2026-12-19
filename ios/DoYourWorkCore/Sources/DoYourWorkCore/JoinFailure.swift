import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Why scanning a family's code didn't add this phone, in words the person can act on. Before this,
/// every failure read "Can't reach the server", even when the server answered and said no.
/// Android's `JoinFailure.kt` is the same.
public enum JoinFailure: Equatable, Sendable {
    /// No connection, or the server couldn't be reached at all.
    case offline
    /// The server is limiting tries (HTTP 429), usually too many sign-ins from one network.
    case busy
    /// The server turned down this phone's anonymous sign-in.
    case signInRefused(Int)
    /// Signed in, but the server refused the join itself.
    case refused(Int)
    /// The server failed (HTTP 5xx).
    case serverError(Int)
    /// The server answered with something the app can't read.
    case badResponse

    public init(_ error: Error) {
        switch error {
        case is URLError: self = .offline
        case RelayError.signIn(let code, _): self = Self.status(code, signIn: true)
        case RelayError.http(let code, _): self = Self.status(code, signIn: false)
        case RelayError.badResponse, is DecodingError: self = .badResponse
        default:
            // Anything else from the network layer is still a connection problem.
            self = (error as NSError).domain == NSURLErrorDomain ? .offline : .badResponse
        }
    }

    private static func status(_ code: Int, signIn: Bool) -> JoinFailure {
        if code == 429 { return .busy }
        if code >= 500 { return .serverError(code) }
        if code <= 0 { return .badResponse }
        return signIn ? .signInRefused(code) : .refused(code)
    }

    public var message: String {
        switch self {
        case .offline: "Can't reach the server. Check the connection and try again."
        case .busy: "The server is getting too many tries right now. Wait a few minutes, then scan again. (error 429)"
        case .signInRefused(let code): "The server turned down this phone's sign-in. Try again, and if it keeps happening, tell whoever set up the family. (sign-in error \(code))"
        case .refused(let code): "The server turned down the join. Ask for a new code and scan again. (error \(code))"
        case .serverError(let code): "The server had a problem. Try again in a few minutes. (error \(code))"
        case .badResponse: "The server's answer didn't make sense. Update the app and try again."
        }
    }
}
