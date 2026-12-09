package com.doyourwork.app.ui

import androidx.compose.foundation.layout.Spacer
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import com.doyourwork.app.model.Player
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.fragment.app.FragmentActivity
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.ReminderReceiver
import com.doyourwork.app.engine.Reminders
import com.doyourwork.app.engine.Engine
import androidx.compose.foundation.layout.Column
import com.doyourwork.app.model.Chore
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * The admin part of Settings. Open when this is an admin's phone or while admin is unlocked;
 * otherwise one "Admin settings" row with "Unlock". Open, it's cards in order: whose phone (linked
 * only), chores, phones, backup and this phone. Every change goes through the admin gate, which
 * only asks when it's locked. As on iOS (`AdminSettings`).
 */
@Composable
fun AdminSettings(vm: AppViewModel) {
    val requireAdmin = LocalRequireAdmin.current
    val fb = LocalFeedback.current
    val family by vm.store.family.collectAsState()
    val me by vm.store.me.collectAsState()
    val until by vm.adminUnlockedUntil.collectAsState()
    val linked by vm.relayLinked.collectAsState()
    val mineIsAdmin = family.members.any { it.id == me && it.isAdmin }
    val open = mineIsAdmin || until > 0

    if (!open) {
        Row(Modifier.fillMaxWidth().panel(CardShape).padding(start = 16.dp, end = 6.dp).heightIn(min = 60.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text("Admin settings", color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
            TextButton(onClick = { fb.tap(); requireAdmin { } }, modifier = Modifier.testTag("admin-unlock")) {
                Text("Unlock", color = Themes.current.main, fontWeight = FontWeight.Bold)
            }
        }
        return
    }

    Text("Admin settings", color = Done, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleSmall,
        modifier = Modifier.padding(start = 4.dp, top = 8.dp))

    // 1. Whose phone: who dares are made as. Asked once on the family page; changed here.
    if (linked && family.players.isNotEmpty()) RoundCard {
        var changing by remember { mutableStateOf(false) }
        val name = family.players.firstOrNull { it.id == me }?.shownName
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(if (name != null) "This is $name's phone" else "Whose phone is this?", color = Ink, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f))
            if (!changing) TextButton(onClick = { fb.tap(); requireAdmin { changing = true } }) { Text("Change", color = Ink, fontWeight = FontWeight.Bold) }
        }
        if (changing) Row(Modifier.padding(top = 8.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (p in family.players) Text(p.shownName, fontWeight = FontWeight.Bold, color = if (p.id == me) Palette.HEAT.ink else Ink,
                modifier = Modifier.clip(CircleShape).background(if (p.id == me) Palette.HEAT.stops[0] else InCard)
                    .clickable { fb.tap(); requireAdmin { vm.setMe(p); changing = false } }
                    .padding(horizontal = 18.dp, vertical = 12.dp))
        }
    }

    // 2. Chores.
    RoundCard { ChoresCard(vm, family.chores ?: vm.store.starterChores) }

    // Admins who don't do chores have no family tile, so no profile with an "Edit": list them here,
    // or their name and code could never be changed. As on iOS.
    val staff = family.members.filter { !it.plays }
    if (staff.isNotEmpty()) RoundCard { StaffCard(vm, staff) }

    // 3. Phones.
    RoundCard { PhonesSection(vm) }

    // 4. Backup.
    RoundCard {
        val (saveBackup, restoreBackup) = rememberBackup(vm)
        CardTitle("Backup")
        Text(if (linked) "Restoring adds a backup to the family. It never removes anyone." else "Restoring one replaces what's on this phone.",
            style = MaterialTheme.typography.labelMedium, color = Done, modifier = Modifier.padding(top = 4.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 10.dp)) {
            SoftButton("Save a backup…", Modifier.weight(1f), onSurface = true) { fb.tap(); requireAdmin { saveBackup() } }
            SoftButton("Restore…", Modifier.weight(1f), onSurface = true) { fb.tap(); requireAdmin { restoreBackup() } }
        }
    }

    // 5. This phone.
    RoundCard { ThisPhoneCard(vm) }
}

@Composable
private fun CardTitle(text: String) =
    Text(text, color = Ink, fontWeight = FontWeight.Black, style = MaterialTheme.typography.titleMedium)

/** "Not doing chores": the members without a family tile, each with "Edit". As on iOS. */
@Composable
private fun StaffCard(vm: AppViewModel, staff: List<Player>) {
    val requireAdmin = LocalRequireAdmin.current
    val fb = LocalFeedback.current
    var editing by remember { mutableStateOf<Player?>(null) }
    CardTitle("Not doing chores")
    for (m in staff) Row(verticalAlignment = Alignment.CenterVertically) {
        Text(m.shownName, color = Ink, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
        if (m.isAdmin) Text("  admin", color = Done, style = MaterialTheme.typography.labelMedium)
        Spacer(Modifier.weight(1f))
        TextButton(onClick = { fb.tap(); requireAdmin { editing = m } }, modifier = Modifier.semantics { contentDescription = "Edit ${m.name}" }) {
            Text("Edit", color = Ink, fontWeight = FontWeight.Bold)
        }
    }
    editing?.let { m -> MemberEditor(vm, m) { editing = null } }
}

/** "N chores", "Add chores" (the intake, in place) and each chore with "Edit". */
@Composable
private fun ChoresCard(vm: AppViewModel, pool: List<Chore>) {
    val requireAdmin = LocalRequireAdmin.current
    val fb = LocalFeedback.current
    var adding by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<Chore?>(null) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        CardTitle("Chores")
        Text("  ${pool.size} chores", color = Done, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        if (adding) TextButton(onClick = { fb.tap(); adding = false }) { Text("Cancel", color = Ink) }
    }
    if (adding) {
        ChoreIntakePanel(pool) { picked -> requireAdmin { vm.addChores(picked); fb.submit(); adding = false } }
        return
    }
    SoftButton("Add chores", Modifier.padding(vertical = 10.dp), onSurface = true) { fb.tap(); requireAdmin { adding = true } }
    for (c in pool) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(c.name, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Engine.scheduleText(c)?.let { Text(it, color = Done, style = MaterialTheme.typography.labelMedium, maxLines = 1) }
            c.owner?.let { id -> Text(ownerText(vm, id), color = Done, style = MaterialTheme.typography.labelMedium, maxLines = 1) }
        }
        Text("${c.tiers.firstOrNull() ?: 0}m", color = Done)
        TextButton(onClick = { fb.tap(); requireAdmin { editing = c } }) { Text("Edit", color = Ink, fontWeight = FontWeight.Bold) }
    }
    editing?.let { c -> ChoreEditor(vm, c, pool, onDismiss = { editing = null }) }
}

/** Under a chore someone added for themself: whose it is. */
private fun ownerText(vm: AppViewModel, playerId: String): String =
    vm.store.family.value.members.firstOrNull { it.id == playerId }?.let { "Only for ${it.shownName}" } ?: "Only for one person"

/** The evening reminder, unlocking with a fingerprint, and erasing or resetting this phone. */
@Composable
private fun ThisPhoneCard(vm: AppViewModel) {
    val requireAdmin = LocalRequireAdmin.current
    val fb = LocalFeedback.current
    val linked by vm.relayLinked.collectAsState()
    val bioOn by vm.biometricUnlock.collectAsState()
    val activity = LocalContext.current as? FragmentActivity
    val canBio = remember { biometricAvailable(activity) }
    var confirmingErase by remember { mutableStateOf(false) }
    CardTitle("This phone")
    EveningReminderRow()
    if (canBio) {
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Unlock with fingerprint", color = Ink, modifier = Modifier.weight(1f))
            Switch(bioOn, { on -> requireAdmin { vm.setBiometricUnlock(on) } })
        }
        Text("Only on your own phone.", style = MaterialTheme.typography.labelMedium, color = Done)
    }
    TextButton(onClick = { fb.tap(); requireAdmin { confirmingErase = true } }, modifier = Modifier.padding(top = 4.dp)) {
        Text(if (linked) "Reset this phone…" else "Erase everything…", color = Bad, fontWeight = FontWeight.Bold)
    }
    if (confirmingErase) AlertDialog(
        onDismissRequest = { confirmingErase = false },
        title = { Text(if (linked) "Reset this phone?" else "Erase everything?") },
        text = { Text(if (linked) "This phone forgets what it keeps and fetches the family again. Nobody else is affected."
            else "Players, chores and points are deleted from this phone and the app starts over. This can't be undone.") },
        confirmButton = { TextButton(onClick = { fb.reject(); confirmingErase = false; vm.eraseEverything() }) {
            Text(if (linked) "Reset" else "Erase players, chores and points", color = Bad) } },
        dismissButton = { TextButton(onClick = { confirmingErase = false }) { Text("Cancel") } },
    )
}

/** The evening reminder's time, kept on this phone. The morning one is always at 7. */
@Composable
private fun EveningReminderRow() {
    val requireAdmin = LocalRequireAdmin.current
    val context = LocalContext.current
    var hour by remember { mutableIntStateOf(ReminderReceiver.eveningHour(context)) }
    fun set(h: Int) = requireAdmin { hour = h; ReminderReceiver.setEveningHour(context, h) }
    val range = Reminders.EVENING_HOURS
    val shown = LocalTime.of(hour, 0).format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT))
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("Evening reminder at $shown", color = Ink, modifier = Modifier.weight(1f))
        TextButton(onClick = { set(hour - 1) }, enabled = hour > range.first) { Text("Earlier") }
        TextButton(onClick = { set(hour + 1) }, enabled = hour < range.last) { Text("Later") }
    }
}
