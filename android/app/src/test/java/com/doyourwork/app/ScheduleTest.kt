package com.doyourwork.app

import com.doyourwork.app.engine.Engine
import com.doyourwork.app.model.Chore
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Status
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** Chores that repeat on set days or every few days. Kept in step with iOS's `ScheduleTests`. */
class ScheduleTest {
    private val zone: ZoneId = ZoneOffset.UTC
    /** 2 December 2026 is a Wednesday. */
    private fun day(d: Int): LocalDate = LocalDate.of(2026, 12, d)
    private fun at(d: Int, hour: Int = 10): Long = day(d).atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()
    private fun chore(id: String, weekdays: List<Int>? = null, every: Int? = null) =
        Chore(id, id, "other", 10, listOf(4, 6, 8), listOf(0, 3, 7), weekdays, every)
    private fun log(choreId: String, t: Long, status: String = Status.APPROVED, player: String = "1") =
        ChoreLog(id = "$choreId$t$player", playerId = player, playerName = "p", choreId = choreId, choreName = choreId,
            points = 10, minutes = 4, status = status, timestamp = t)

    @Test fun weekdays() {
        val plants = chore("plants", weekdays = listOf(4)) // Wednesday
        assertTrue(Engine.isDue(plants, day(2), emptyList(), zone))
        assertFalse(Engine.isDue(plants, day(3), emptyList(), zone))
        assertTrue(Engine.isDue(plants, day(9), emptyList(), zone))
        // Done today by anyone: no longer due. A turned-down try doesn't count.
        assertFalse(Engine.isDue(plants, day(2), listOf(log("plants", at(2, 9), player = "2")), zone))
        assertTrue(Engine.isDue(plants, day(2), listOf(log("plants", at(2, 9), Status.REJECTED)), zone))
        assertFalse(Engine.isDue(plants, day(2), listOf(log("plants", at(2, 9), Status.PENDING)), zone))
    }

    @Test fun everyFewDays() {
        val sheets = chore("sheets", every = 3)
        assertTrue("never done is due", Engine.isDue(sheets, day(2), emptyList(), zone))
        val done = listOf(log("sheets", at(2, 20)))
        assertFalse(Engine.isDue(sheets, day(3), done, zone))
        assertFalse(Engine.isDue(sheets, day(4), done, zone))
        assertTrue(Engine.isDue(sheets, day(5), done, zone))
        assertTrue("stays due until it's done", Engine.isDue(sheets, day(8), done, zone))
        assertTrue("a later log doesn't count", Engine.isDue(sheets, day(1), done, zone))
    }

    @Test fun noSchedule() {
        assertFalse(Engine.isDue(chore("dishes"), day(2), emptyList(), zone))
        assertFalse(chore("dishes").hasSchedule)
        assertFalse(chore("x", emptyList(), 0).hasSchedule)
        assertTrue(chore("x", every = 2).hasSchedule)
    }

    @Test fun tomorrowLeavesOutToday() {
        val pool = listOf(chore("plants", listOf(5)), chore("sheets", every = 2), chore("trash", every = 3), chore("dishes"))
        val logs = listOf(log("trash", at(1, 9)))
        assertEquals(setOf("sheets"), Engine.dueIds(pool, day(2), logs, zone))
        assertEquals(listOf("plants"), Engine.dueTomorrow(pool, logs, at(2), zone).map { it.id })
        assertEquals(listOf("trash"), Engine.dueTomorrow(pool, logs, at(3), zone).map { it.id })
    }

    @Test fun dueFirstAndSuggest() {
        val pool = listOf(chore("a"), chore("b"), chore("c", every = 2)).map { Engine.enrich(it, 0) }
        assertEquals(listOf("c", "a", "b"), Engine.dueFirst(pool, setOf("c")).map { it.id })
        assertEquals(listOf("c", "a"), Engine.suggestFill(emptyList(), pool, cap = 8, due = setOf("c")))
    }

    @Test fun scheduleText() {
        assertEquals("Every Wednesday", Engine.scheduleText(chore("x", listOf(4))))
        assertEquals("Mondays and Thursdays", Engine.scheduleText(chore("x", listOf(5, 2))))
        assertEquals("Mondays, Wednesdays and Fridays", Engine.scheduleText(chore("x", listOf(2, 4, 6))))
        assertEquals("Every day", Engine.scheduleText(chore("x", (1..7).toList())))
        assertEquals("Every day", Engine.scheduleText(chore("x", every = 1)))
        assertEquals("Every week", Engine.scheduleText(chore("x", every = 7)))
        assertEquals("Every 3 days", Engine.scheduleText(chore("x", every = 3)))
        assertNull(Engine.scheduleText(chore("x")))
    }

    @Test fun oldSavesAndIos() {
        val json = Json { ignoreUnknownKeys = true }
        val old = json.decodeFromString<Chore>("""{"id":"a","name":"a","cat":"other","pts":5,"tiers":[1,2,2],"tierDays":[0,3,7]}""")
        assertNull(old.weekdays); assertNull(old.everyDays)
        assertFalse(json.encodeToString(old).contains("weekdays"))
        // As iOS writes it: missing fields left out.
        val ios = json.decodeFromString<Chore>("""{"id":"a","name":"a","cat":"other","pts":5,"tiers":[1,2,2],"tierDays":[0,3,7],"weekdays":[4]}""")
        assertEquals(listOf(4), ios.weekdays)
    }
}
