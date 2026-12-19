package com.doyourwork.app

import com.doyourwork.app.sync.FamilyKeys
import com.doyourwork.app.sync.JoinCode
import com.doyourwork.app.sync.JoinFailure
import com.doyourwork.app.sync.MemoryRelay
import com.doyourwork.app.sync.MemorySessionStore
import com.doyourwork.app.sync.Relay
import com.doyourwork.app.sync.RelayHttp
import com.doyourwork.app.sync.RelaySession
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.SocketTimeoutException
import java.net.URI
import java.net.UnknownHostException

/**
 * Job: when I join a family by QR, I want the real reason it failed, so I can fix it.
 * Each test is Given (a family and a fresh code) / When (the scanning phone's join meets one kind of
 * failure) / Then (the message names that failure, and only a real network failure says "Can't reach").
 * The same checks as the iOS app's JoinFailureTests.
 */
class JoinFailureTest {
    /** Given a family with a fresh code, when another phone joins through [rule], then this is why it failed (null: it joined). */
    private fun joinFailure(sessions: MemorySessionStore = MemorySessionStore(), rule: (path: String) -> Pair<Int, String>?): JoinFailure? {
        val server = MemoryRelay()
        val admin = Relay(FamilyKeys.generate(), MemorySessionStore(), MemoryRelay.CONFIG, http = server)
        admin.createHousehold()
        val code = JoinCode.parse(admin.makeJoinCode().first.text)
        val http = RelayHttp { method, url, headers, body -> rule(URI(url).path) ?: server.send(method, url, headers, body) }
        val phone = Relay(code.keys, sessions, MemoryRelay.CONFIG, http = http)
        return try { phone.join(code); null } catch (e: Exception) { JoinFailure.of(e) }
    }

    @Test fun noConnectionStillSaysCantReach() {
        val why = joinFailure { throw UnknownHostException("omemognwvcnonnzjmcxm.supabase.co") }
        assertEquals(JoinFailure.Offline, why)
        assertEquals("Can't reach the server. Check the connection and try again.", why!!.message)
        assertEquals(JoinFailure.Offline, joinFailure { throw SocketTimeoutException() })
    }

    @Test fun rateLimitedSignInSaysWait() {
        val why = joinFailure { if (it == "/auth/v1/signup") 429 to """{"error_code":"over_request_rate_limit"}""" else null }
        assertEquals(JoinFailure.Busy, why)
        assertTrue(why!!.message.contains("too many tries"))
        assertFalse(why.message.contains("Can't reach"))
    }

    @Test fun refusedSignInSaysSignIn() {
        val why = joinFailure { if (it == "/auth/v1/signup") 422 to """{"error_code":"anonymous_provider_disabled"}""" else null }
        assertEquals(JoinFailure.SignInRefused(422), why)
        assertTrue(why!!.message.contains("sign-in error 422"))
    }

    /** A phone left with an expired sign-in whose refresh the server no longer accepts. */
    @Test fun staleSignInThatCantRefreshSaysSignIn() {
        val stale = MemorySessionStore(RelaySession("old", "gone", 0, "u-old"))
        val why = joinFailure(stale) { if (it == "/auth/v1/token") 400 to """{"error_code":"refresh_token_not_found"}""" else null }
        assertEquals(JoinFailure.SignInRefused(400), why)
    }

    @Test fun refusedJoinSaysTheJoinWasTurnedDown() {
        val why = joinFailure { if (it == "/rest/v1/rpc/join_household") 403 to """{"code":"42501"}""" else null }
        assertEquals(JoinFailure.Refused(403), why)
        assertTrue(why!!.message.contains("turned down the join"))
    }

    @Test fun serverErrorSaysTryLater() {
        for (code in listOf(500, 503, 544)) {
            val why = joinFailure { if (it == "/rest/v1/rpc/join_household") code to "upstream error" else null }
            assertEquals(JoinFailure.ServerError(code), why)
            assertTrue(why!!.message.contains("error $code"))
        }
    }

    @Test fun unreadableAnswerSaysSo() {
        assertEquals(JoinFailure.BadResponse, joinFailure { if (it == "/rest/v1/rpc/join_household") 200 to """{"x":1}""" else null })
        assertEquals("a sign-in page in the way (hotel Wi-Fi) isn't a refused sign-in",
            JoinFailure.BadResponse, joinFailure { if (it == "/auth/v1/signup") 200 to "<html>portal</html>" else null })
    }

    @Test fun aHealthyJoinStillWorks() {
        assertNull(joinFailure { null })
    }

    @Test fun everyMessageIsDistinct() {
        val all = listOf(JoinFailure.Offline, JoinFailure.Busy, JoinFailure.SignInRefused(400), JoinFailure.Refused(403),
            JoinFailure.ServerError(500), JoinFailure.BadResponse)
        assertEquals(all.size, all.map { it.message }.toSet().size)
        assertEquals(listOf(JoinFailure.Offline), all.filter { it.message.startsWith("Can't reach") })
    }

    @Test fun messagesMatchTheIosApp() {
        assertEquals("The server turned down the join. Ask for a new code and scan again. (error 403)", JoinFailure.Refused(403).message)
        assertEquals("The server had a problem. Try again in a few minutes. (error 503)", JoinFailure.ServerError(503).message)
    }
}
