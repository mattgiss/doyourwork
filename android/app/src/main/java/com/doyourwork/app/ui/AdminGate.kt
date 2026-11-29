package com.doyourwork.app.ui

import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import com.doyourwork.app.AppViewModel
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Status
import kotlinx.coroutines.delay

/**
 * Runs an admin change: at once while admin is unlocked, otherwise after the fingerprint or the
 * admin PIN. Every admin control in the app goes through this, wherever it sits.
 */
fun interface RequireAdmin {
    operator fun invoke(action: () -> Unit)
}

/** Provided by [AdminGate]. Outside one (a preview) nothing is let through. */
val LocalRequireAdmin = staticCompositionLocalOf { RequireAdmin { } }

fun biometricAvailable(activity: FragmentActivity?): Boolean =
    activity != null && BiometricManager.from(activity).canAuthenticate(BIOMETRIC_WEAK) == BiometricManager.BIOMETRIC_SUCCESS

/** The system's fingerprint or face prompt, with "Use PIN" as its way out. */
private fun promptBiometric(activity: FragmentActivity, onOk: () -> Unit, onUsePin: () -> Unit, onCancel: () -> Unit) {
    val prompt = BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), object : BiometricPrompt.AuthenticationCallback() {
        override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = onOk()
        override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
            // Backing out cancels; anything else (too many tries, no finger enrolled now) still leaves the PIN.
            when (errorCode) {
                BiometricPrompt.ERROR_USER_CANCELED, BiometricPrompt.ERROR_CANCELED -> onCancel()
                else -> onUsePin()
            }
        }
    })
    prompt.authenticate(
        BiometricPrompt.PromptInfo.Builder()
            .setTitle("Admin").setSubtitle("Unlock admin changes")
            .setNegativeButtonText("Use PIN").setAllowedAuthenticators(BIOMETRIC_WEAK).build()
    )
}

/**
 * The admin gate around the whole app: provides [LocalRequireAdmin] and asks when it's needed:
 * the fingerprint or face first when this phone has that turned on, otherwise (or on "Use PIN")
 * the "Admin PIN" dialog, which takes any admin's code. Once through, admin stays unlocked for five
 * minutes (in memory only; going to the background locks it, see MainActivity). As on iOS (`AdminGate`).
 */
@Composable
fun AdminGate(vm: AppViewModel, content: @Composable () -> Unit) {
    val activity = LocalContext.current as? FragmentActivity
    val fb = LocalFeedback.current
    var pending by remember { mutableStateOf<(() -> Unit)?>(null) }
    var askingPin by remember { mutableStateOf(false) }

    // Folds the admin section away again when the five minutes are up.
    val until by vm.adminUnlockedUntil.collectAsState()
    LaunchedEffect(until) {
        if (until > 0) { delay((until - vm.now()).coerceAtLeast(0)); vm.lockAdminIfExpired() }
    }

    val unlocked = {
        vm.unlockAdmin(); fb.unlock()
        val action = pending
        pending = null; askingPin = false
        action?.invoke()
    }
    val require = remember {
        RequireAdmin { action ->
            if (vm.adminUnlocked() || !vm.adminNeedsUnlock()) action()
            else {
                pending = action
                if (vm.biometricUnlock.value && biometricAvailable(activity)) {
                    promptBiometric(activity!!, onOk = { unlocked() }, onUsePin = { askingPin = true }, onCancel = { pending = null })
                } else askingPin = true
            }
        }
    }

    CompositionLocalProvider(LocalRequireAdmin provides require) { content() }

    if (askingPin) PinDialog(vm, onUnlock = { unlocked() }, onCancel = { askingPin = false; pending = null })
}

/** "Admin PIN": any admin's code, letters allowed (setup takes them). A wrong one says so and the dialog stays. */
@Composable
private fun PinDialog(vm: AppViewModel, onUnlock: () -> Unit, onCancel: () -> Unit) {
    val fb = LocalFeedback.current
    var code by remember { mutableStateOf("") }
    var wrong by remember { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    val verify = { if (vm.checkAdminCode(code)) onUnlock() else { wrong = true; code = ""; fb.error() } }
    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text("Admin PIN") },
        text = {
            OutlinedTextField(
                value = code, onValueChange = { code = it; wrong = false }, singleLine = true, isError = wrong,
                visualTransformation = PasswordVisualTransformation(), placeholder = { Text("PIN") },
                supportingText = { if (wrong) Text("That didn't match.") },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { if (code.isNotEmpty()) verify() }),
                modifier = Modifier.fillMaxWidth().focusRequester(focus),
            )
        },
        confirmButton = { TextButton(onClick = { verify() }, enabled = code.isNotEmpty()) { Text("Unlock") } },
        dismissButton = { TextButton(onClick = onCancel) { Text("Cancel") } },
    )
}

/** Chores still waiting for an admin that can be approved from the feed (the last [FEED_DAYS] days), by person. */
fun waitingByPlayer(logs: List<ChoreLog>, today: java.time.LocalDate, zone: java.time.ZoneId): Map<String, Int> =
    feedLogs(logs.filter { it.status == Status.PENDING }, today, zone).groupingBy { it.playerId }.eachCount()

/**
 * "Yes" and "No" on a chore that's waiting, through the admin gate. [logs] are that chore's
 * waiting logs (usually one). [onLit] is for a tile lit in the theme's colour; otherwise they sit
 * on the surface. As on iOS (`ApproveButtons`).
 */
@Composable
fun ApproveButtons(vm: AppViewModel, logs: List<ChoreLog>, onLit: Boolean, modifier: Modifier = Modifier) {
    val fb = LocalFeedback.current
    val requireAdmin = LocalRequireAdmin.current
    val palette = LocalPalette.current
    val ink: Color = if (onLit) palette.ink else Ink
    val yesFill: Color = if (onLit) palette.ink else palette.stops[0]
    val yesText: Color = if (onLit) palette.stops[0] else palette.ink
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("Yes", fontWeight = FontWeight.Black, color = yesText,
            modifier = Modifier.height(36.dp).clip(CircleShape).background(yesFill)
                .clickable(onClickLabel = "Approve this chore") { requireAdmin { if (vm.approveAll(logs)) fb.levelUp() else fb.approve() } }
                .padding(horizontal = 14.dp, vertical = 8.dp))
        Text("No", fontWeight = FontWeight.Black, color = ink,
            modifier = Modifier.height(36.dp).clip(CircleShape).border(2.dp, ink.copy(alpha = 0.8f), CircleShape)
                .clickable(onClickLabel = "Turn down this chore") { requireAdmin { for (l in logs) vm.setStatus(l, Status.REJECTED); fb.reject() } }
                .padding(horizontal = 14.dp, vertical = 8.dp))
    }
}
