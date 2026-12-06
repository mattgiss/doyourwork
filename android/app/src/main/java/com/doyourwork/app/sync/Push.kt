package com.doyourwork.app.sync

import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player
import com.doyourwork.app.model.Status
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Notifications between a family's phones (docs/design/approval-push.md). The iOS app's
 * `Push.swift` is the same, word for word.
 *
 * The phone where something happens writes the words here, seals them with the family key, and
 * the server passes the sealed blob to Apple or Google unopened. The phones that get it open it
 * with the same key: on Android in [com.doyourwork.app.PushService].
 */
@Serializable
data class PushMessage(
    val v: Int = 1,
    /** [SUBMITTED] to the phones that approve, [DECIDED] to the player's own phone, [BADGE] for just a new count. */
    val kind: String,
    val title: String? = null,
    val body: String? = null,
    /** The number of chores waiting, or null to leave it. */
    val badge: Int? = null,
) {
    val isAlert: Boolean get() = kind != BADGE

    companion object {
        const val SUBMITTED = "submitted"
        const val DECIDED = "decided"
        const val BADGE = "badge"
    }
}

object Push {
    private const val SEAL_KIND = "push"
    private const val SEAL_ROW = "msg"
    private val json = Json { ignoreUnknownKeys = true; explicitNulls = false; encodeDefaults = true }

    /** The phones a push goes to, as tags the server can match but not read. */
    fun approversTag(keys: FamilyKeys) = keys.stateRowId("push|approvers")
    fun playerTag(keys: FamilyKeys, playerId: String) = keys.stateRowId("push|player|$playerId")

    /**
     * Who a phone is for. A phone that isn't anyone's (a shared one), or an admin's, approves; a
     * player's own phone hears about their chores. An admin who plays gets both.
     */
    fun isApprover(me: String?, members: List<Player>): Boolean =
        me == null || members.firstOrNull { it.id == me }?.isAdmin == true

    fun tags(keys: FamilyKeys, me: String?, members: List<Player>): List<String> = buildList {
        if (isApprover(me, members)) add(approversTag(keys))
        if (me != null) add(playerTag(keys, me))
    }

    /** Chores waiting for an admin, on a phone that approves; none on a player's own phone. */
    fun badgeCount(logs: List<ChoreLog>, approver: Boolean): Int = if (approver) logs.count { it.status == Status.PENDING } else 0

    fun seal(m: PushMessage, keys: FamilyKeys): String =
        keys.seal(json.encodeToString(PushMessage.serializer(), m).toByteArray(Charsets.UTF_8), SEAL_KIND, SEAL_ROW)

    fun open(sealed: String, keys: FamilyKeys): PushMessage =
        json.decodeFromString(PushMessage.serializer(), String(keys.open(sealed, SEAL_KIND, SEAL_ROW), Charsets.UTF_8))

    // ─── What they say ──────────────────────────────────────────────────────

    /** "Riley sent Dishes" / "Riley sent 3 chores", to the phones that approve. */
    fun submitted(player: String, chores: List<String>, waiting: Int): PushMessage {
        val title = if (chores.size == 1) "$player sent ${chores[0]}" else "$player sent ${chores.size} chores"
        val body = if (chores.size == 1) "Waiting for approval." else "${list(chores)}. Waiting for approval."
        return PushMessage(kind = PushMessage.SUBMITTED, title = title, body = body, badge = waiting)
    }

    /** To the player's own phone, once an admin has gone through some of their chores. */
    fun decided(approved: List<String>, points: Int, turnedDown: List<String>): PushMessage? = when {
        approved.isEmpty() && turnedDown.isEmpty() -> null
        turnedDown.isEmpty() -> PushMessage(kind = PushMessage.DECIDED, title = "Approved! +$points points", body = list(approved))
        approved.isEmpty() -> PushMessage(kind = PushMessage.DECIDED, title = "Not approved: ${list(turnedDown)}", body = "You can do it again today.")
        else -> PushMessage(kind = PushMessage.DECIDED, title = "Approved! +$points points",
            body = "${list(approved)}. Not approved: ${list(turnedDown)}.")
    }

    /** "Dishes", "Dishes and Trash", "Dishes, Trash and Feed the dog". */
    internal fun list(names: List<String>): String = when (names.size) {
        0 -> ""
        1 -> names[0]
        else -> names.dropLast(1).joinToString(", ") + " and " + names.last()
    }
}
