package com.doyourwork.app.engine

import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Dare
import com.doyourwork.app.model.Status
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * A rank's name: someone's version (v3.2) says how far they've come, their title (Legend) gives it
 * a name. Both come from the same lifetime points ([Engine.rank]), as the borders do.
 */
data class RankTitle(val name: String, val minXp: Int)

/**
 * One finished week's GOAT: whoever had the most points that week (a tie crowns everyone tied).
 * [week] is the Monday it started (yyyy-MM-dd), [winners] player ids sorted, [points] the winning
 * score. [bonus] is true for a week settled by a weekly bonus brought over from the family's earlier
 * records ([Rewards.GOAT_BONUS_CHORE_ID]) rather than by the scores.
 */
data class GoatWeek(val week: String, val winners: List<String>, val points: Int, val bonus: Boolean)

/**
 * A badge: earned once a number someone has built up reaches [target]. Nothing about badges is
 * stored; each phone works them out from the chore log, so old chores count too.
 */
data class Badge(val id: String, val emoji: String, val name: String, val detail: String, val measure: Measure, val target: Int) {
    enum class Measure(val key: String) {
        CHORES("chores"), POINTS("points"), GOAT_WINS("goatWins"), BEST_WEEK("bestWeek"), LONGEST_STREAK("longestStreak"),
        EARLY_BIRD("earlyBird"), NIGHT_OWL("nightOwl"), MOST_IN_A_DAY("mostInADay"), PERSONAL_BESTS("personalBests"),
    }
}

/** What badges are measured on, for one player. The same fields as iOS's `RewardStats`. */
data class RewardStats(
    /** Approved chores (one per chore per day; weekly bonuses aren't chores). */
    val chores: Int = 0,
    /** Lifetime points, as their version counts them (chore xp plus dare points). */
    val points: Int = 0,
    val goatWins: Int = 0,
    /** Their most points in one week. */
    val bestWeek: Int = 0,
    /** Their longest run of days with an approved chore. */
    val longestStreak: Int = 0,
    /** Chores done before noon. */
    val earlyBird: Int = 0,
    /** Chores done from 6 pm on. */
    val nightOwl: Int = 0,
    /** Their most chores in one day. */
    val mostInADay: Int = 0,
    /** Weeks that beat every earlier week of theirs (their first scoring week doesn't count). */
    val personalBests: Int = 0,
) {
    fun value(m: Badge.Measure): Int = when (m) {
        Badge.Measure.CHORES -> chores
        Badge.Measure.POINTS -> points
        Badge.Measure.GOAT_WINS -> goatWins
        Badge.Measure.BEST_WEEK -> bestWeek
        Badge.Measure.LONGEST_STREAK -> longestStreak
        Badge.Measure.EARLY_BIRD -> earlyBird
        Badge.Measure.NIGHT_OWL -> nightOwl
        Badge.Measure.MOST_IN_A_DAY -> mostInADay
        Badge.Measure.PERSONAL_BESTS -> personalBests
    }
}

/** A badge and how far someone has got, capped at its target. */
data class BadgeStatus(val badge: Badge, val progress: Int) {
    val earned: Boolean get() = progress >= badge.target
}

/**
 * Ranks, GOAT of the week and badges: one ladder of lifetime points, plus weekly wins and
 * milestones, all worked out from the chore log. The same on iOS (`Rewards.swift`), checked by both
 * against native/fixtures/rewards-scenarios.json.
 */
object Rewards {
    /**
     * The chore id of the weekly GOAT bonus brought over from the family's earlier records. A week
     * with one of these is won by whoever got it, instead of by the scores, so it isn't counted twice.
     */
    const val GOAT_BONUS_CHORE_ID = "v1-beat-the-goat"

    // ─── Titles ─────────────────────────────────────────────────────────────

    /**
     * 25 titles. The thresholds are the first chore app's levels on today's point scale (a 25th of
     * the old points). Expert Helper shared Dependable's threshold there; it sits between its
     * neighbours here so every title can be held.
     */
    val titles: List<RankTitle> = listOf(
        "Beginner" to 0, "Getting Started" to 400, "Chore Learner" to 600, "Helper" to 800, "Hard Worker" to 1200,
        "Dedicated" to 1600, "Committed" to 2000, "Reliable" to 2200, "Dependable" to 2400, "Expert Helper" to 2600,
        "Pro" to 2800, "Advanced" to 3000, "Elite" to 3200, "Master" to 3400, "Veteran" to 4000,
        "Champion" to 4400, "Hero" to 4800, "All-Star" to 5200, "Super Star" to 5600, "Legend" to 6000,
        "Mythic" to 7000, "Epic" to 8000, "Immortal" to 9000, "Divine" to 10000, "Ultimate" to 12000,
    ).map { RankTitle(it.first, it.second) }

