package com.doyourwork.app

import com.doyourwork.app.engine.Backup
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.model.Chore
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Family
import com.doyourwork.app.model.Player
import com.doyourwork.app.model.Status
import com.doyourwork.app.sync.FamilyKeys
import com.doyourwork.app.sync.JoinCode
import com.doyourwork.app.sync.LogSync
import com.doyourwork.app.sync.MemoryRelay
import com.doyourwork.app.sync.MemorySessionStore
import com.doyourwork.app.sync.Relay
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** The chore of the day. Same test vectors as iOS's `ChoreOfDayTests`. */
class ChoreOfDayTest {
    private val zone: ZoneId = ZoneOffset.UTC
    /** 2 December 2026 is a Wednesday. */
    private fun day(d: Int, month: Int = 12): LocalDate = LocalDate.of(2026, month, d)
    private fun at(d: Int, hour: Int = 10, month: Int = 12): Long = day(d, month).atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()
    private fun chore(id: String, weekdays: List<Int>? = null, every: Int? = null, pts: Int = 10) =
        Chore(id, id, "other", pts, listOf(4, 6, 8), listOf(0, 3, 7), weekdays, every)
    private fun log(choreId: String, t: Long, status: String = Status.APPROVED, player: String = "1") =
        ChoreLog(id = "$choreId$t$player", playerId = player, playerName = "p", choreId = choreId, choreName = choreId,
            points = 10, minutes = 4, status = status, timestamp = t)
    private fun pick(pool: List<Chore>, on: LocalDate, logs: List<ChoreLog>) = Engine.choreOfTheDay(pool, on, logs, zone)

    /** No schedules, so every chore is a candidate: c and d never done, then b (3 days), e (1), a (0).
     *  The shortlist is c, d, b; fnv1a of the day picks 2 on the 2nd, 1 on the 3rd, 0 on the 6th. */
    private val plain = listOf("a", "b", "c", "d", "e")
    private val plainLogs = listOf(log("a", at(1)), log("b", at(28, month = 11)), log("e", at(30, month = 11), player = "2"))

    @Test fun picksFromTheLongestLeftByTheDay() {
        val pool = plain.map { chore(it) }
        assertEquals("b", pick(pool, day(2), plainLogs))
        assertEquals("d", pick(pool, day(3), plainLogs))
        assertEquals("c", pick(pool, day(6), plainLogs))
    }

    @Test fun deterministic() {
        val pool = plain.map { chore(it) }
        // Any order of chores or logs: the same pick.
        assertEquals("b", pick(pool.reversed(), day(2), plainLogs.reversed()))
        assertEquals(pick(pool, day(2), plainLogs), pick(pool, day(2), plainLogs))
    }

    @Test fun stableDuringTheDayAfterSomeoneDoesIt() {
        val pool = plain.map { chore(it) }
        // Someone does it (and something else) that morning: still the same pick.
        val later = plainLogs + listOf(log("b", at(2, 9), Status.PENDING, player = "2"), log("c", at(2, 9)))
        assertEquals("b", pick(pool, day(2), later))
        // A turned-down try never counts as done.
        assertEquals("b", pick(pool, day(2), plainLogs + log("c", at(1), Status.REJECTED)))
        // The next day those count: b and c were just done, so the shortlist is d, e, a.
        assertEquals("e", pick(pool, day(3), later))
    }

    @Test fun dueChoresComeFirst() {
        val pool = listOf(chore("a"), chore("b"), chore("sheets", every = 2), chore("plants", weekdays = listOf(4)), chore("trash", every = 3))
        val logs = listOf(log("sheets", at(30, month = 11)), log("trash", at(1)))
        // Wednesday 2nd: plants (never done) and sheets are due; a and b, never done, aren't.
        assertEquals("plants", pick(pool, day(2), logs))
        // Thursday 3rd: only sheets is due.
        assertEquals("sheets", pick(pool, day(3), logs))
        // Sheets done on the 2nd: nothing's due on the 3rd, so it's every chore again: a, b, plants.
        assertEquals("b", pick(pool, day(3), logs + log("sheets", at(2, 9), Status.PENDING)))
    }

    @Test fun emptyAndOne() {
        assertNull(pick(emptyList(), day(2), emptyList()))
        assertNull(pick(emptyList(), day(2), plainLogs))
        assertEquals("solo", pick(listOf(chore("solo")), day(2), emptyList()))
        assertEquals("solo", pick(listOf(chore("solo")), day(3), listOf(log("solo", at(2, 9)))))
    }

    @Test fun topOfThePickerAndDoublePoints() {
        val pool = listOf("a", "b", "c").map { Engine.enrich(chore(it), 0) }
        assertEquals(listOf("c", "b", "a"), Engine.choreOfDayFirst(Engine.dueFirst(pool, setOf("b")), "c").map { it.id })
        assertEquals(listOf("a", "b", "c"), Engine.choreOfDayFirst(pool, null).map { it.id })
        assertEquals(listOf("a", "b", "c"), Engine.choreOfDayFirst(pool, "gone").map { it.id })
        assertEquals(30, Engine.logPoints(chore("a", pts = 15), true))
        assertEquals(15, Engine.logPoints(chore("a", pts = 15), false))
    }

    // ─── The flag on a log ──────────────────────────────────────────────────

    @Test fun flagIsKeptLocallyAndInBackupsOnlyWhenTrue() {
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
        val starred = log("a", at(2)).copy(choreOfDay = true)
        val saved = json.encodeToString(listOf(starred, log("b", at(2))))
        assertEquals(listOf(true, false), json.decodeFromString<List<ChoreLog>>(saved).map { it.choreOfDay })
        // Saves from before it read as not starred.
        val old = """[{"id":"x","playerId":"1","playerName":"p","choreId":"a","choreName":"a","points":8,"status":"approved","timestamp":0}]"""
        assertEquals(false, json.decodeFromString<List<ChoreLog>>(old).single().choreOfDay)

        val family = Family(members = listOf(Player("1", "p")), chores = listOf(chore("a"), chore("b")), nextPlayerId = 2)
        val b = Backup.make(family, family.chores!!, listOf(starred, log("b", at(2))), emptyList(), "android-public", "1.8", at(2))
        val text = Backup.encode(b)
        assertEquals("written only for the starred log", 1, text.split("choreOfDay").size - 1)
        assertEquals(listOf(true, false), Backup.replace(Backup.decode(text)).logs.map { it.choreOfDay })
    }

    @Test fun flagTravelsThroughTheRelay() {
        val server = MemoryRelay()
        val a = Relay(FamilyKeys.generate(), MemorySessionStore(), MemoryRelay.CONFIG, http = server)
        a.createHousehold()
        val scanned = JoinCode.parse(a.makeJoinCode().first.text)
        val b = Relay(scanned.keys, MemorySessionStore(), MemoryRelay.CONFIG, http = server)
        assertTrue(b.join(scanned))

        LogSync.run(a, listOf(log("a", at(2)).copy(choreOfDay = true), log("b", at(2))))
        val onB = LogSync.run(b, emptyList())
        assertEquals(mapOf("a" to true, "b" to false), onB.associate { it.choreId to it.choreOfDay })
    }
}
