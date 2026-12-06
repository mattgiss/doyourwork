package com.doyourwork.app.engine

import com.doyourwork.app.model.Chore
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Dare
import com.doyourwork.app.model.EnrichedChore
import com.doyourwork.app.model.Rank
import com.doyourwork.app.model.Status
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.floor
import kotlin.math.roundToInt

/**
 * The game rules, ported one-to-one from the web app's `index.html`
 * (CARD ENGINE, XP / RANK / STREAK, DAILY MINUTES LOG). Pure functions:
 * pass `now` and `zone` so tests are deterministic.
 */
object Engine {
    const val DAILY_MINUTES = 25
    /** 20+ minutes picked counts as a full day. */
    const val FULL_DAY_MINUTES = DAILY_MINUTES - 5
    const val LOG_DAYS = 30
    const val NEVER = 999
    private const val DAY_MS = 86_400_000L

    // ─── Card engine ────────────────────────────────────────────────────────

    /** Whole days since this player's most recent approved log of this chore; [NEVER] if never. */
    fun neglectDays(choreId: String, playerId: String, logs: List<ChoreLog>, now: Long): Int {
        val last = logs.filter { it.playerId == playerId && it.choreId == choreId && it.status == Status.APPROVED }
            .maxOfOrNull { it.timestamp } ?: return NEVER
        return floor((now - last).toDouble() / DAY_MS).toInt()
    }

    fun enrich(chore: Chore, days: Int): EnrichedChore {
        var tier = 0
        for (i in chore.tierDays.indices.reversed()) if (days >= chore.tierDays[i]) { tier = i; break }
        return EnrichedChore(chore, days, chore.tiers[tier], tier)
    }

    /**
     * The picker list: most neglected first, then shortest first.
     *
     * [knownSince] is when this player first had each chore (epoch millis) — when it was added to
     * the list or when they joined, whichever is later. A chore can't be neglected for longer than
     * that, so a new family, chore or player doesn't start with everything long overdue. Chores
     * without an entry are treated as they always were. Same rule as iOS.
     */
    fun pickableChores(pool: List<Chore>, playerId: String, logs: List<ChoreLog>, now: Long,
                       knownSince: Map<String, Long> = emptyMap()): List<EnrichedChore> =
        pool.map { c ->
            var days = neglectDays(c.id, playerId, logs, now)
            knownSince[c.id]?.let { since -> days = minOf(days, maxOf(0, floor((now - since).toDouble() / DAY_MS).toInt())) }
            enrich(c, days)
        }
            .sortedWith(compareByDescending<EnrichedChore> { it.neglectDays }.thenBy { it.currentMinutes })

    /**
     * Top a selection up to [cap] minutes: chores in [due] first, then same category as something
     * already picked, then most neglected, then longest. Returns picked ids followed by the added ones.
     */
    fun suggestFill(pickedIds: List<String>, pool: List<EnrichedChore>, cap: Int = DAILY_MINUTES, due: Set<String> = emptySet()): List<String> {
        val result = pickedIds.toMutableList()
        val picked = pool.filter { it.id in pickedIds }
        val cats = picked.map { it.cat }.toSet()
        var total = picked.sumOf { it.currentMinutes }
        val candidates = pool.filter { it.id !in pickedIds }.sortedWith(
            compareByDescending<EnrichedChore> { if (it.id in due) 1 else 0 }
                .thenByDescending { if (it.cat in cats) 1 else 0 }
                .thenByDescending { it.neglectDays }
                .thenByDescending { it.currentMinutes }
        )
        for (c in candidates) {
            if (total + c.currentMinutes <= cap) { result += c.id; total += c.currentMinutes }
        }
        return result
    }

    /**
     * Whether the picker's lock-in button is active. Normal card: at least one chore and either
     * 20+ minutes or nothing else fits. Bonus round: any selection.
     */
    fun cardReady(chosen: List<EnrichedChore>, pool: List<EnrichedChore>, bonus: Boolean): Boolean {
        if (chosen.isEmpty()) return false
        if (bonus) return true
        val total = chosen.sumOf { it.currentMinutes }
        val remaining = DAILY_MINUTES - total
        val ids = chosen.map { it.id }.toSet()
        val minUnpicked = pool.filter { it.id !in ids }.minOfOrNull { it.currentMinutes } ?: Int.MAX_VALUE
        val canAddMore = minUnpicked <= remaining
        return total >= FULL_DAY_MINUTES || !canAddMore
    }

    // ─── Schedules ──────────────────────────────────────────────────────────

