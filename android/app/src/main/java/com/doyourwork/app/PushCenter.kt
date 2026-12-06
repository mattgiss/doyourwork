package com.doyourwork.app

import android.content.Context
import com.doyourwork.app.data.Store
import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player
import com.doyourwork.app.model.Status
import com.doyourwork.app.sync.Push
import com.doyourwork.app.sync.PushMessage
import com.doyourwork.app.sync.Relay
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch

/**
 * Notifications between the family's phones (docs/design/approval-push.md). The iOS app's
 * `PushCenter.swift` does the same.
 *
 * - A player sends chores in: the phones that approve hear "Riley sent Dishes".
 * - An admin approves or turns chores down: the player's own phone hears "Approved! +8 points",
 *   and the other approving phones get the new count.
 *
 * Only once this phone is linked to other phones, and only in a build that has the Firebase
 * settings (see build.gradle.kts): without them push is simply off. The words are sealed with the
 * family key before they leave; the server and Google pass them on unopened.
 */
class PushCenter(
    private val context: Context,
    private val store: Store,
    private val relayOf: () -> Relay?,
    private val scope: CoroutineScope,
) {
    private var uploaded: String? = null
    private val decisions = LinkedHashMap<String, Pair<MutableList<ChoreLog>, MutableList<ChoreLog>>>()
    private var decisionJob: Job? = null

    private val enabled = start(context)

    init {
        if (enabled) {
            askForToken()
            // A new token, or whose phone this is, or who's an admin: what this phone hears may change.
            scope.launch { combine(PushService.token, store.me, store.family) { _, _, _ -> }.collect { upload() } }
        }
        // Waiting chores all settled (here or synced in): a notice about them is out of date.
        scope.launch {
            store.logs.collect { logs ->
                if (Push.isApprover(store.me.value, store.family.value.members) && Push.badgeCount(logs, true) == 0) {
                    PushService.clearSent(context)
                }
            }
        }
    }

    /** The phone linked, joined another family, or left. */
    fun linkChanged() {
        uploaded = null
        askForToken()
        upload()
    }

    /** Google is asked for a token only once this phone is linked: until then nothing goes to Google either. */
    private fun askForToken() {
        if (!enabled || relayOf() == null) return
        runCatching {
            val fm = FirebaseMessaging.getInstance()
            fm.isAutoInitEnabled = true
            fm.token.addOnSuccessListener { newToken(context, it) }
        }
    }

    private fun upload() {
        val relay = relayOf() ?: return
        val token = PushService.token.value ?: context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_TOKEN, null) ?: return
        val tags = Push.tags(relay.keys, store.me.value, store.family.value.members)
        val key = "$token|$tags"
        if (key == uploaded) return
        uploaded = key
        scope.launch(Dispatchers.IO) {
            runCatching { relay.setPushToken("fcm", token, false, tags) }.onFailure { if (uploaded == key) uploaded = null }
        }
    }

    /** A player sent chores in: tell the phones that approve. */
    fun submitted(player: Player, logs: List<ChoreLog>) {
        val relay = relayOf() ?: return
        if (logs.isEmpty()) return
        val m = Push.submitted(player.shownName, logs.map { it.choreName }, Push.badgeCount(store.logs.value, true))
        scope.launch(Dispatchers.IO) { runCatching { relay.push(m, listOf(Push.approversTag(relay.keys)), player.id) } }
    }

    /** An admin approved or turned down a chore. Gathered for a moment, so "Approve all" sends one. */
    fun decided(log: ChoreLog, status: String) {
        if (relayOf() == null || (status != Status.APPROVED && status != Status.REJECTED)) return
        synchronized(decisions) {
            val d = decisions.getOrPut(log.playerId) { mutableListOf<ChoreLog>() to mutableListOf() }
            if (status == Status.APPROVED) d.first += log else d.second += log
        }
        decisionJob?.cancel()
        decisionJob = scope.launch(Dispatchers.IO) {
            delay(2000)
            val batch = synchronized(decisions) { LinkedHashMap(decisions).also { decisions.clear() } }
            val relay = relayOf() ?: return@launch
            for ((playerId, d) in batch) {
                val m = Push.decided(d.first.map { it.choreName }, d.first.sumOf { it.points }, d.second.map { it.choreName }) ?: continue
                runCatching { relay.push(m, listOf(Push.playerTag(relay.keys, playerId)), playerId) }
            }
            // The other approving phones catch up.
            runCatching { relay.push(PushMessage(kind = PushMessage.BADGE, badge = Push.badgeCount(store.logs.value, true)), listOf(Push.approversTag(relay.keys))) }
        }
    }

    companion object {
        private const val PREFS = "push"
        private const val KEY_TOKEN = "token"

        /** Sets up Firebase from this build's settings. False when the build has none: push is off. */
        @Synchronized fun start(context: Context): Boolean {
            if (BuildConfig.FCM_APP_ID.isBlank()) return false
            if (FirebaseApp.getApps(context).isEmpty()) {
                FirebaseApp.initializeApp(context, FirebaseOptions.Builder()
                    .setApplicationId(BuildConfig.FCM_APP_ID)
                    .setApiKey(BuildConfig.FCM_API_KEY)
                    .setProjectId(BuildConfig.FCM_PROJECT_ID)
                    .setGcmSenderId(BuildConfig.FCM_SENDER_ID)
                    .build())
            }
            return true
        }

        fun newToken(context: Context, token: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_TOKEN, token).apply()
            PushService.token.value = token
        }
    }
}