    /** The title this many lifetime points has earned. */
    fun title(xp: Int): RankTitle = titles.lastOrNull { it.minXp <= xp } ?: titles[0]

    data class NextTitle(val title: RankTitle, val pointsToGo: Int)

    /** The next title, and how many more points it needs. Null at the top. */
    fun nextTitle(xp: Int): NextTitle? = titles.firstOrNull { it.minXp > xp }?.let { NextTitle(it, it.minXp - xp) }

    /** How a rank reads: "v3.2 · Legend". */
    fun rankLine(xp: Int): String = "${Engine.rank(xp).version} · ${title(xp).name}"

    // ─── Weeks ──────────────────────────────────────────────────────────────

    /**
     * Each week's points for a player (approved chores once per chore per day, plus settled dare
     * points), keyed by the Monday it starts. Weeks with nothing are left out. Same sum as
     * [Engine.weekPoints] for the current week.
     */
    fun weeklyPoints(playerId: String, logs: List<ChoreLog>, dares: List<Dare>, today: LocalDate, zone: ZoneId): Map<String, Int> {
        val out = HashMap<String, Int>()
        for ((day, log) in Engine.approvedOncePerDay(playerId, logs, zone)) {
            val k = Engine.weekStart(day).toString()
            out[k] = (out[k] ?: 0) + log.points
        }
        for (d in dares) {
            if (!Engine.settled(d, today) || (d.from != playerId && d.target != playerId)) continue
            val pts = Engine.darePoints(playerId, d, logs, zone)
            val day = runCatching { LocalDate.parse(d.day) }.getOrNull()
            if (pts == 0 || day == null) continue
            val k = Engine.weekStart(day).toString()
            out[k] = (out[k] ?: 0) + pts
        }
        return out.filterValues { it != 0 }
    }

    /**
     * Every finished week's GOAT among [playerIds] (the people who play), oldest first, from the
     * first week anyone scored to last week. A week where nobody scored has no GOAT. A week with a
     * weekly GOAT bonus ([GOAT_BONUS_CHORE_ID]) goes to whoever got the bonus.
     */
    fun goatWeeks(playerIds: List<String>, logs: List<ChoreLog>, dares: List<Dare>, today: LocalDate, zone: ZoneId): List<GoatWeek> {
        val thisWeek = Engine.weekStart(today).toString()
        val ids = playerIds.toSet()
        val scores = HashMap<String, HashMap<String, Int>>()
        for (p in ids) for ((week, pts) in weeklyPoints(p, logs, dares, today, zone)) scores.getOrPut(week) { HashMap() }[p] = pts
        val bonusWinners = HashMap<String, MutableSet<String>>()
        for (l in logs) {
            if (l.choreId != GOAT_BONUS_CHORE_ID || l.status != Status.APPROVED || l.playerId !in ids) continue
            bonusWinners.getOrPut(Engine.weekStart(Engine.dayOf(l.timestamp, zone)).toString()) { HashSet() } += l.playerId
        }
        val out = ArrayList<GoatWeek>()
        for (week in (scores.keys + bonusWinners.keys).toSortedSet()) {
            if (week >= thisWeek) continue
            val byPlayer = scores[week] ?: emptyMap<String, Int>()
            val bonus = bonusWinners[week]
            if (bonus != null) {
                val winners = bonus.sorted()
                out += GoatWeek(week, winners, winners.maxOf { byPlayer[it] ?: 0 }, true)
                continue
            }
            val top = byPlayer.values.maxOrNull() ?: 0
            if (top <= 0) continue
            out += GoatWeek(week, byPlayer.filterValues { it == top }.keys.sorted(), top, false)
        }
        return out
    }

    /** How many weeks this player was GOAT. */
    fun goatWins(playerId: String, weeks: List<GoatWeek>): Int = weeks.count { playerId in it.winners }

    /** Who's out in front this week so far (all of them on a tie); empty while nobody has points. */
    fun leaders(playerIds: List<String>, logs: List<ChoreLog>, dares: List<Dare>, today: LocalDate, zone: ZoneId): List<String> {
        val pts = playerIds.distinct().associateWith { Engine.weekPoints(it, logs, dares, today, zone) }
        val top = pts.values.maxOrNull() ?: 0
        return if (top <= 0) emptyList() else pts.filterValues { it == top }.keys.sorted()
    }

    // ─── Badges ─────────────────────────────────────────────────────────────

