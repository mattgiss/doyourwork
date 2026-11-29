package com.doyourwork.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.Modifier
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.text.style.TextAlign
import com.doyourwork.app.engine.FamilyGrid
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player

/**
 * The family page: the people who do chores as tiles, in family order, as big as the page allows
 * (see FamilyGrid). A tile is their avatar with its border, their name, and their streak; tapping it
 * opens their profile, and it says how many of their chores wait for an admin. Last, "Add a person"
 * (through the admin gate). Below, on a linked phone, whose phone this is (or the question, until it's answered).
 */
@Composable
fun FamilyPage(
    vm: AppViewModel,
    players: List<Player>,
    logs: List<ChoreLog>,
    me: String?,
    /** Outlined: the person open beside the family on a wide screen. */
    selectedId: String?,
    onPick: (Player) -> Unit,
    modifier: Modifier = Modifier,
) {
    val fb = LocalFeedback.current
    val requireAdmin = LocalRequireAdmin.current
    var adding by remember { mutableStateOf(false) }
    if (adding) MemberEditor(vm, null, onDismiss = { adding = false })
    val linked by vm.relayLinked.collectAsState()
    val now = vm.now()
    val characters = vm.characters(players)
    val names = players.associate { it.id to it.shownName }
    BoxWithConstraints(modifier.fillMaxSize()) {
        // As big as the page allows: one person fills it, and the tiles shrink as more join
        // (FamilyGrid), leaving room below for "whose phone" on a linked phone. As on iOS.
        val bottom = LocalPageBottom.current
        // The "whose phone" card (a title and a row of names) is far taller than the line that
        // follows once it's answered; leave room for whichever shows, or on a small phone the
        // card goes under the tiles where the page doesn't scroll.
        val asking = linked && players.isNotEmpty() && (me == null || me !in names)
        val below = when { asking -> 128.dp; linked -> 32.dp; else -> 0.dp }
        // One more tile than people: "Add a person" goes at the end.
        val layout = FamilyGrid.layout(players.size + 1, (maxWidth - Gap * 2).value.toDouble(),
            (maxHeight - Gap * 2 - bottom - below).value.toDouble())
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState(), enabled = layout.scrolls)
            .padding(horizontal = Gap).padding(top = Gap, bottom = Gap + bottom), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (players.isEmpty()) Text("Nobody's here yet. Add someone to get started.", color = Done)
            val gap = FamilyGrid.GAP.toFloat().dp
            val waiting = waitingByPlayer(logs, vm.today(), vm.zone)
            Column(verticalArrangement = Arrangement.spacedBy(gap)) {
                for (row in (players.map { it as Player? } + null).chunked(layout.columns)) Row(horizontalArrangement = Arrangement.spacedBy(gap)) {
                    for (p in row) {
                        if (p == null) AddPersonTile(layout, Modifier.testTag("add-person")) { fb.tap(); requireAdmin { adding = true } }
                        else FamilyTile(p, characters[p.id], Engine.streak(p.id, logs, now, vm.zone), selected = p.id == selectedId,
                            layout = layout, waiting = waiting[p.id] ?: 0) { fb.tap(); onPick(p) }
                    }
                }
            }

            // Whose phone is this? Asked once; changing it later needs the admin unlock. Only a phone
            // linked to the family's others needs to know, for the dares.
            if (linked && players.isNotEmpty()) {
                if (me == null || me !in names) {
                    RoundCard {
                        Text("Whose phone is this?", color = Ink, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleSmall)
                        Row(Modifier.padding(top = 8.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            for (p in players) Text(p.shownName, fontWeight = FontWeight.Bold, color = Ink,
                                modifier = Modifier.clip(CircleShape).background(InCard).clickable { fb.tap(); vm.setMe(p) }
                                    .padding(horizontal = 18.dp, vertical = 12.dp))
                        }
                    }
                } else {
                    Text("This is ${names[me]}'s phone.", style = MaterialTheme.typography.labelMedium, color = Done,
                        textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                }
            }
        }
    }
}
