package com.doyourwork.app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.doyourwork.app.data.KeystoreRelayVault
import com.doyourwork.app.data.Store
import com.doyourwork.app.sync.Push
import com.doyourwork.app.sync.PushMessage
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * Pushes from the family's other phones (docs/design/approval-push.md). Google hands over only the
 * words sealed with the family key ("m"); they're opened here with this phone's keys, and shown
 * if they're for showing. If they can't be opened (this phone left the family, say), nothing shows.
 */
class PushService : FirebaseMessagingService() {
    override fun onNewToken(token: String) { PushCenter.newToken(applicationContext, token) }

    override fun onMessageReceived(message: RemoteMessage) {
        val sealed = message.data["m"] ?: return
        val keys = KeystoreRelayVault(applicationContext).loadKeys() ?: return
        val m = runCatching { Push.open(sealed, keys) }.getOrNull() ?: return
        show(applicationContext, m)
        // The app, if it's running, catches up with the server.
        arrived.tryEmit(Unit)
    }

    companion object {
        /** A push came in: the app syncs, if it's open. */
        val arrived = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
        /** The latest token Google gave, until the app sends it. */
        val token = MutableStateFlow<String?>(null)

        private const val CHANNEL = "family"
        /** One notification per player for what they sent, and one for news about this phone's own chores. */
        private const val SENT_TAG = "sent"
        private const val NEWS_ID = 10

        /** Takes down the "Riley sent Dishes" notifications, leaving the reminders and news. */
        fun clearSent(context: Context) {
            val nm = context.getSystemService(NotificationManager::class.java)
            for (n in nm.activeNotifications) if (n.tag == SENT_TAG) nm.cancel(n.tag, n.id)
        }

        fun show(context: Context, m: PushMessage) {
            val store = Store(context)
            val approver = Push.isApprover(store.me.value, store.family.value.members)
            val nm = NotificationManagerCompat.from(context)
            // Nothing waiting any more: what's still showing about sent chores is out of date.
            if (m.badge == 0 && approver) clearSent(context)
            if (!m.isAlert) return
            if (ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "From the family", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Chores sent for approval, and chores approved or not."
                    setShowBadge(true)
                })
            val open = PendingIntent.getActivity(context, 1,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val n = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(m.title)
                .setContentText(m.body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(m.body))
                .setContentIntent(open)
                .setAutoCancel(true)
                // The launcher's dot shows how many are waiting, where it shows a number.
                .apply { m.badge?.let { setNumber(it) } }
                .build()
            if (m.kind == PushMessage.SUBMITTED) nm.notify(SENT_TAG, (m.title ?: "").hashCode(), n) else nm.notify(NEWS_ID, n)
        }
    }
}