    /**
     * Whether a chore with a schedule is due on [day]: one of its weekdays, or its `everyDays` have
     * gone by since anyone in the family last did it (never done counts as due). Not due once
     * someone has done it that day (a turned-down try doesn't count). A chore without a schedule is
     * never due: it's picked the way it always was. Same rule as iOS.
     */
    fun isDue(chore: Chore, day: LocalDate, logs: List<ChoreLog>, zone: ZoneId): Boolean {
        val done = logs.asSequence().filter { it.choreId == chore.id && it.status != Status.REJECTED }
            .map { dayOf(it.timestamp, zone) }.filter { !it.isAfter(day) }.maxOrNull()
        if (done == day) return false
        val days = chore.weekdays.orEmpty()
        // java.time counts Monday 1 to Sunday 7; the schedule counts Sunday 1 to Saturday 7.
        if (days.isNotEmpty()) return day.dayOfWeek.value % 7 + 1 in days
        val every = chore.everyDays ?: return false
        if (every <= 0) return false
        return done == null || !day.isBefore(done.plusDays(every.toLong()))
    }

    /** The ids of the chores due on [day]. */
    fun dueIds(pool: List<Chore>, day: LocalDate, logs: List<ChoreLog>, zone: ZoneId): Set<String> =
        pool.filter { isDue(it, day, logs, zone) }.map { it.id }.toSet()

    /** The chores that come due tomorrow, for a look ahead: ones already due today are left out. */
    fun dueTomorrow(pool: List<Chore>, logs: List<ChoreLog>, now: Long, zone: ZoneId): List<Chore> {
        val today = dayOf(now, zone)
        val dueToday = dueIds(pool, today, logs, zone)
        return pool.filter { it.id !in dueToday && isDue(it, today.plusDays(1), logs, zone) }
    }

    /** The picker list with the chores due today moved to the top, each part keeping its order. */
    fun dueFirst(pool: List<EnrichedChore>, due: Set<String>): List<EnrichedChore> =
        pool.filter { it.id in due } + pool.filter { it.id !in due }

    private val dayNames = listOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")

    /** How a schedule reads: "Every Wednesday", "Mondays and Thursdays", "Every 3 days". Null for none. */
    fun scheduleText(chore: Chore): String? {
        val days = chore.weekdays.orEmpty().filter { it in 1..7 }.distinct().sorted()
        if (days.isNotEmpty()) {
            if (days.size == 7) return "Every day"
            if (days.size == 1) return "Every ${dayNames[days[0] - 1]}"
            val plural = days.map { dayNames[it - 1] + "s" }
            return plural.dropLast(1).joinToString(", ") + " and " + plural.last()
        }
        val every = chore.everyDays?.takeIf { it > 0 } ?: return null
        return when (every) { 1 -> "Every day"; 7 -> "Every week"; else -> "Every $every days" }
    }

    // ─── Chore of the day ───────────────────────────────────────────────────

    /** How many of the longest-left chores the chore of the day is drawn from. */
    const val CHORE_OF_DAY_SHORTLIST = 3

    /**
     * The chore of the day on [day]: worth double points to whoever does it. Every phone in the
     * family works out the same one from the same logs, with no sync of its own, and it can't
     * change during the day, because only logs from before that day count (turned-down ones don't).
     *
     * The chores due at the start of the day (by [isDue]), or every chore if none are, ranked by
     * whole days since anyone in the family last did it (never done is [NEVER]), most first, ties
     * by id. Of the top [CHORE_OF_DAY_SHORTLIST], the one at `fnv1a(day) % count`. Null for no
     * chores. Same rule as iOS.
     */
    fun choreOfTheDay(pool: List<Chore>, day: LocalDate, logs: List<ChoreLog>, zone: ZoneId): String? {
        val start = day.atStartOfDay(zone).toInstant().toEpochMilli()
        val before = logs.filter { it.timestamp < start && it.status != Status.REJECTED }
        val due = pool.filter { isDue(it, day, before, zone) }
        val candidates = due.ifEmpty { pool }
        if (candidates.isEmpty()) return null
        val last = HashMap<String, Long>()
        for (l in before) if (l.timestamp > (last[l.choreId] ?: Long.MIN_VALUE)) last[l.choreId] = l.timestamp
        fun daysSince(id: String): Int = last[id]?.let { floor((start - it).toDouble() / DAY_MS).toInt() } ?: NEVER
        val top = candidates.map { it.id to daysSince(it.id) }
            .sortedWith(compareByDescending<Pair<String, Int>> { it.second }.thenBy { it.first })
            .take(CHORE_OF_DAY_SHORTLIST)
        return top[(fnv1a(day.toString()) % top.size).toInt()].first
    }

    /** The picker list with the chore of the day (if it's there) moved to the very top. */
    fun choreOfDayFirst(pool: List<EnrichedChore>, choreOfDay: String?): List<EnrichedChore> =
        if (choreOfDay == null) pool else pool.filter { it.id == choreOfDay } + pool.filter { it.id != choreOfDay }

