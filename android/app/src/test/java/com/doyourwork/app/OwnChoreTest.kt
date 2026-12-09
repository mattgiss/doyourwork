package com.doyourwork.app

import com.doyourwork.app.engine.ChoreIntake
import com.doyourwork.app.model.Chore
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** A chore a player adds for themself. The same cases as the iOS core's OwnChoreTests. */
class OwnChoreTest {
    private val json = Json { ignoreUnknownKeys = true }

    @Test fun familyChoresAreForEveryoneAndOwnChoresForTheirOwner() {
        val shared = ChoreIntake.make("dishes", 10)
        val own = ChoreIntake.make("piano practice", 20).copy(owner = "p1")
        assertTrue(shared.isFor("p1")); assertTrue(shared.isFor("p2"))
        assertTrue(own.isFor("p1")); assertFalse(own.isFor("p2"))
    }

    @Test fun anOwnerSurvivesSavingAndAnOlderChoreHasNone() {
        val own = ChoreIntake.make("piano practice", 20).copy(owner = "p1")
        assertEquals(own, json.decodeFromString<Chore>(json.encodeToString(Chore.serializer(), own)))
        val older = """{"id":"dishes","name":"dishes","cat":"kitchen","pts":25,"tiers":[10,15,20],"tierDays":[0,3,7]}"""
        assertNull(json.decodeFromString<Chore>(older).owner)
    }

    @Test fun readsTheOwnerAsTheIPhoneWritesIt() {
        val fromIos = """{"id":"piano-practice","name":"piano practice","cat":"other","pts":50,"tiers":[20,25,25],"tierDays":[0,3,7],"owner":"p1"}"""
        assertEquals("p1", json.decodeFromString<Chore>(fromIos).owner)
    }
}
