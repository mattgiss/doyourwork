package com.doyourwork.app

import com.doyourwork.app.engine.Badge
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.engine.Rewards
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Dare
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.io.File
import java.time.ZoneOffset

/**
 * Ranks, GOAT of the week and badges against native/fixtures/rewards-scenarios.json, whose answers
 * come from an independent Python version (`python3 native/tools/rewards-scenarios.py`). The iOS
 * core's `RewardsTests` checks the same file.
 */
class RewardsTest {
    @Serializable data class TitleRow(val name: String, val minXp: Int)
    @Serializable data class BadgeRow(val id: String, val measure: String, val target: Int)
    @Serializable data class TitleVector(val xp: Int, val title: String, val next: String? = null, val toGo: Int? = null)
    @Serializable data class LogRow(
        val id: String, val playerId: String, val playerName: String, val choreId: String, val choreName: String,
        val points: Int, val status: String, val timestamp: Long,
    ) {
        fun log() = ChoreLog(id = id, playerId = playerId, playerName = playerName, choreId = choreId, choreName = choreName,
            points = points, status = status, timestamp = timestamp)
    }
    @Serializable data class DareRow(val from: String, val target: String, val choreId: String, val day: String)
    @Serializable data class WeekRow(val week: String, val winners: List<String>, val points: Int, val bonus: Boolean)
    @Serializable data class Expected(val playerId: String, val xp: Int, val stats: Map<String, Int>, val earned: List<String>, val weekly: Map<String, Int>)
    @Serializable data class Scenario(
        val name: String, val playerIds: List<String>, val logs: List<LogRow>, val dares: List<DareRow>,
        val goatWeeks: List<WeekRow>, val leaders: List<String>, val players: List<Expected>,
    )
    @Serializable data class Fixtures(
        val now: Long, val goatBonusChoreId: String, val titles: List<TitleRow>, val badges: List<BadgeRow>,
        val titleVectors: List<TitleVector>, val scenarios: List<Scenario>,
    )

    private val f: Fixtures = Json { ignoreUnknownKeys = true }.decodeFromString(File("../../native/fixtures/rewards-scenarios.json").readText())
    private val zone = ZoneOffset.UTC
    private val today = Engine.dayOf(f.now, zone)

    @Test fun tablesMatch() {
        assertEquals(f.goatBonusChoreId, Rewards.GOAT_BONUS_CHORE_ID)
        assertEquals(f.titles.map { it.name }, Rewards.titles.map { it.name })
        assertEquals(f.titles.map { it.minXp }, Rewards.titles.map { it.minXp })
        assertEquals(f.badges.map { it.id }, Rewards.badges.map { it.id })
        assertEquals(f.badges.map { it.measure }, Rewards.badges.map { it.measure.key })
        assertEquals(f.badges.map { it.target }, Rewards.badges.map { it.target })
        assertEquals(25, Rewards.titles.size)
        assertEquals(22, Rewards.badges.size)
        assertEquals(25, Rewards.titles.map { it.minXp }.toSet().size)
    }

    @Test fun titles() {
        for (v in f.titleVectors) {
            assertEquals("xp ${v.xp}", v.title, Rewards.title(v.xp).name)
            val next = Rewards.nextTitle(v.xp)
            assertEquals("xp ${v.xp}", v.next, next?.title?.name)
            assertEquals("xp ${v.xp}", v.toGo, next?.pointsToGo)
        }
        assertEquals("v1.0 · Beginner", Rewards.rankLine(0))
    }

    @Test fun scenarios() {
        for (s in f.scenarios) {
            val logs = s.logs.map { it.log() }
            val dares = s.dares.map { Dare(it.from, it.target, it.choreId, it.day) }
            val weeks = Rewards.goatWeeks(s.playerIds, logs, dares, today, zone)
            assertEquals(s.name, s.goatWeeks, weeks.map { WeekRow(it.week, it.winners, it.points, it.bonus) })
            assertEquals(s.name, s.leaders, Rewards.leaders(s.playerIds, logs, dares, today, zone))
            for (e in s.players) {
                val tag = "[${s.name}] player ${e.playerId}"
                val xp = Engine.xp(e.playerId, logs, zone) + Engine.dareXp(e.playerId, dares, logs, today, zone)
                assertEquals(tag, e.xp, xp)
                assertEquals(tag, e.weekly, Rewards.weeklyPoints(e.playerId, logs, dares, today, zone))
                val st = Rewards.stats(e.playerId, xp, weeks, logs, dares, today, zone)
                for (m in Badge.Measure.entries) assertEquals("$tag ${m.key}", e.stats[m.key], st.value(m))
                assertEquals(tag, e.earned, Rewards.badgeStatus(st).filter { it.earned }.map { it.badge.id })
                // This week's points are the leaderboard's.
                assertEquals(tag, Engine.weekPoints(e.playerId, logs, dares, today, zone),
                    Rewards.weeklyPoints(e.playerId, logs, dares, today, zone)[Engine.weekStart(today).toString()] ?: 0)
            }
        }
    }

    /** The two dollar badges stayed behind. */
    @Test fun noMoneyBadges() {
        assertFalse(Rewards.badges.any { '$' in it.detail || it.name == "Money Maker" || it.name == "Thousandaire" })
    }
}
