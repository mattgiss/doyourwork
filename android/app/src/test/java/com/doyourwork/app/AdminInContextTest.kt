package com.doyourwork.app

import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Status
import com.doyourwork.app.ui.waitingByPlayer
import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Admin where it's used: the five-minute unlock, and what the family tiles count as waiting. */
class AdminInContextTest {
    @Test fun oneUnlockLastsFiveMinutes() {
        val at = 1_000_000L
        val until = at + ADMIN_UNLOCK_MS
        assertEquals(5 * 60_000L, ADMIN_UNLOCK_MS)
        assertTrue(adminIsUnlocked(until, at))
        assertTrue(adminIsUnlocked(until, until - 1))
        assertFalse("and then it asks again", adminIsUnlocked(until, until))
        assertFalse("locked is 0", adminIsUnlocked(0L, at))
    }

    @Test fun familyTilesCountWhatTheFeedCanStillApprove() {
        val zone = ZoneId.of("UTC")
        val today = LocalDate.of(2026, 11, 28)
        fun at(daysAgo: Long) = today.minusDays(daysAgo).atTime(12, 0).atZone(zone).toInstant().toEpochMilli()
        fun log(id: String, player: String, status: String, daysAgo: Long) =
            ChoreLog(id, null, player, "p$player", "c$id", "chore $id", 1, null, status, at(daysAgo))
        val logs = listOf(
            log("1", "1", Status.PENDING, 0), log("2", "1", Status.PENDING, 3), log("3", "1", Status.APPROVED, 0),
            log("4", "2", Status.REJECTED, 0),
            // Older than the feed's week: nowhere to approve it, so it isn't counted.
            log("5", "2", Status.PENDING, 9),
        )
        assertEquals(mapOf("1" to 2), waitingByPlayer(logs, today, zone))
    }
}
