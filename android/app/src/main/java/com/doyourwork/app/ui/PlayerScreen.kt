package com.doyourwork.app.ui

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.ui.res.painterResource
import com.doyourwork.app.R
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.AlertDialog
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import com.doyourwork.app.engine.ChoreIntake
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.engine.DisplayName
import com.doyourwork.app.engine.Engine
import com.doyourwork.app.engine.Phrase
import com.doyourwork.app.engine.PlayerCharacter
import com.doyourwork.app.model.Card
import com.doyourwork.app.model.Chore
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.EnrichedChore
import com.doyourwork.app.model.Player
import com.doyourwork.app.model.Status
import kotlin.math.roundToInt

/** Top and bottom of a horizontal hinge, in window pixels, when the phone is half-open on a table. */
data class Hinge(val top: Int, val bottom: Int)

/**
 * A scrolling area plus controls. Normally the controls sit under the list. In tabletop posture the
 * list stays above the hinge and the controls go below it, so nothing lands on the fold.
 */
@Composable
fun TwoZone(hinge: Hinge?, top: @Composable () -> Unit, bottom: @Composable () -> Unit) {
    var rootY by remember { mutableIntStateOf(0) }
    val density = LocalDensity.current
    Column(Modifier.fillMaxSize().onGloballyPositioned { rootY = it.positionInWindow().y.roundToInt() }) {
        if (hinge != null && hinge.top - rootY > 0) {
            Box(Modifier.fillMaxWidth().height(with(density) { (hinge.top - rootY).toDp() })) { top() }
            Spacer(Modifier.height(with(density) { (hinge.bottom - hinge.top).toDp() }))
            Box(Modifier.fillMaxWidth().weight(1f)) { bottom() }
        } else {
            Box(Modifier.fillMaxWidth().weight(1f)) { top() }
            bottom()
        }
    }
}

/** A player's own nickname: no admin needed, and their username (what points are kept under) never changes. */
@Composable
fun DisplayNameDialog(player: Player, onDismiss: () -> Unit, onSave: (String) -> Unit) {
    var draft by remember { mutableStateOf(player.displayName ?: "") }
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text("Display name") },
        text = {
            Column {
                OutlinedTextField(draft, { draft = it }, singleLine = true, label = { Text("Anything you like") })
                Text("Shown in place of your username, ${player.name}. Your chores and points stay exactly as they are. Up to ${DisplayName.MAX_LENGTH} characters.",
                    style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
            }
        },
        confirmButton = { TextButton(onClick = { onSave(draft) }) { Text("Save") } },
        dismissButton = { TextButton(onClick = { onSave("") }) { Text("Use my username") } },
    )
}

/**
 * Who this is, on a rounded card of the theme's main colour at the top of their profile: a back
 * chevron, their avatar with its border, their name (tap to rename) with their version and this
 * week's points, then their xp bar with the streak and what's left to the next version. On the
 * right, "Photo and border", "Edit" (the person, through the admin gate) and "Dare" (as text) when
 * they apply. While daring or picking a bonus round the name says so and the buttons go. As on iOS (`PlayerView`).
 */
