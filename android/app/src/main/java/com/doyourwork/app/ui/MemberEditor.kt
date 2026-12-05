package com.doyourwork.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.FilterChip
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.time.temporal.WeekFields
import java.util.Locale
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.engine.ChoreIntake
import com.doyourwork.app.model.Chore
import com.doyourwork.app.model.Player

/**
 * Add someone ([member] null) or change them: names, chores or admin or both, and an admin's code.
 * Opened from a profile's "Edit" and the family's "Add a person", once the admin gate has let it
 * through. As on iOS (`MemberEditor`).
 */
@Composable
fun MemberEditor(vm: AppViewModel, member: Player?, onDismiss: () -> Unit) {
    var d by remember { mutableStateOf(member?.let(vm::draft) ?: AppViewModel.MemberDraft()) }
    var confirmingRemove by remember { mutableStateOf(false) }
    val problem = vm.problem(d, member?.id)
    val fb = LocalFeedback.current
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text(if (member == null) "Add a person" else "Edit ${member.name}") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(d.name, { d = d.copy(name = it) }, singleLine = true, label = { Text("Username") })
                OutlinedTextField(d.displayName, { d = d.copy(displayName = it) }, singleLine = true, label = { Text("Display name (optional)") })
                Text("The display name is only what's shown. The username is what chores and points are kept under.",
                    style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                SwitchRow("Does chores", d.plays) { d = d.copy(plays = it) }
                SwitchRow("Admin", d.isAdmin) { d = d.copy(isAdmin = it) }
                if (d.isAdmin) CodeField(d.newCode, if (member?.isAdmin == true) "New code (leave empty to keep it)" else "Their admin code") { d = d.copy(newCode = it) }
                if (problem != null) Text(problem, color = Bad, style = MaterialTheme.typography.labelMedium)
                if (member != null && vm.canRemove(member)) TextButton(onClick = { confirmingRemove = true }) { Text("Remove ${member.name}…", color = Bad) }
            }
        },
        confirmButton = { TextButton(onClick = { if (vm.saveMember(d, member?.id)) { fb.approve(); onDismiss() } }, enabled = problem == null) { Text("Save") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
    if (confirmingRemove && member != null) AlertDialog(
        onDismissRequest = { confirmingRemove = false }, title = { Text("Remove ${member.name}?") },
        text = { Text("Their chores and points are deleted${if (vm.relayLinked.value) " from the family's phones" else " from this phone"}. This can't be undone.") },
        confirmButton = { TextButton(onClick = { vm.removeMember(member); fb.reject(); confirmingRemove = false; onDismiss() }) {
            Text("Remove and delete their history", color = Bad) } },
        dismissButton = { TextButton(onClick = { confirmingRemove = false }) { Text("Cancel") } },
    )
}

/** How often a chore comes round, in [ChoreEditor]. */
private enum class Repeats(val label: String) { ANY_DAY("Any day"), SET_DAYS("Set days"), EVERY_FEW("Every few days") }

/**
 * Rename a chore, change its minutes (and so its points) or how often it comes round, or take it
 * off the list. As on iOS (`ChoreEditor`).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ChoreEditor(vm: AppViewModel, chore: Chore, pool: List<Chore>, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf(chore.name) }
    var minutes by remember { mutableStateOf(chore.tiers.firstOrNull() ?: 5) }
    var repeats by remember {
        mutableStateOf(when { !chore.weekdays.isNullOrEmpty() -> Repeats.SET_DAYS; (chore.everyDays ?: 0) > 0 -> Repeats.EVERY_FEW; else -> Repeats.ANY_DAY })
    }
    var weekdays by remember { mutableStateOf(chore.weekdays.orEmpty().toSet()) }
    var everyDays by remember { mutableStateOf((chore.everyDays ?: 3).coerceIn(1, 30)) }
    val fb = LocalFeedback.current
    val clean = ChoreIntake.tidyName(name)
    val clash = clean != null && pool.any { it.id != chore.id && it.name.equals(clean, ignoreCase = true) }
    val quiet = MaterialTheme.colorScheme.onSurfaceVariant
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text("Edit chore") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(name, { name = it }, singleLine = true, label = { Text("Chore") })
                MinuteStepper(minutes) { minutes = it }
                Text("Worth ${ChoreIntake.make("x", minutes).pts} points.", style = MaterialTheme.typography.labelMedium, color = quiet)
                if (clash) Text("There's already a chore with that name.", color = Bad, style = MaterialTheme.typography.labelMedium)
                Text("Repeats", fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (r in Repeats.entries) FilterChip(selected = repeats == r, onClick = { fb.tap(); repeats = r },
                        label = { Text(r.label, maxLines = 1) }, modifier = Modifier.testTag("repeats-${r.name}"))
                }
                when (repeats) {
                    Repeats.ANY_DAY -> Text("Picked whenever someone likes.", style = MaterialTheme.typography.labelMedium, color = quiet)
                    Repeats.SET_DAYS -> {
                        // Starting on the week's first day where the phone is. 1 is Sunday, as on iOS.
                        val first = WeekFields.of(Locale.getDefault()).firstDayOfWeek.value % 7 + 1
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            for (k in 0 until 7) {
                                val d = (first - 1 + k) % 7 + 1
                                val on = d in weekdays
                                val dow = DayOfWeek.of((d + 5) % 7 + 1)
                                Box(Modifier.weight(1f).aspectRatio(1f).clip(CircleShape)
                                    .background(if (on) Palette.HEAT.stops[0] else Color.Transparent)
                                    .border(1.dp, if (on) Palette.HEAT.stops[0] else Done, CircleShape)
                                    .toggleable(on, role = Role.Checkbox) { fb.tick(it); weekdays = if (it) weekdays + d else weekdays - d }
                                    .semantics { contentDescription = dow.getDisplayName(TextStyle.FULL, Locale.getDefault()) }
                                    .testTag("weekday-$d"),
                                    contentAlignment = Alignment.Center) {
                                    Text(dow.getDisplayName(TextStyle.NARROW, Locale.getDefault()), fontWeight = FontWeight.Bold,
                                        color = if (on) Palette.HEAT.ink else Ink)
                                }
                            }
                        }
                        Text(if (weekdays.isEmpty()) "Pick at least one day." else "On those days it goes to the top of everyone's list, marked due today.",
                            style = MaterialTheme.typography.labelMedium, color = quiet)
                    }
                    Repeats.EVERY_FEW -> {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            TextButton(onClick = { everyDays-- }, enabled = everyDays > 1, modifier = Modifier.widthIn(min = 40.dp)) { Text("–") }
                            Text(if (everyDays == 1) "Every day" else "Every $everyDays days", modifier = Modifier.testTag("every-days"))
                            TextButton(onClick = { everyDays++ }, enabled = everyDays < 30, modifier = Modifier.widthIn(min = 40.dp)) { Text("+") }
                        }
                        Text("Due again ${if (everyDays == 1) "the day" else "$everyDays days"} after anyone last did it. Then it goes to the top of everyone's list, marked due today.",
                            style = MaterialTheme.typography.labelMedium, color = quiet)
                    }
                }
                if (pool.size > 1) TextButton(onClick = { vm.removeChore(chore); fb.reject(); onDismiss() }) { Text("Remove this chore", color = Bad) }
                Text("Points already earned for it are kept.", style = MaterialTheme.typography.labelSmall, color = quiet)
            }
        },
        confirmButton = {
            TextButton(onClick = {
                vm.updateChore(chore, name, minutes,
                    weekdays = if (repeats == Repeats.SET_DAYS) weekdays.toList() else null,
                    everyDays = if (repeats == Repeats.EVERY_FEW) everyDays else null)
                fb.approve(); onDismiss()
            }, enabled = clean != null && !clash && (repeats != Repeats.SET_DAYS || weekdays.isNotEmpty())) { Text("Save") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
