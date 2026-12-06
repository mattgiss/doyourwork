package com.doyourwork.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import com.doyourwork.app.R
import com.doyourwork.app.engine.Phrase
import com.doyourwork.app.engine.PlayerCharacter
import com.doyourwork.app.model.Card
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Dare
import com.doyourwork.app.model.Player
import com.doyourwork.app.model.Status
import com.doyourwork.app.sync.LocalEntry
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale

/** The most the feed lists. */
const val FEED_MAX = 100
/** How many days back the feed goes, today included. */
const val FEED_DAYS = 7

/** What everyone's done over the last [FEED_DAYS] days, newest first, at most [FEED_MAX]. */
fun feedLogs(logs: List<ChoreLog>, today: LocalDate, zone: java.time.ZoneId): List<ChoreLog> {
    val from = today.minusDays((FEED_DAYS - 1).toLong())
    return logs.filter { !Engine.dayOf(it.timestamp, zone).isBefore(from) }.sortedByDescending { it.timestamp }.take(FEED_MAX)
}

/** "Today", "Yesterday", or the weekday's name. */
fun feedDay(day: LocalDate, today: LocalDate): String = when (day) {
    today -> "Today"
    today.minusDays(1) -> "Yesterday"
    else -> day.dayOfWeek.getDisplayName(TextStyle.FULL, Locale.getDefault())
}

/** A chore's status as the feed says it. */
fun feedStatus(status: String): String = when (status) {
    Status.APPROVED -> "approved"
    Status.REJECTED -> "turned down"
    else -> "waiting"
}

/**
 * The dares the feed shows, for days in the feed: an earlier day's are revealed, so everyone's
 * show; today's are still secret, so only [me]'s own show. None when [me] isn't known.
 */
fun feedDares(dares: List<Dare>, me: String?, today: LocalDate): List<Dare> {
    if (me == null) return emptyList()
    val from = today.minusDays((FEED_DAYS - 1).toLong()).toString()
    val now = today.toString()
    return dares.filter { it.day in from..now && (it.day < now || it.from == me) }
}

/** Under a dare in the feed: how it went (an earlier day's) or that it's still secret (today's). */
fun feedDareResult(d: Dare, landed: Boolean, today: LocalDate, names: Map<String, String>): String = when {
    d.day >= today.toString() -> "secret until tomorrow"
    landed -> "landed · +${Engine.DARE_GUESSER_POINTS} for ${names[d.from] ?: d.from}, +${Engine.DARE_DOER_POINTS} for ${names[d.target] ?: d.target}"
    else -> "missed"
}

/** One chore someone is doing today: on their locked-in card, not sent yet. */
data class FeedDoing(val playerId: String, val choreId: String, val checked: Boolean)

/**
 * What people are doing today: every chore on a locked-in card for [today] that hasn't been sent,
 * in family order. Cards are kept on the phone they're made on, so these are this phone's people.
 */
fun feedDoing(playerIds: List<String>, cards: Map<String, Card>, today: LocalDate): List<FeedDoing> = playerIds.flatMap { id ->
    val card = cards["$id|$today"]?.takeIf { !it.submitted } ?: return@flatMap emptyList()
    card.choreIds.mapIndexed { i, c -> FeedDoing(id, c, card.checked.getOrElse(i) { false }) }
}

/**
 * The feed page: what everyone has done
 * this week, grouped by day: each day's dares, then (today) what people are doing, then the chores
 * sent. Everything reads as a sentence, the name in bold. A chore that's waiting has "Yes" and "No".
 */
