package com.doyourwork.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player

/**
 * Daring someone, inside their profile (opened by its "Dare"): guess which of their chores they'll
 * do today. Optional, up to three a day across everyone. Their chores as tiles, the same list they
 * see, most overdue first; tap to dare, tap again to take it back. Your dares on them are listed
 * under the tiles; everyone's are revealed on the feed after midnight. As on iOS (`DarePicker`).
 */
@Composable
fun DarePicker(vm: AppViewModel, target: Player, logs: List<ChoreLog>, hinge: Hinge?, onDone: () -> Unit) {
    val fb = LocalFeedback.current
    val shared by vm.store.state.collectAsState()
    val me by vm.store.me.collectAsState()
    val today = vm.today().toString()
    val mine = vm.dares(shared).filter { it.from == me && it.day == today }
    val onThem = mine.filter { it.target == target.id }
    val left = Engine.MAX_DARES_PER_DAY - mine.size
    val locked = vm.submittedToday(target.id, logs)
    var note by rememberSaveable(target.id) { mutableStateOf<String?>(null) }

    TwoZone(
        hinge,
        top = {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Gap), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Guess what ${target.shownName} will do today. If they do it and it's approved, you get ${Engine.DARE_GUESSER_POINTS} points " +
                    "and they get ${Engine.DARE_DOER_POINTS}. Nobody sees the dares until tomorrow.",
                    color = Done, modifier = Modifier.padding(horizontal = 4.dp).padding(top = 14.dp))
                Text(if (left <= 0) "All ${Engine.MAX_DARES_PER_DAY} dares made today" else "$left of ${Engine.MAX_DARES_PER_DAY} dares left today",
                    color = Ink, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(horizontal = 4.dp))
                // A refusal or a card already sent, where it's seen whatever was tapped.
                val warning = if (locked) "${target.shownName} already sent today's card, so it's too late to dare them." else note
                warning?.let { Text(it, color = if (locked) Warn else Bad, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.padding(horizontal = 4.dp)) }
                TileGrid(vm.pickable(target.id, logs), 2, gap = 8.dp) { c, m ->
                    val on = onThem.any { it.choreId == c.id }
                    ChoreTile(c.name, c.currentMinutes, c.escalLevel, checked = on, modifier = m, picking = true, faded = locked, onToggle = {
                        val why = vm.toggleDare(target, c.id)
                        note = why
                        if (why != null) fb.error() else if (on) fb.tick(false) else fb.dare()
                    })
                }
            }
        },
        bottom = {
            Column(Modifier.fillMaxWidth().padding(horizontal = Gap).padding(bottom = 6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (onThem.isNotEmpty()) Column(Modifier.padding(horizontal = 4.dp, vertical = 6.dp).semantics(mergeDescendants = true) {}) {
                    Text("Your dares on ${target.shownName} today", color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleSmall)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(onThem.joinToString(", ") { vm.choreName(it.choreId) } + " · secret until tomorrow", color = Done,
                            style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                }
                MainButton("Done") { fb.tap(); onDone() }
            }
        },
    )
}
