package com.doyourwork.app.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.R
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player
import com.doyourwork.app.sync.LocalEntry

/**
 * Make today's secret dares: guess which chores someone else will do. Optional, up to three a day.
 * Only your own dares show here; everyone's are revealed on the feed after midnight. In the app's
 * own theme and appearance, like every other page: a header card in the main colour (like a
 * profile's), then who you're daring and what. As on iOS (`DaresView`).
 */
@Composable
fun DaresScreen(
    vm: AppViewModel,
    players: List<Player>,
    logs: List<ChoreLog>,
    shared: Map<String, LocalEntry>,
    me: String,
    onBack: (() -> Unit)?,
    /** Who's picked to start with: the person whose profile "Dare" was tapped on. */
    initialTarget: String? = null,
) {
    val fb = LocalFeedback.current
    val today = vm.today().toString()
    val others = players.filter { it.id != me }
    val mine = vm.dares(shared).filter { it.from == me && it.day == today }
    var targetId by rememberSaveable(initialTarget) { mutableStateOf(initialTarget?.takeIf { id -> others.any { it.id == id } } ?: others.firstOrNull()?.id) }
    val target = others.firstOrNull { it.id == targetId } ?: others.firstOrNull()
    var note by rememberSaveable { mutableStateOf<String?>(null) }
    val byId = players.associateBy { it.id }
    val characters = remember(players) { vm.characters(players) }
    val left = Engine.MAX_DARES_PER_DAY - mine.size

    Column(Modifier.fillMaxSize().statusBarsPadding().padding(horizontal = LocalColumnInset.current)) {
        DaresHeader(left, onBack)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Gap).padding(bottom = Gap),
            verticalArrangement = Arrangement.spacedBy(Gap)) {
            // A refusal sits right under the header, where it's seen whatever was tapped. A locked
            // target already has its own warning below; don't say it twice.
            val locked = target != null && vm.submittedToday(target.id, logs)
            note?.takeIf { !locked }?.let { Text(it, color = Bad, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(horizontal = 4.dp).padding(top = 4.dp)) }
            Text("Guess what someone will do today. If they do it and it's approved, you get ${Engine.DARE_GUESSER_POINTS} points " +
                "and they get ${Engine.DARE_DOER_POINTS}. Nobody sees the dares until tomorrow.",
                color = Done, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(horizontal = 4.dp).padding(top = 4.dp))

            if (target == null) {
                Text("Once there's someone else playing, you can dare them.", color = Done, modifier = Modifier.padding(horizontal = 4.dp, vertical = 12.dp))
            } else {
                RoundCard {
                    Text("Who are you daring?", color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium,
                        modifier = Modifier.padding(bottom = 10.dp))
                    // Everyone else as small avatar tiles, scrolling sideways when there are many.
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (p in others) {
                            val on = p.id == target.id
                            Column(
                                Modifier.width(84.dp).clip(TileShape)
                                    .then(if (on) Modifier.background(SurfaceDark, TileShape).border(3.dp, Themes.current.main, TileShape) else Modifier)
                                    .clickable(onClickLabel = "dare ${p.shownName}") { fb.tap(); targetId = p.id; note = null }
                                    .semantics(mergeDescendants = true) { contentDescription = p.shownName; selected = on; role = Role.Button }
                                    .padding(6.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                BorderedAvatar(p, characters[p.id], Modifier.fillMaxWidth())
                                FitText(p.shownName, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Bold, color = Ink)
                            }
                        }
                    }
                    if (locked) Text("${target.shownName} already sent today's card, so it's too late to dare them.",
                        color = Warn, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 10.dp))
                }

                Text("Pick a chore for ${target.shownName}", color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(horizontal = 4.dp).padding(top = 4.dp))
                // The same list the target sees, most overdue first: the likeliest chores are on top.
                val pool = vm.pickable(target.id, logs)
                TileGrid(pool, 2, gap = 8.dp) { c, m ->
                    val on = mine.any { it.target == target.id && it.choreId == c.id }
                    ChoreTile(c.name, c.currentMinutes, c.escalLevel, checked = on, modifier = m, picking = true, onToggle = {
                        val why = vm.toggleDare(target, c.id)
                        note = why
                        if (why != null) fb.error() else if (on) fb.tick(false) else fb.dare()
                    })
                }
            }

            if (mine.isNotEmpty()) RoundCard {
                Text("Your dares today", color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(bottom = 6.dp))
                for (d in mine) Row(Modifier.fillMaxWidth().padding(vertical = 4.dp).semantics(mergeDescendants = true) {},
                    verticalAlignment = Alignment.CenterVertically) {
                    AvatarCircle(byId[d.target], characters[d.target], 28.dp)
                    Text("${vm.choreName(d.choreId)} · ${byId[d.target]?.shownName ?: d.target}", color = Ink, style = MaterialTheme.typography.bodyMedium,
                        maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = 10.dp))
                }
                Text("Secret until tomorrow.", color = Done, style = MaterialTheme.typography.labelMedium, modifier = Modifier.padding(top = 6.dp))
            }
        }
    }
}

/** The card at the top, in the theme's main colour like a profile's: back, a bolt, "Dares" and how many are left today. */
@Composable
private fun DaresHeader(left: Int, onBack: (() -> Unit)?) {
    val fb = LocalFeedback.current
    val heat = Palette.HEAT
    val ink = heat.ink
    Row(Modifier.padding(horizontal = Gap).padding(top = 4.dp, bottom = 4.dp).fillMaxWidth().clip(CardShape).background(heat.stops[0])
        .padding(horizontal = 12.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        if (onBack != null) Box(Modifier.size(36.dp, 44.dp).clip(CircleShape).clickable(onClickLabel = "Back") { fb.tap(); onBack() }
            .semantics { contentDescription = "Back" }.testTag("back"), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_back), contentDescription = null, tint = ink, modifier = Modifier.size(20.dp))
        }
        Box(Modifier.size(40.dp).clip(CircleShape).background(ink.copy(alpha = 0.18f)), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_bolt), contentDescription = null, tint = ink, modifier = Modifier.size(19.dp))
        }
        Column(Modifier.weight(1f).padding(start = 10.dp)) {
            Text("Dares", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Black, color = ink)
            Text(if (left <= 0) "All ${Engine.MAX_DARES_PER_DAY} made today" else "$left of ${Engine.MAX_DARES_PER_DAY} left today",
                style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = ink.copy(alpha = 0.85f))
        }
    }
}