    /** Points a log of [chore] earns: double for the chore of the day. */
    fun logPoints(chore: Chore, choreOfDay: Boolean): Int = if (choreOfDay) chore.pts * 2 else chore.pts

    // ─── XP / rank / streak ─────────────────────────────────────────────────

    fun momentumMult(streak: Int): Double = 1 + minOf(streak, 10) * 0.1

    fun xpToNext(level: Int): Int = 60 + (level - 1) * 20

    fun toVersion(level: Int): String = "v${(level - 1) / 10 + 1}.${(level - 1) % 10}"

    fun dayOf(timestamp: Long, zone: ZoneId): LocalDate = Instant.ofEpochMilli(timestamp).atZone(zone).toLocalDate()

    /**
     * Approved logs for a player, one per chore per local day. A chore can only be done once a day,
     * so extra rows are sync duplicates and must not double-count XP or minutes.
     */
    fun approvedOncePerDay(playerId: String, logs: List<ChoreLog>, zone: ZoneId): List<Pair<LocalDate, ChoreLog>> {
        val seen = HashSet<Pair<LocalDate, String>>()
        val out = ArrayList<Pair<LocalDate, ChoreLog>>()
        // The web app sorts logs newest first before this; keep the same "first seen wins".
        for (l in logs.sortedByDescending { it.timestamp }) {
            if (l.playerId != playerId || l.status != Status.APPROVED) continue
            val day = dayOf(l.timestamp, zone)
            if (seen.add(day to l.choreId)) out += day to l
        }
        return out
    }

    /** Lifetime XP: approved points per day, each day scaled by its running-streak multiplier. Only grows. */
    fun xp(playerId: String, logs: List<ChoreLog>, zone: ZoneId): Int {
        val byDay = sortedMapOf<LocalDate, Int>()
        for ((day, log) in approvedOncePerDay(playerId, logs, zone)) byDay[day] = (byDay[day] ?: 0) + log.points
        var xp = 0
        var run = 0
        var prev: LocalDate? = null
        for ((day, pts) in byDay) {
            run = if (prev != null && prev.plusDays(1) == day) run + 1 else 1
            xp += (pts * momentumMult(run - 1)).roundHalfUp()
            prev = day
        }
        return xp
    }

    fun rank(xp: Int): Rank {
        var level = 1
        var into = xp
        while (into >= xpToNext(level)) { into -= xpToNext(level); level++ }
        val need = xpToNext(level)
        return Rank(level, toVersion(level), toVersion(level + 1), into, need, (into.toDouble() / need * 100).roundHalfUp())
    }

    /**
     * Consecutive days with at least one approved log. A streak runs until midnight: if today has
     * nothing yet, it counts back from yesterday, so it only breaks after a whole empty day.
     */
    fun streak(playerId: String, logs: List<ChoreLog>, now: Long, zone: ZoneId): Int {
        val days = logs.filter { it.playerId == playerId && it.status == Status.APPROVED }
            .map { dayOf(it.timestamp, zone) }.toSet()
        var d = dayOf(now, zone)
        if (d !in days) d = d.minusDays(1)
        var n = 0
        while (n < 365 && d in days) { n++; d = d.minusDays(1) }
        return n
    }

    // ─── Dares ──────────────────────────────────────────────────────────────

    const val MAX_DARES_PER_DAY = 3
    /** What the guesser earns for a dare that lands. */
    const val DARE_GUESSER_POINTS = 10
    /** What the doer earns per person who dared the chore they did. */
    const val DARE_DOER_POINTS = 5

    /** A dare lands when its target has an approved log of that chore on that day. */
    fun dareLanded(d: Dare, logs: List<ChoreLog>, zone: ZoneId): Boolean = logs.any {
        it.playerId == d.target && it.choreId == d.choreId && it.status == Status.APPROVED && dayOf(it.timestamp, zone).toString() == d.day
    }

    /** Dares settle at midnight: only days before [today] are revealed and scored. */
    fun settled(d: Dare, today: LocalDate): Boolean = d.day < today.toString()

    /** Points a player earned from one dare, as guesser and/or doer. 0 unless it landed. */
    fun darePoints(playerId: String, d: Dare, logs: List<ChoreLog>, zone: ZoneId): Int =
        if (!dareLanded(d, logs, zone)) 0
        else (if (d.from == playerId) DARE_GUESSER_POINTS else 0) + (if (d.target == playerId) DARE_DOER_POINTS else 0)

    /** Lifetime XP from settled dares. Flat points on top of chore XP (no streak multiplier). */
    fun dareXp(playerId: String, dares: List<Dare>, logs: List<ChoreLog>, today: LocalDate, zone: ZoneId): Int =
        dares.filter { settled(it, today) && (it.from == playerId || it.target == playerId) }.sumOf { darePoints(playerId, it, logs, zone) }