@Composable
fun ProfileHeader(
    vm: AppViewModel,
    player: Player,
    character: PlayerCharacter?,
    logs: List<ChoreLog>,
    bonus: Boolean,
    onBack: (() -> Unit)?,
    onName: () -> Unit,
    daring: Boolean = false,
    onDare: (() -> Unit)?,
    onEditLook: (() -> Unit)?,
    onEdit: (() -> Unit)? = null,
    /** Below the xp bar, in the same card: what's picked so far and its buttons, while picking. */
    extra: (@Composable ColumnScope.() -> Unit)? = null,
) {
    val shared by vm.store.state.collectAsState()
    val now = vm.now()
    val rank = Engine.rank(vm.totalXp(player.id, logs, shared))
    val streak = Engine.streak(player.id, logs, now, vm.zone)
    val week = Engine.weekPoints(player.id, logs, vm.dares(shared), vm.today(), vm.zone)
    val progress by animateFloatAsState(rank.pct / 100f, tween(700), label = "xp")
    val fb = LocalFeedback.current
    val family by vm.store.family.collectAsState()
    val goatWins = remember(logs, shared, family, player.id) { com.doyourwork.app.engine.Rewards.goatWins(player.id, vm.goatWeeks(logs, shared)) }
    var showingHistory by remember { mutableStateOf(false) }
    val heat = Palette.HEAT
    val ink = heat.ink
    Column(Modifier.padding(horizontal = Gap).padding(top = Gap, bottom = 4.dp).fillMaxWidth().clip(CardShape).background(heat.stops[0])
        .padding(horizontal = 12.dp, vertical = 8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (onBack != null) Box(Modifier.size(36.dp, 44.dp).clip(CircleShape).clickable(onClickLabel = "Back") { fb.tap(); onBack() }
                .semantics { contentDescription = "Back" }, contentAlignment = Alignment.Center) {
                Icon(painterResource(R.drawable.ic_back), contentDescription = null, tint = ink, modifier = Modifier.size(20.dp))
            }
            BorderedAvatar(player, character, Modifier.width(56.dp))
            Column(Modifier.weight(1f).padding(start = 8.dp)) {
                Text(when { bonus -> "${player.shownName} · bonus"; daring -> "Dare ${player.shownName}"; else -> player.shownName }, style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Black, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.clickable(enabled = !bonus && !daring, onClickLabel = "change your display name") { fb.tap(); onName() })
                FitText("${com.doyourwork.app.engine.Rewards.rankLine(vm.totalXp(player.id, logs, shared))} · ${Phrase.count(week, "point")} this week",
                    style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = ink.copy(alpha = 0.85f))
            }
            if (!bonus && !daring) {
                if (onEditLook != null) Box(Modifier.padding(start = 6.dp).size(40.dp).clip(CircleShape).background(ink.copy(alpha = 0.18f))
                    .clickable(onClickLabel = "Photo and border") { fb.tap(); onEditLook() }.semantics { contentDescription = "Photo and border" },
                    contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_camera), contentDescription = null, tint = ink, modifier = Modifier.size(19.dp))
                }
                if (onEdit != null) Box(Modifier.padding(start = 6.dp).height(40.dp).clip(CircleShape).background(ink.copy(alpha = 0.18f))
                    .clickable(onClickLabel = "Edit ${player.shownName}") { fb.tap(); onEdit() }.padding(horizontal = 14.dp)
                    .testTag("edit-person"), contentAlignment = Alignment.Center) {
                    Text("Edit", color = ink, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.labelLarge)
                }
                if (onDare != null) Box(Modifier.padding(start = 6.dp).height(40.dp).clip(CircleShape).background(ink.copy(alpha = 0.18f))
                    .clickable(onClickLabel = "Dare ${player.shownName}") { fb.tap(); onDare() }.padding(horizontal = 14.dp)
                    .testTag("dare"), contentAlignment = Alignment.Center) {
                    Text("Dare", color = ink, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.labelLarge)
                }
            }
        }
        // Tapping the xp bar opens their history: rank, GOAT weeks and badges.
        Column(Modifier.clickable(onClickLabel = "show rank, GOAT weeks and badges") { fb.tap(); showingHistory = true }.testTag("history")) {
            Box(Modifier.fillMaxWidth().padding(top = 8.dp).height(5.dp).clip(CircleShape).background(ink.copy(alpha = 0.25f))) {
                Box(Modifier.fillMaxWidth(progress).height(5.dp).clip(CircleShape).background(ink))
            }
            Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(if (streak == 0) "No streak yet" else "$streak-day streak · ${"%.1f".format(Engine.momentumMult(streak))}x points",
                    style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold, color = ink.copy(alpha = 0.85f), modifier = Modifier.weight(1f))
                if (goatWins > 0) Text("🐐 $goatWins  ", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold,
                    color = ink.copy(alpha = 0.85f), modifier = Modifier.semantics { contentDescription = "GOAT ${Phrase.count(goatWins, "time")}" })
                Text("${rank.into} of ${rank.need} xp to ${rank.nextVersion} ›", style = MaterialTheme.typography.labelSmall,
                    fontWeight = FontWeight.SemiBold, color = ink.copy(alpha = 0.85f))
            }
        }
        if (showingHistory) HistorySheet(vm, player, logs) { showingHistory = false }
        extra?.invoke(this)
    }
}

