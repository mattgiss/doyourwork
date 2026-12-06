package com.doyourwork.app

import com.doyourwork.app.model.ChoreLog
import com.doyourwork.app.model.Player
import com.doyourwork.app.sync.FamilyKeys
import com.doyourwork.app.sync.MemoryRelay
import com.doyourwork.app.sync.MemorySessionStore
import com.doyourwork.app.sync.Push
import com.doyourwork.app.sync.PushMessage
import com.doyourwork.app.sync.Relay
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same cases as the iOS app's PushTests.swift. */
class PushTest {
    private val mom = Player("1", "mom", isAdmin = true, plays = false)
    private val riley = Player("2", "riley")
    private val dad = Player("3", "dad", isAdmin = true)
    private val members = listOf(mom, riley, dad)

    @Test fun whoApproves() {
        assertTrue("a shared phone approves", Push.isApprover(null, members))
        assertTrue(Push.isApprover("1", members))
        assertFalse("a kid's own phone doesn't", Push.isApprover("2", members))
        assertFalse("someone no longer in the family", Push.isApprover("9", members))
    }

    @Test fun tagsAreHiddenAndPerFamily() {
        val keys = FamilyKeys.generate(); val other = FamilyKeys.generate()
        assertEquals(listOf(Push.approversTag(keys)), Push.tags(keys, null, members))
        assertEquals(listOf(Push.playerTag(keys, "2")), Push.tags(keys, "2", members))
        assertEquals("an admin who plays hears both", listOf(Push.approversTag(keys), Push.playerTag(keys, "3")), Push.tags(keys, "3", members))
        assertNotEquals(Push.approversTag(keys), Push.approversTag(other))
        assertFalse(Push.playerTag(keys, "2").contains("player"))
    }

    @Test fun badgeCountsWaitingChoresOnApproverPhonesOnly() {
        val logs = listOf("pending", "approved", "pending", "rejected").mapIndexed { i, s ->
            ChoreLog("$i", null, "2", "riley", "c", "c", 5, 5, s, 0L)
        }
        assertEquals(2, Push.badgeCount(logs, approver = true))
        assertEquals(0, Push.badgeCount(logs, approver = false))
    }

    @Test fun words() {
        assertEquals(PushMessage(kind = "submitted", title = "Riley sent Dishes", body = "Waiting for approval.", badge = 1),
            Push.submitted("Riley", listOf("Dishes"), 1))
        assertEquals("Dishes, Trash and Feed the dog. Waiting for approval.", Push.submitted("Riley", listOf("Dishes", "Trash", "Feed the dog"), 4).body)
        assertEquals("Riley sent 2 chores", Push.submitted("Riley", listOf("Dishes", "Trash"), 2).title)
        assertNull(Push.decided(emptyList(), 0, emptyList()))
        assertEquals("Approved! +18 points", Push.decided(listOf("Dishes", "Trash"), 18, emptyList())?.title)
        assertEquals("Dishes and Trash", Push.decided(listOf("Dishes", "Trash"), 18, emptyList())?.body)
        assertEquals("Not approved: Trash", Push.decided(emptyList(), 0, listOf("Trash"))?.title)
        assertEquals("Dishes. Not approved: Trash.", Push.decided(listOf("Dishes"), 8, listOf("Trash"))?.body)
    }

    @Test fun sealedOnlyOpensForTheFamilyAndNotAsARecord() {
        val keys = FamilyKeys.generate()
        val m = Push.submitted("Riley", listOf("Dishes"), 3)
        val sealed = Push.seal(m, keys)
        assertFalse(sealed.contains("Riley"))
        assertEquals(m, Push.open(sealed, keys))
        assertTrue(runCatching { Push.open(sealed, FamilyKeys.generate()) }.isFailure)
        assertTrue("a push can't pass for a record", runCatching { keys.open(sealed, "log", "msg") }.isFailure)
    }

    @Test fun readsWhatTheIPhoneWrites() {
        // JSONEncoder leaves nil fields out; the same message from Push.swift.
        val fromIos = """{"v":1,"kind":"decided","title":"Approved! +8 points","body":"Dishes"}"""
        val json = Json { ignoreUnknownKeys = true }
        assertEquals(Push.decided(listOf("Dishes"), 8, emptyList()), json.decodeFromString(PushMessage.serializer(), fromIos))
    }

    @Test fun relayDeliversToTheRightPhones() {
        val server = MemoryRelay(); val keys = FamilyKeys.generate()
        fun phone() = Relay(keys, MemorySessionStore(), MemoryRelay.CONFIG, http = server)
        val kid = phone(); val shared = phone(); val parent = phone()
        kid.createHousehold()
        for (p in listOf(shared, parent)) assertTrue(p.join(kid.makeJoinCode().first))
        kid.setPushToken("fcm", "kid-token", false, Push.tags(keys, "2", members))
        shared.setPushToken("fcm", "shared-token", false, Push.tags(keys, null, members))
        parent.setPushToken("apns", "parent-token", true, Push.tags(keys, "1", members))

        kid.push(Push.submitted("Riley", listOf("Dishes"), 1), listOf(Push.approversTag(keys)))
        parent.push(Push.decided(listOf("Dishes"), 8, emptyList())!!, listOf(Push.playerTag(keys, "2")))
        parent.push(PushMessage(kind = PushMessage.BADGE, badge = 0), listOf(Push.approversTag(keys)))
        val d = server.takeDeliveries()
        assertEquals(listOf(listOf("parent-token", "shared-token"), listOf("kid-token"), listOf("shared-token")), d.map { it.tokens })
        assertEquals(listOf(true, true, false), d.map { it.alert })
        assertEquals("Approved! +8 points", Push.open(d[1].sealed, keys).title)

        shared.setPushToken("fcm", null, false, emptyList())
        kid.removeDevice(parent.userId())
        kid.push(Push.submitted("Riley", listOf("Trash"), 2), listOf(Push.approversTag(keys)))
        assertEquals(listOf(emptyList<String>()), server.takeDeliveries().map { it.tokens })
    }
}