    /**
     * Why [from] can't add this dare, or null if they can. [mineToday] is every dare [from] has
     * made today; [targetSubmitted] is whether the target already submitted today.
     */
    fun dareBlocked(from: String, target: String, mineToday: List<Dare>, targetSubmitted: Boolean): String? = when {
        from == target -> "You can't dare yourself."
        targetSubmitted -> "Locked. They already sent today's card in."
        mineToday.size >= MAX_DARES_PER_DAY -> "That's all $MAX_DARES_PER_DAY dares for today."
        else -> null
    }

    /** Monday of the week containing [today]. */
    fun weekStart(today: LocalDate): LocalDate = today.minusDays((today.dayOfWeek.value - 1).toLong())

    /** This week's leaderboard score: approved chore points since Monday plus settled dare points. */
    fun weekPoints(playerId: String, logs: List<ChoreLog>, dares: List<Dare>, today: LocalDate, zone: ZoneId): Int {
        val start = weekStart(today)
        val chores = approvedOncePerDay(playerId, logs, zone).filter { it.first >= start }.sumOf { it.second.points }
        val fromDares = dares.filter { settled(it, today) && it.day >= start.toString() }.sumOf { darePoints(playerId, it, logs, zone) }
        return chores + fromDares
    }

    // ─── Daily minutes log ──────────────────────────────────────────────────

    /** Minutes a log contributed: its recorded minutes, else the chore's base tier, else its points. */
    fun choreMinutes(log: ChoreLog, pool: Map<String, Chore>): Int =
        log.minutes ?: pool[log.choreId]?.tiers?.firstOrNull() ?: log.points

    fun minutesByDay(playerId: String, logs: List<ChoreLog>, pool: Map<String, Chore>, zone: ZoneId): Map<LocalDate, Int> {
        val byDay = HashMap<LocalDate, Int>()
        for ((day, log) in approvedOncePerDay(playerId, logs, zone)) byDay[day] = (byDay[day] ?: 0) + choreMinutes(log, pool)
        return byDay
    }

    /** The last [LOG_DAYS] local days, oldest first, today last. */
    fun recentDays(now: Long, zone: ZoneId): List<LocalDate> {
        val today = dayOf(now, zone)
        return (LOG_DAYS - 1 downTo 0).map { today.minusDays(it.toLong()) }
    }

    /** Opacity of a daily-log cell: 0 for none, faded for partial, 1 for a full 25-minute day. */
    fun cellAlpha(mins: Int): Float = when {
        mins <= 0 -> 0f
        mins >= DAILY_MINUTES -> 1f
        else -> 0.30f + (mins.toFloat() / DAILY_MINUTES) * 0.70f
    }

    // ─── Admin gate ─────────────────────────────────────────────────────────

    const val ADMIN_CODE_HASH = 3856382990L

    /** 32-bit FNV-1a over UTF-16 code units, matching the web app's `hashCode`. */
    fun fnv1a(s: String): Long {
        var h = 2166136261L
        for (ch in s) {
            h = h xor ch.code.toLong()
            h = (h * 16777619L) and 0xFFFFFFFFL
        }
        return h
    }

    /** JavaScript's Math.round: halves round up (towards +infinity). */
    private fun Double.roundHalfUp(): Int = floor(this + 0.5).toInt()

    // ─── Today ──────────────────────────────────────────────────────────────

    /**
     * Where each chore stands in one player's logs from today. An approval always wins. Otherwise
     * the newest log decides, so a chore redone after a rejection is awaiting again; when two rows
     * carry the same time (a sync duplicate), a verdict beats "pending".
     */
    fun statusToday(todays: List<ChoreLog>): Map<String, String> {
        val newest = HashMap<String, ChoreLog>()
        val approved = HashSet<String>()
        for (l in todays) {
            if (l.status == Status.APPROVED) approved += l.choreId
            val current = newest[l.choreId]
            if (current == null || l.timestamp > current.timestamp ||
                (l.timestamp == current.timestamp && current.status == Status.PENDING)) newest[l.choreId] = l
        }
        return newest.mapValues { (id, l) -> if (id in approved) Status.APPROVED else l.status }
    }

    /** Chores that are used up for today: awaiting a parent or approved. A rejected chore can be done again. */
    fun standingToday(status: Map<String, String>): Set<String> = status.filterValues { it != Status.REJECTED }.keys

    /**
     * Chores someone else has in today, as chore id → their name. One chore, one person, per day.
     * [todays] is everyone's logs from today.
     */
    fun takenByOthersToday(playerId: String, todays: List<ChoreLog>): Map<String, String> {
        val taken = LinkedHashMap<String, String>()
        for ((_, logs) in todays.filter { it.playerId != playerId }.groupBy { it.playerId }.toSortedMap()) {
            val name = logs.first().playerName
            for (chore in standingToday(statusToday(logs))) taken.putIfAbsent(chore, name)
        }
        return taken
    }
}