/**
 * Someone's profile, opened from their family tile: their day (pick a card, check it off, submit,
 * then optionally a bonus round), with the chores as tiles two across, under [ProfileHeader].
 */
@Composable
fun PlayerScreen(
    vm: AppViewModel,
    player: Player,
    logs: List<ChoreLog>,
    cards: Map<String, Card>,
    hinge: Hinge?,
    /** Back to the family. */
    onBack: (() -> Unit)?,
    /** Whether you can dare this person: not on an unlinked phone, or on your own profile. */
    canDare: Boolean = false,
    /** Their photo and border, in settings; null on someone else's profile. */
    onEditLook: (() -> Unit)? = null,
) {
    val now = remember(logs, cards) { vm.now() }
    val card = vm.cardFor(player.id, cards, logs)
    val family by vm.store.family.collectAsState()
    val pool = remember(logs, player.id, now, family) { vm.pickable(player.id, logs) }
    var bonusPicking by rememberSaveable(player.id) { mutableStateOf(false) }
    // "Dare" turns the profile into their chores to dare, in place: no page of its own.
    var daring by rememberSaveable(player.id) { mutableStateOf(false) }
    var naming by remember { mutableStateOf(false) }
    if (naming) DisplayNameDialog(player, onDismiss = { naming = false }) { vm.setDisplayName(player.id, it); naming = false }
    // "Edit": their names, chores, admin and code, on anyone's profile, once the admin gate lets it through.
    var editing by remember { mutableStateOf(false) }
    if (editing) MemberEditor(vm, player, onDismiss = { editing = false })
    val requireAdmin = LocalRequireAdmin.current
    val fb = LocalFeedback.current
    val characters = remember(family) { vm.characters(family.players) }
    val character = characters[player.id]

    val todays = vm.todaysLogs(player.id, logs)
    val statusToday = Engine.statusToday(todays)
    // One chore, one person, per day: what the other players have in today.
    val others = vm.takenByOthers(player.id, logs)
    // Used up for today: awaiting a parent, approved, or on the card and not yet submitted.
    // A rejected chore isn't — it can be done again.
    // Chores on a schedule that are due today go to the top of the picker, marked.
    val due = remember(logs, now, family) { vm.dueToday(logs) }
    // Above those, starred: the chore of the day, worth double.
    val special = remember(logs, now, family) { vm.choreOfTheDay(logs) }
    val tomorrow = remember(logs, now, family) { vm.dueTomorrow(logs) }
    val taken = Engine.standingToday(statusToday) + card?.choreIds.orEmpty().filter { it !in statusToday } + others.keys

    // Picking (a day's card, or a bonus round): the chores to pick from. Its minutes and buttons sit
    // in the card at the top, the chores fill the rest.
    val pickFrom = when {
        daring && canDare -> null
        card == null -> Engine.choreOfDayFirst(Engine.dueFirst(pool.filter { it.id !in others }, due), special)
        bonusPicking -> Engine.choreOfDayFirst(Engine.dueFirst(pool.filter { it.id !in taken }, due), special)
        else -> null
    }
    val bonus = card != null && bonusPicking

    Column(Modifier.fillMaxSize()) {
        // Leaving the bonus picker always needs a way back.
        ProfileHeader(vm, player, character, logs, bonus = bonusPicking,
            onBack = when { bonusPicking -> ({ bonusPicking = false }); daring -> ({ daring = false }); else -> onBack },
            onName = { naming = true }, daring = daring, onDare = if (canDare) ({ daring = true }) else null, onEditLook = onEditLook,
            onEdit = { requireAdmin { editing = true } },
            extra = pickFrom?.let { from -> {
                PickerControls(player.id, from, bonus, vm.pickDrafts, due) {
                    if (bonus) { vm.logBonus(player, it); fb.submit(); bonusPicking = false }
                    else { vm.lockIn(player, it); fb.lockIn() }
                }
            } })
        when {
            daring && canDare -> DarePicker(vm, player, logs, hinge) { daring = false }
            card == null -> {
                val notes = listOfNotNull(
                    "Today's earlier chores were turned down, so let's build a new card.".takeIf { vm.rejectedToday(player.id, logs) },
                    "Someone else already has ${if (others.size == 1) "one" else "${others.size}"} of today's chores.".takeIf { others.isNotEmpty() },
                )
                Picker(player.id, pickFrom.orEmpty(), bonus = false, notes = notes, drafts = vm.pickDrafts, due = due, choreOfDay = special, tomorrow = tomorrow,
                    onAddOwn = { name, minutes -> vm.addOwnChore(player.id, name, minutes) })
            }
            bonusPicking -> Picker(player.id, pickFrom.orEmpty(), bonus = true, drafts = vm.pickDrafts, due = due, choreOfDay = special,
                onAddOwn = { name, minutes -> vm.addOwnChore(player.id, name, minutes) })
            else -> {
                CardRun(vm, player, card, logs, todays, others, hinge, tomorrow, bonusLeft = vm.poolFor(player.id).count { it.id !in taken }) { bonusPicking = true }
            }
        }
    }
}

