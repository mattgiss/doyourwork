package com.doyourwork.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.engine.BadgeStatus
import com.doyourwork.app.engine.Borders
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.engine.GoatWeek
import com.doyourwork.app.engine.Phrase
import com.doyourwork.app.engine.Rewards
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Someone's history, opened from the xp bar on their profile: their rank (version and title, and
 * what the next title and border need), the weeks they were GOAT, and their badges. One ladder of
 * points underneath all of it ([Rewards]). As on iOS (`HistoryView`).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HistorySheet(vm: AppViewModel, player: Player, logs: List<ChoreLog>, onDone: () -> Unit) {
    val shared by vm.store.state.collectAsState()
    val family by vm.store.family.collectAsState()
    val xp = vm.totalXp(player.id, logs, shared)
    val weeks = remember(logs, shared, family) { vm.goatWeeks(logs, shared) }
    val leaders = remember(logs, shared, family) { vm.weekLeaders(logs, shared) }
    val stats = remember(logs, shared, weeks, player.id) { vm.rewardStats(player.id, weeks, logs, shared) }
    ModalBottomSheet(onDismissRequest = onDone, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Bg, contentColor = Ink) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(Gap)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                FitText("${player.shownName}'s history", style = MaterialTheme.typography.titleLarge, color = Ink, fontWeight = FontWeight.Black,
                    modifier = Modifier.weight(1f).semantics { heading() })
                TextButton(onClick = onDone, modifier = Modifier.testTag("history-done")) { Text("Done", color = Ink, fontWeight = FontWeight.Bold) }
            }
            RoundCard { RankSection(xp) }
            RoundCard { GoatSection(player.id, weeks, leaders, vm.today()) }
            RoundCard { BadgesSection(Rewards.badgeStatus(stats)) }
        }
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(text, color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium)
}

@Composable
private fun Note(text: String) {
    Text(text, color = Done, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 3.dp))
}

/** Version and title, and how far to the next of each and to the next border. */
@Composable
private fun RankSection(xp: Int) {
    val rank = Engine.rank(xp)
    SectionTitle("Rank")
    Row(Modifier.padding(top = 6.dp).semantics(mergeDescendants = true) {}.testTag("rank-line"), verticalAlignment = Alignment.Bottom) {
        Text(rank.version, fontSize = 28.sp, fontWeight = FontWeight.Black, color = Ink)
        Text(Rewards.title(xp).name, fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Ink, modifier = Modifier.padding(start = 8.dp, bottom = 2.dp))
    }
    Box(Modifier.padding(vertical = 8.dp).fillMaxWidth().height(6.dp).clip(CircleShape).background(Ink.copy(alpha = 0.15f))) {
        Box(Modifier.fillMaxWidth(rank.pct / 100f).height(6.dp).clip(CircleShape).background(Palette.HEAT.stops[0]))
    }
    Note("${rank.into} of ${rank.need} xp to ${rank.nextVersion}. ${Phrase.count(xp, "point")} in all.")
    val title = Rewards.nextTitle(xp)
    Note(if (title == null) "Top title. Nothing left above Ultimate." else "${title.pointsToGo} more for the title ${title.title.name}.")
    val border = Borders.next(xp)
    Note(if (border == null) "Every border unlocked." else "${border.pointsToGo} more for the ${border.border.name.lowercase()} border.")
}

/** How many weeks they were GOAT, which ones, and how this week is going. */
@Composable
private fun GoatSection(playerId: String, weeks: List<GoatWeek>, leaders: List<String>, today: LocalDate) {
    val won = weeks.filter { playerId in it.winners }
    val lastWeek = Engine.weekStart(today).minusDays(7).toString()
    SectionTitle("GOAT of the week")
    Text(
        if (won.isEmpty()) "Not yet. Whoever earns the most points in a week is that week's GOAT."
        else "🐐 GOAT ${if (won.size == 1) "once" else "${won.size} times"}.",
        color = Ink, fontWeight = if (won.isEmpty()) FontWeight.Normal else FontWeight.Bold,
        modifier = Modifier.padding(top = 6.dp).testTag("goat-wins"),
    )
    if (won.lastOrNull()?.week == lastWeek) Text("Last week's GOAT!", color = Palette.HEAT.stops[0], fontWeight = FontWeight.Bold,
        style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 3.dp))
    if (playerId in leaders) Note(if (leaders.size == 1) "Out in front this week." else "Tied for the lead this week.")
    for (w in won.asReversed()) {
        Row(Modifier.padding(top = 6.dp)) {
            Text("Week of ${weekName(w.week, today)}", color = Ink, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
            Text(if (w.bonus) "weekly bonus" else Phrase.count(w.points, "point") + if (w.winners.size > 1) ", tied" else "",
                color = Done, style = MaterialTheme.typography.bodyMedium)
        }
    }
}

/** "3 Nov", or "29 Dec 2025" for another year. */
private fun weekName(key: String, today: LocalDate): String {
    val date = runCatching { LocalDate.parse(key) }.getOrNull() ?: return key
    val pattern = if (date.year == today.year) "d MMM" else "d MMM yyyy"
    return date.format(DateTimeFormatter.ofPattern(pattern, Locale.getDefault()))
}

/** Every badge: earned ones bright, the rest faded with how far along they are. */
@Composable
private fun BadgesSection(badges: List<BadgeStatus>) {
    SectionTitle("Badges")
    Text("${badges.count { it.earned }} of ${badges.size} earned.", color = Done, style = MaterialTheme.typography.bodyMedium,
        modifier = Modifier.padding(top = 3.dp, bottom = Gap).testTag("badges-earned"))
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val across = (maxWidth / 104.dp).toInt().coerceIn(3, 6)
        TileGrid(badges, across, gap = 8.dp) { b, m ->
            Column(
                m.heightIn(min = 112.dp).clip(TileShape).background(InCard)
                    .semantics(mergeDescendants = true) {
                        contentDescription = b.badge.name
                        stateDescription = if (b.earned) "earned. ${b.badge.detail}" else "${b.badge.detail}. ${b.progress} of ${b.badge.target}"
                    }
                    .testTag("badge-${b.badge.id}")
                    .alpha(if (b.earned) 1f else 0.45f).padding(vertical = 10.dp, horizontal = 4.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                // Locked badges fade a little more than their words.
                Text(b.badge.emoji, fontSize = 30.sp, modifier = if (b.earned) Modifier else Modifier.alpha(0.6f))
                Text(b.badge.name, color = Ink, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.labelMedium,
                    textAlign = TextAlign.Center, maxLines = 2)
                Text(if (b.earned) b.badge.detail else "${b.progress} of ${b.badge.target}", color = Done,
                    style = MaterialTheme.typography.labelSmall, textAlign = TextAlign.Center, maxLines = 2)
            }
        }
    }
}