    val badges: List<Badge> = listOf(
        Badge("first-steps", "👣", "First Steps", "Do your first chore", Badge.Measure.CHORES, 1),
        Badge("getting-started", "🌱", "Getting Started", "Do 10 chores", Badge.Measure.CHORES, 10),
        Badge("chore-champion", "🏅", "Chore Champion", "Do 50 chores", Badge.Measure.CHORES, 50),
        Badge("hundred-club", "💯", "Hundred Club", "Do 100 chores", Badge.Measure.CHORES, 100),
        Badge("chore-master", "🧹", "Chore Master", "Do 250 chores", Badge.Measure.CHORES, 250),
        Badge("chore-legend", "👑", "Chore Legend", "Do 500 chores", Badge.Measure.CHORES, 500),
        Badge("point-starter", "⭐", "Point Starter", "Earn 40 points", Badge.Measure.POINTS, 40),
        Badge("point-collector", "🌟", "Point Collector", "Earn 200 points", Badge.Measure.POINTS, 200),
        Badge("point-master", "💎", "Point Master", "Earn 400 points", Badge.Measure.POINTS, 400),
        Badge("point-legend", "🏆", "Point Legend", "Earn 1,000 points", Badge.Measure.POINTS, 1000),
        Badge("first-goat", "🐐", "First GOAT", "Be GOAT of the week", Badge.Measure.GOAT_WINS, 1),
        Badge("goat-dynasty", "🏰", "GOAT Dynasty", "Be GOAT of the week 3 times", Badge.Measure.GOAT_WINS, 3),
        Badge("goat-domination", "🔥", "GOAT Domination", "Be GOAT of the week 5 times", Badge.Measure.GOAT_WINS, 5),
        Badge("high-roller", "🎲", "High Roller", "Earn 200 points in one week", Badge.Measure.BEST_WEEK, 200),
        Badge("daily-dedication", "📅", "Daily Dedication", "Do chores 3 days in a row", Badge.Measure.LONGEST_STREAK, 3),
        Badge("weekly-warrior", "⚔️", "Weekly Warrior", "Do chores 7 days in a row", Badge.Measure.LONGEST_STREAK, 7),
        Badge("unstoppable", "🚀", "Unstoppable", "Do chores 14 days in a row", Badge.Measure.LONGEST_STREAK, 14),
        Badge("legendary", "🌈", "Legendary", "Do chores 30 days in a row", Badge.Measure.LONGEST_STREAK, 30),
        Badge("early-bird", "🐦", "Early Bird", "Do 5 chores before noon", Badge.Measure.EARLY_BIRD, 5),
        Badge("night-owl", "🦉", "Night Owl", "Do 5 chores after 6 pm", Badge.Measure.NIGHT_OWL, 5),
        Badge("speed-demon", "⚡", "Speed Demon", "Do 5 chores in one day", Badge.Measure.MOST_IN_A_DAY, 5),
        Badge("overachiever", "📈", "Overachiever", "Beat your best week 3 times", Badge.Measure.PERSONAL_BESTS, 3),
    )

    /**
     * What badges are measured on. [xp] is their lifetime points (chore xp plus dare points), and
     * [weeks] the family's GOAT weeks ([goatWeeks]).
     */
    fun stats(playerId: String, xp: Int, weeks: List<GoatWeek>, logs: List<ChoreLog>, dares: List<Dare>, today: LocalDate, zone: ZoneId): RewardStats {
        val done = Engine.approvedOncePerDay(playerId, logs, zone).filter { it.second.choreId != GOAT_BONUS_CHORE_ID }
        val perDay = HashMap<LocalDate, Int>()
        var early = 0
        var night = 0
        for ((day, log) in done) {
            perDay[day] = (perDay[day] ?: 0) + 1
            val hour = Instant.ofEpochMilli(log.timestamp).atZone(zone).hour
            if (hour < 12) early++
            if (hour >= 18) night++
        }
        var longest = 0
        var run = 0
        var prev: LocalDate? = null
        for (day in perDay.keys.sorted()) {
            run = if (prev != null && prev.plusDays(1) == day) run + 1 else 1
            longest = maxOf(longest, run)
            prev = day
        }
        val byWeek = weeklyPoints(playerId, logs, dares, today, zone)
        var best = 0
        var bests = 0
        for (week in byWeek.keys.sorted()) {
            val pts = byWeek.getValue(week)
            if (pts > best) { if (best > 0) bests++; best = pts }
        }
        return RewardStats(
            chores = done.size, points = xp, goatWins = goatWins(playerId, weeks), bestWeek = best, longestStreak = longest,
            earlyBird = early, nightOwl = night, mostInADay = perDay.values.maxOrNull() ?: 0, personalBests = bests,
        )
    }

    /** Every badge, in order, with how far this player has got. */
    fun badgeStatus(stats: RewardStats): List<BadgeStatus> = badges.map { BadgeStatus(it, minOf(stats.value(it.measure), it.target)) }
}
