package com.doyourwork.app.sync

/**
 * Why scanning a family's code didn't add this phone, in words the person can act on. Before this,
 * every failure read "Can't reach the server", even when the server answered and said no.
 * The iOS app's `JoinFailure.swift` is the same.
 */
sealed class JoinFailure(val message: String) {
    /** No connection, or the server couldn't be reached at all. */
    data object Offline : JoinFailure("Can't reach the server. Check the connection and try again.")
    /** The server is limiting tries (HTTP 429), usually too many sign-ins from one network. */
    data object Busy : JoinFailure("The server is getting too many tries right now. Wait a few minutes, then scan again. (error 429)")
    /** The server turned down this phone's anonymous sign-in. */
    data class SignInRefused(val code: Int) :
        JoinFailure("The server turned down this phone's sign-in. Try again, and if it keeps happening, tell whoever set up the family. (sign-in error $code)")
    /** Signed in, but the server refused the join itself. */
    data class Refused(val code: Int) : JoinFailure("The server turned down the join. Ask for a new code and scan again. (error $code)")
    /** The server failed (HTTP 5xx). */
    data class ServerError(val code: Int) : JoinFailure("The server had a problem. Try again in a few minutes. (error $code)")
    /** The server answered with something the app can't read. */
    data object BadResponse : JoinFailure("The server's answer didn't make sense. Update the app and try again.")

    companion object {
        fun of(e: Throwable): JoinFailure = when (e) {
            is SignInException -> status(e.code, signIn = true)
            is HttpStatusException -> status(e.code, signIn = false)
            // kotlinx.serialization's errors are IllegalArgumentExceptions too: JSON that isn't what was asked for.
            is IllegalArgumentException -> BadResponse
            // No connection, DNS, timeouts, TLS: the server couldn't be reached.
            is java.io.IOException -> Offline
            else -> BadResponse
        }

        private fun status(code: Int, signIn: Boolean): JoinFailure = when {
            code == 429 -> Busy
            code >= 500 -> ServerError(code)
            code <= 0 -> BadResponse
            signIn -> SignInRefused(code)
            else -> Refused(code)
        }
    }
}