/** The chores to pick from, two across. What's picked is kept in [drafts], where [PickerControls],
 *  in the card at the top, adds them up and locks them in. As on iOS (`PickerView`). */
@Composable
private fun Picker(
    playerId: String,
    pool: List<EnrichedChore>,
    bonus: Boolean,
    /** Shown above the list when there's something the player should know before picking. */
    notes: List<String> = emptyList(),
    /** Half-picked cards, kept in the view model: they outlive this screen being rebuilt, as it
     *  is when a phone with a keyboard (the Titan) is turned or a foldable changes layout. */
    drafts: MutableMap<String, List<String>>,
    /** Chores due today, marked on their tiles. */
    due: Set<String> = emptySet(),
    /** Today's chore of the day, starred on its tile. */
    choreOfDay: String? = null,
    /** Chores coming due tomorrow, listed under the tiles. */
    tomorrow: List<Chore> = emptyList(),
    /** Adds a chore of the player's own (name, minutes) and returns its id, so it can be picked. */
    onAddOwn: ((String, Int) -> String?)? = null,
) {
    val draftKey = "$playerId|$bonus"
    val picked = drafts[draftKey].orEmpty()
    val total = pool.filter { it.id in picked }.sumOf { it.currentMinutes }
    val remaining = if (bonus) Int.MAX_VALUE else Engine.DAILY_MINUTES - total
    val fb = LocalFeedback.current
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Gap)) {
        Text(
            if (bonus) "Did a bit extra today? Pick what you did. Every chore still earns its points."
            else "Pick what you'd like to do today, then fill it up to ${Engine.DAILY_MINUTES} minutes.",
            color = Done, modifier = Modifier.padding(horizontal = 4.dp).padding(top = 14.dp, bottom = 10.dp),
        )
        for (note in notes) Text(note, color = Warn, style = MaterialTheme.typography.bodyMedium,
            modifier = Modifier.padding(horizontal = 4.dp).padding(bottom = 10.dp))
        TileGrid(pool, 2, gap = 8.dp) { c, m ->
            val isPicked = c.id in picked
            val fits = isPicked || c.currentMinutes <= remaining
            ChoreTile(
                name = c.name, minutes = c.currentMinutes, escalLevel = c.escalLevel, checked = isPicked, modifier = m,
                picking = true, faded = !fits, due = c.id in due, choreOfDay = c.id == choreOfDay,
                onToggle = {
                    if (isPicked) { fb.tick(false); drafts[draftKey] = picked - c.id }
                    else if (fits) { fb.tick(true); drafts[draftKey] = picked + c.id }
                    else fb.error()
                },
            )
        }
        if (onAddOwn != null) {
            var adding by remember { mutableStateOf(false) }
            SoftButton("Add your own", Modifier.padding(top = 12.dp, bottom = 4.dp).testTag("add-own")) { fb.tap(); adding = true }
            if (adding) OwnChoreDialog(
                suggested = if (bonus) 10 else remaining.coerceIn(ChoreIntake.minuteRange.first, 10),
                onDismiss = { adding = false },
            ) { name, minutes ->
                val id = onAddOwn(name, minutes)
                // Picked straight away when it fits; one already on the list that was picked stays picked.
                val now = drafts[draftKey].orEmpty()
                if (id != null && id !in now && (bonus || minutes <= remaining)) drafts[draftKey] = now + id
                fb.tick(true); adding = false
            }
        }
        TomorrowStrip(tomorrow)
    }
}

