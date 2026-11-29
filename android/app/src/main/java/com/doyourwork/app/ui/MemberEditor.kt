package com.doyourwork.app.ui

import androidx.compose.foundation.layout.Column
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
import androidx.compose.ui.Modifier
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

/** Rename a chore, change its minutes (and so its points), or take it off the list. As on iOS (`ChoreEditor`). */
@Composable
fun ChoreEditor(vm: AppViewModel, chore: Chore, pool: List<Chore>, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf(chore.name) }
    var minutes by remember { mutableStateOf(chore.tiers.firstOrNull() ?: 5) }
    val fb = LocalFeedback.current
    val clean = ChoreIntake.tidyName(name)
    val clash = clean != null && pool.any { it.id != chore.id && it.name.equals(clean, ignoreCase = true) }
    AlertDialog(
        onDismissRequest = onDismiss, title = { Text("Edit chore") },
        text = {
            Column {
                OutlinedTextField(name, { name = it }, singleLine = true, label = { Text("Chore") })
                MinuteStepper(minutes) { minutes = it }
                Text("Worth ${ChoreIntake.make("x", minutes).pts} points.", style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (clash) Text("There's already a chore with that name.", color = Bad, style = MaterialTheme.typography.labelMedium)
                if (pool.size > 1) TextButton(onClick = { vm.removeChore(chore); fb.reject(); onDismiss() }) { Text("Remove this chore", color = Bad) }
                Text("Points already earned for it are kept.", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        },
        confirmButton = { TextButton(onClick = { vm.updateChore(chore, name, minutes); fb.approve(); onDismiss() }, enabled = clean != null && !clash) { Text("Save") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