@Composable
fun FeedPage(
    vm: AppViewModel,
    players: List<Player>,
    logs: List<ChoreLog>,
    shared: Map<String, LocalEntry>,
    me: String?,
    modifier: Modifier = Modifier,
) {
    val fb = LocalFeedback.current
    val linked by vm.relayLinked.collectAsState()
    val family by vm.store.family.collectAsState()
    val cards by vm.store.cards.collectAsState()
    val zone = vm.zone
    val today = vm.today()
    val names = family.members.associate { it.id to it.shownName }
    val byId = family.members.associateBy { it.id }
    val characters = vm.characters(players)
    // Dares only exist between linked phones, and need to know whose phone this is.
    val canDare = linked && me != null && me in names
    val dares = if (canDare) vm.dares(shared) else emptyList()
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Gap).padding(bottom = LocalPageBottom.current), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        // The first time the feed shows yesterday's dares and they earned me points, a cheer.
        val yesterday = today.minusDays(1).toString()
        val myPoints = me?.let { id -> dares.filter { it.day == yesterday }.sumOf { Engine.darePoints(id, it, logs, zone) } } ?: 0
        if (myPoints > 0) LaunchedEffect(yesterday) { if (vm.firstReveal(yesterday)) fb.dareLanded() }

        val items = feedLogs(logs.filter { it.playerId in byId }, today, zone)
        val shownDares = feedDares(dares, me, today).filter { it.from in byId && it.target in byId }
        val doing = feedDoing(players.map { it.id }.filter { it in byId }, cards, today)
        if (items.isEmpty() && shownDares.isEmpty() && doing.isEmpty()) {
            Text("Nothing done yet this week. Chores show up here as they're sent in.", color = Done, modifier = Modifier.padding(8.dp))
        } else {
            val time = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
            val choresByDay = items.groupBy { Engine.dayOf(it.timestamp, zone) }
            val daresByDay = shownDares.groupBy { LocalDate.parse(it.day) }
            val days = choresByDay.keys + daresByDay.keys + (if (doing.isNotEmpty()) setOf(today) else emptySet())
            for (day in days.sortedDescending()) {
                Text(feedDay(day, today), color = Done, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleSmall,
                    modifier = Modifier.padding(top = 8.dp))
                for (d in daresByDay[day].orEmpty()) {
                    val landed = Engine.dareLanded(d, logs, zone)
                    val result = feedDareResult(d, landed, today, names)
                    FeedItem(byId[d.from], characters[d.from], buildAnnotatedString {
                        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(names.getValue(d.from).replaceFirstChar { it.uppercase() }) }
                        append(" dared ")
                        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(names.getValue(d.target)) }
                        append(" to "); append(Phrase.toDo(vm.choreName(d.choreId))); append(".")
                    }) {
                        Icon(painterResource(R.drawable.ic_bolt), contentDescription = null, tint = Themes.current.main,
                            modifier = Modifier.padding(end = 4.dp).size(12.dp))
                        Text(result, color = if (landed && d.day < today.toString()) Good else Done,
                            style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                    }
                }
                if (day == today) for (c in doing) {
                    val who = byId.getValue(c.playerId)
                    FeedItem(who, characters[c.playerId], bolded(who.shownName, Phrase.doingSentence(who.shownName, vm.choreName(c.choreId)))) {
                        Text(if (c.checked) "checked off, not sent yet" else "on today's card", color = Done,
                            style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                    }
                }
                for (l in choresByDay[day].orEmpty()) {
                    val who = byId.getValue(l.playerId)
                    FeedItem(who, characters[l.playerId], bolded(who.shownName, Phrase.sentence(who.shownName, l.choreName, day, today))) {
                        // It was the chore of the day, worth double.
                        if (l.choreOfDay) Text("\u2605 ", color = Themes.current.main, style = MaterialTheme.typography.labelMedium,
                            fontWeight = FontWeight.Bold, modifier = Modifier.semantics { contentDescription = "chore of the day" })
                        Text(Instant.ofEpochMilli(l.timestamp).atZone(zone).toLocalTime().format(time), color = Done,
                            style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                        Text("  " + feedStatus(l.status), color = when (l.status) { Status.APPROVED -> Good; Status.REJECTED -> Bad; else -> Done },
                            style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                        // The feed reaches back a week, so it's where an earlier day's waiting chores are judged.
                        if (l.status == Status.PENDING) {
                            Spacer(Modifier.weight(1f))
                            ApproveButtons(vm, listOf(l), onLit = false, Modifier.padding(top = 4.dp))
                        }
                    }
                }
            }
        }
    }
}

/** A sentence that starts with someone's name, the name in bold (as the sentence spells it, first letter up). */
private fun bolded(name: String, sentence: String): AnnotatedString = buildAnnotatedString {
    val n = name.replaceFirstChar { it.uppercase() }
    if (sentence.startsWith(n)) {
        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(n) }
        append(sentence.substring(n.length))
    } else append(sentence)
}

/** One thing in the feed, on a rounded tile: someone's small avatar, what happened, and a line under it. */
@Composable
private fun FeedItem(who: Player?, character: PlayerCharacter?, text: AnnotatedString, under: @Composable RowScope.() -> Unit) {
    Row(Modifier.fillMaxWidth().panel(TileShape).padding(horizontal = 12.dp, vertical = 10.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically) {
        AvatarCircle(who, character, 34.dp)
        Column(Modifier.weight(1f).padding(start = 12.dp)) {
            Text(text, color = Ink, style = MaterialTheme.typography.bodyMedium, maxLines = 2)
            Row(verticalAlignment = Alignment.CenterVertically, content = under)
        }
    }
}