/**
 * A chore of the player's own: what it is and how long they'll spend on it. Only they see it in
 * their picker; an admin still says yes or no once it's done. As on iOS (`OwnChoreSheet`).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun OwnChoreDialog(suggested: Int, onDismiss: () -> Unit, onAdd: (String, Int) -> Unit) {
    var name by remember { mutableStateOf("") }
    var minutes by remember { mutableIntStateOf(suggested) }
    val clean = ChoreIntake.tidyName(name)
    val quiet = MaterialTheme.colorScheme.onSurfaceVariant
    val fb = LocalFeedback.current
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text("Add your own") },
        text = {
            Column {
                OutlinedTextField(name, { name = it }, singleLine = true, label = { Text("What will you do?") },
                    modifier = Modifier.fillMaxWidth().testTag("own-name"))
                Text("How long?", fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (m in listOf(5, 10, 15, 20, 25)) FilterChip(selected = minutes == m, onClick = { fb.tap(); minutes = m },
                        label = { Text("$m") }, modifier = Modifier.testTag("own-minutes-$m"))
                }
                MinuteStepper(minutes) { minutes = it }
                Text("Worth ${ChoreIntake.make("x", minutes).pts} points once it's approved. Only you see it in your list.",
                    style = MaterialTheme.typography.labelMedium, color = quiet)
            }
        },
        confirmButton = {
            TextButton(onClick = { clean?.let { onAdd(it, minutes) } }, enabled = clean != null,
                modifier = Modifier.testTag("own-add")) { Text("Add", fontWeight = FontWeight.Bold) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

/**
 * What's picked so far, in the card at the top of the profile: the minutes and how full the card
 * is, "Suggest a card" (or "Fill it up"), and "Lock in my card" (or, in a bonus round, "Log these
 * chores"). As on iOS (`PickerControls`).
 */
@Composable
private fun PickerControls(
    playerId: String,
    pool: List<EnrichedChore>,
    bonus: Boolean,
    drafts: MutableMap<String, List<String>>,
    /** Chores due today: "Suggest a card" puts them in first. */
    due: Set<String>,
    onConfirm: (List<EnrichedChore>) -> Unit,
) {
    val draftKey = "$playerId|$bonus"
    val picked = drafts[draftKey].orEmpty()
    val chosen = pool.filter { it.id in picked }
    val total = chosen.sumOf { it.currentMinutes }
    val ready = Engine.cardReady(chosen, pool, bonus)
    val fb = LocalFeedback.current
    val heat = Palette.HEAT
    val ink = heat.ink
    // Chime once when the card first becomes a full day (not on every recomposition or unfold).
    var wasReady by rememberSaveable(playerId, bonus) { mutableStateOf(false) }
    LaunchedEffect(ready) { if (ready && !wasReady && !bonus) fb.ready(); wasReady = ready }

    Column(Modifier.padding(top = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(if (bonus) Phrase.count(total, "minute") else "$total of ${Engine.DAILY_MINUTES} minutes", color = ink,
            fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium)
        if (!bonus) {
            val fill by animateFloatAsState((total.toFloat() / Engine.DAILY_MINUTES).coerceIn(0f, 1f), tween(200), label = "minutes")
            Box(Modifier.fillMaxWidth().height(6.dp).clip(CircleShape).background(ink.copy(alpha = 0.25f))) {
                Box(Modifier.fillMaxWidth(fill).height(6.dp).clip(CircleShape).background(ink))
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (!bonus) Box(Modifier.weight(1f).height(44.dp).clip(RoundedCornerShape(14.dp)).background(ink.copy(alpha = 0.18f))
                .clickable { fb.fill(); drafts[draftKey] = Engine.suggestFill(picked, pool, due = due) }, contentAlignment = Alignment.Center) {
                Text(if (chosen.isEmpty()) "Suggest a card" else "Fill it up", color = ink, fontWeight = FontWeight.Bold,
                    style = MaterialTheme.typography.labelLarge, maxLines = 1)
            }
            Box(Modifier.weight(1f).height(44.dp).clip(RoundedCornerShape(14.dp)).background(ink.copy(alpha = if (ready) 1f else 0.45f))
                .clickable(enabled = ready, role = Role.Button) { drafts.remove(draftKey); onConfirm(chosen) }.testTag("main"),
                contentAlignment = Alignment.Center) {
                Text(
                    when {
                        ready && bonus -> "Log ${if (chosen.size == 1) "this chore" else "these ${chosen.size} chores"}"
                        bonus -> "Pick the chores you did"
                        else -> "Lock in my card"
                    },
                    color = heat.stops[0].copy(alpha = if (ready) 1f else 0.7f), fontWeight = FontWeight.Bold,
                    style = MaterialTheme.typography.labelLarge, maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun CardRun(
    vm: AppViewModel,
    player: Player,
    card: Card,
    logs: List<ChoreLog>,
    todays: List<ChoreLog>,
    /** Chores another player has in today: chore id → their name. */
    others: Map<String, String>,
    hinge: Hinge?,
    /** Chores coming due tomorrow, listed under today's. */
    tomorrow: List<Chore>,
    bonusLeft: Int,
    onBonus: () -> Unit,
) {
    val fb = LocalFeedback.current
    val requireAdmin = LocalRequireAdmin.current
    val shared by vm.store.state.collectAsState()
    val rank = Engine.rank(vm.totalXp(player.id, logs, shared))
    // Celebrate the first time this screen shows a new version (approval may have happened elsewhere).
    LaunchedEffect(player.id, rank.level) { if (vm.isNewLevel(player.id, rank.level)) fb.levelUp() }
    // Approved wins; otherwise the latest log for a chore decides, so one redone after a rejection is awaiting again.
    val statusByChore = Engine.statusToday(todays)
    // Chores logged today that aren't on the card: bonus-round ones still standing, and ones a
    // parent rejected (from the bonus round, or from an earlier card that was rejected outright).
    val extras = todays.filter { it.choreId !in card.choreIds }.distinctBy { it.choreId }
    val bonusLogs = extras.filter { statusByChore[it.choreId] != Status.REJECTED }
    val rejectedExtras = extras.filter { statusByChore[it.choreId] == Status.REJECTED }
    // On a card that isn't submitted yet, a chore someone else got in first stays visible, marked
    // taken, and is left out when the card is submitted.
    val lost = if (card.submitted) emptyList() else card.choreIds.filter { it in others }
    val keep = card.choreIds.indices.filter { card.choreIds[it] !in lost }
    val allChecked = keep.isNotEmpty() && keep.all { card.checked[it] }
    val total = card.minutes.sum()
    // What an admin can judge here, chore by chore: "Yes" and "No" on each, and "Approve all N".
    val waitingLogs = todays.filter { it.status == Status.PENDING && statusByChore[it.choreId] == Status.PENDING }.groupBy { it.choreId }
    fun actionsFor(choreId: String): (@Composable RowScope.() -> Unit)? =
        waitingLogs[choreId]?.let { l -> { ApproveButtons(vm, l, onLit = true) } }
    // Tiles with buttons need more room; the rest of their grid matches so the rows line up.
    fun heightFor(ids: List<String>) = if (ids.any { it in waitingLogs }) 116.dp else 92.dp

    // What sits under the chores: sending the card, or once it's sent, where it stands, the games and
    // the bonus round.
    val footer: @Composable (inList: Boolean) -> Unit = { inList ->
        Column(Modifier.fillMaxWidth().padding(horizontal = if (inList) 0.dp else Gap).padding(bottom = 6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (!card.submitted) {
                if (lost.isNotEmpty()) Text("Someone else got to the ones marked taken first, so they won't be sent.",
                    style = MaterialTheme.typography.bodyMedium, color = Done, modifier = Modifier.padding(horizontal = 4.dp).padding(bottom = 8.dp))
                Row(Modifier.padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Spacer(Modifier.weight(1f))
                    Text("Change my picks", color = Ink, fontWeight = FontWeight.Bold,
                        modifier = Modifier.clickable { fb.tap(); vm.clearCard(player) }.padding(vertical = 14.dp, horizontal = 4.dp))
                }
                MainButton(
                    when {
                        allChecked -> "Send it off for approval"
                        keep.isEmpty() -> "Everything's been taken today. Change your picks"
                        else -> "Check everything off first"
                    },
                    enabled = allChecked,
                ) { vm.submit(player, card); fb.submit() }
            } else {
                // Say what's actually left: every chore logged today is pending, approved or rejected.
                val verdicts = (card.choreIds + extras.map { it.choreId }).map { statusByChore[it] ?: Status.PENDING }
                val waiting = verdicts.count { it == Status.PENDING }
                val rejected = verdicts.count { it == Status.REJECTED }
                val (line, lineColor) = when {
                    waiting == verdicts.size -> "Sent! Now it's waiting for an admin to look at it." to Done
                    waiting > 0 -> "$waiting of ${verdicts.size} are still waiting for an admin." to Done
                    rejected == 0 -> "Everything's approved. Nice work!" to Good
                    rejected == verdicts.size -> "None of today's chores were approved." to Bad
                    else -> "${verdicts.size - rejected} approved and $rejected turned down." to Done
                }
                Text(line, color = lineColor, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(horizontal = 4.dp, vertical = 10.dp))
                if (rejected > 0) Text("You can redo the turned-down ones in a bonus round.",
                    style = MaterialTheme.typography.bodyMedium, color = Done, modifier = Modifier.padding(horizontal = 4.dp).padding(bottom = 10.dp))
                GameButtons()
                if (bonusLeft > 0) SoftButton("Do a bonus round") { fb.tap(); onBonus() }
            }
        }
    }
    // The footer is measured only where it's fixed: measured in the list too, a slightly different
    // height there could flip it back and forth for ever.
    var totalHeight by remember { mutableIntStateOf(0) }
    var footerHeight by remember { mutableIntStateOf(0) }
    val minChoreRoom = with(LocalDensity.current) { 280.dp.roundToPx() }
    val footerInline = hinge == null && totalHeight > 0 && totalHeight - footerHeight < minChoreRoom

    Box(Modifier.fillMaxSize().onSizeChanged { totalHeight = it.height }) {
    TwoZone(
        hinge,
        top = {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Gap)) {
                if (waitingLogs.size >= 2) SoftButton("Approve all ${waitingLogs.size}", Modifier.padding(top = 6.dp).testTag("approve-all-${player.id}")) {
                    fb.tap(); requireAdmin { if (vm.approveAll(waitingLogs.values.flatten())) fb.levelUp() else fb.approve() }
                }
                SectionLabel("Today's card · ${Phrase.count(total, "minute")}", padded = false)
                val cardHeight = if (card.submitted) heightFor(card.choreIds) else 92.dp
                TileGrid(card.choreIds.indices.toList(), 2, gap = 8.dp) { i, m ->
                    val id = card.choreIds[i]
                    ChoreTile(
                        name = vm.choreName(id), minutes = card.minutes[i],
                        escalLevel = card.escal.getOrElse(i) { 0 },
                        checked = card.checked[i], modifier = m,
                        status = if (card.submitted) statusByChore[id] ?: Status.PENDING else if (id in lost) TAKEN else null,
                        height = cardHeight, actions = if (card.submitted) actionsFor(id) else null,
                        onToggle = { fb.tick(!card.checked[i]); vm.toggle(player, card, i) },
                    )
                }
                if (bonusLogs.isNotEmpty()) {
                    SectionLabel("Bonus round", padded = false)
                    val bonusHeight = heightFor(bonusLogs.map { it.choreId })
                    TileGrid(bonusLogs, 2, gap = 8.dp) { l, m ->
                        ChoreTile(l.choreName, Engine.choreMinutes(l, vm.store.poolById), 0, checked = true, modifier = m, status = statusByChore[l.choreId],
                            height = bonusHeight, actions = actionsFor(l.choreId))
                    }
                }
                // Kept off a card that's still being checked off, where it would only be in the way.
                if (card.submitted && rejectedExtras.isNotEmpty()) {
                    SectionLabel("Turned down today", padded = false)
                    TileGrid(rejectedExtras, 2, gap = 8.dp) { l, m ->
                        ChoreTile(l.choreName, Engine.choreMinutes(l, vm.store.poolById), 0, checked = true, modifier = m, status = Status.REJECTED)
                    }
                }
                TomorrowStrip(tomorrow)
                // On a short screen (a folded or open iPhone-Duo-like foldable, or a small phone turned
                // sideways) the chores would get a strip of their own, so what sits under them scrolls
                // with them instead. Not in tabletop posture, where the hinge already splits them.
                if (footerInline) Box(Modifier.padding(top = 8.dp)) { footer(true) }
            }
        },
        bottom = { if (!footerInline) Box(Modifier.onSizeChanged { footerHeight = it.height }) { footer(false) } },
    )
    }
}

/**
 * The games are apps of their own now. Each one's button shows only when that game is installed,
 * checked again whenever DOYOURWORK comes back to the front (say, after installing one). With
 * neither installed, nothing shows. As on iOS (`GameButtons`).
 */
@Composable
private fun GameButtons() {
    val fb = LocalFeedback.current
    val ctx = androidx.compose.ui.platform.LocalContext.current
    var installed by remember { mutableStateOf(GameApp.entries.filter { it.isInstalled(ctx) }) }
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        installed = GameApp.entries.filter { it.isInstalled(ctx) }
        onPauseOrDispose { }
    }
    if (installed.isEmpty()) return
    Text("Done for today. Time for a game?", color = Done, fontWeight = FontWeight.SemiBold,
        modifier = Modifier.padding(horizontal = 4.dp).padding(top = 8.dp, bottom = 4.dp))
    if (GameApp.CLEAR_THE_GRID in installed) MainButton("Play Clear the Grid") { fb.unlock(); GameApp.CLEAR_THE_GRID.open(ctx) }
    if (GameApp.EAT_THE_PREY in installed) {
        // The first game shown gets the bold button.
        if (GameApp.CLEAR_THE_GRID in installed) SoftButton("Play Eat the Prey") { fb.unlock(); GameApp.EAT_THE_PREY.open(ctx) }
        else MainButton("Play Eat the Prey") { fb.unlock(); GameApp.EAT_THE_PREY.open(ctx) }
    }
}
