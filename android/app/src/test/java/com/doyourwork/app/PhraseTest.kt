package com.doyourwork.app

import com.doyourwork.app.engine.Phrase
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate

/** The same cases as iOS's PhraseTests, so both apps say the same thing. */
class PhraseTest {
    private val today = LocalDate.of(2026, 11, 14)

    @Test fun choresReadAsThingsSomeoneDid() {
        val cases = mapOf(
            "empty kids bathroom trash" to "emptied the kids bathroom trash",
            "sweep kitchen floor" to "swept the kitchen floor",
            "wipe kitchen counters" to "wiped the kitchen counters",
            "load dishwasher" to "loaded the dishwasher",
            "feed the fish" to "fed the fish",
            "take out the trash" to "took out the trash",
            "fold and put away laundry" to "folded and put away laundry",
            "start a load of laundry" to "started a load of laundry",
            "scrub toilet" to "scrubbed the toilet",
            "tidy room" to "tidied the room",
            "make bed" to "made the bed",
            "mop" to "mopped",
            "dishes" to "did dishes",
            "Vacuum stairs" to "Vacuumed the stairs",
        )
        for ((chore, said) in cases) assertEquals(chore, said, Phrase.did(chore))
        assertEquals("blew the leaves", Phrase.did("blow leaves"))
        assertEquals("broke down boxes", Phrase.did("break down boxes"))
    }

    @Test fun aWholeSentence() {
        assertEquals("Sam emptied the kids bathroom trash today.", Phrase.sentence("Sam", "empty kids bathroom trash", today, today))
        assertEquals("Sam emptied the kids bathroom trash today.", Phrase.sentence("sam", "empty kids bathroom trash", today, today))
        assertEquals("Kai fed the fish yesterday.", Phrase.sentence("Kai", "feed the fish", today.minusDays(1), today))
        assertEquals("Lena swept the kitchen floor on Thursday.", Phrase.sentence("Lena", "sweep kitchen floor", LocalDate.of(2026, 11, 12), today))
        assertEquals("Lena swept the kitchen floor on Nov 2.", Phrase.sentence("Lena", "sweep kitchen floor", LocalDate.of(2026, 11, 2), today))
    }

    @Test fun choresReadAsThingsSomeoneIsDoing() {
        val verbs = mapOf("blow" to "blowing", "make" to "making", "see" to "seeing", "hoe" to "hoeing", "dye" to "dyeing",
            "tie" to "tying", "lie" to "lying", "scrub" to "scrubbing", "mop" to "mopping", "empty" to "emptying", "Vacuum" to "Vacuuming")
        for ((verb, said) in verbs) assertEquals(verb, said, Phrase.ing(verb))
        val chores = mapOf(
            "blow leaves" to "is blowing the leaves",
            "make bed" to "is making the bed",
            "scrub tub" to "is scrubbing the tub",
            "tie shoes" to "is tying the shoes",
            "dishes" to "is doing dishes",
            "fold and put away laundry" to "is folding and putting away laundry",
            "take out trash" to "is taking out trash",
        )
        for ((chore, said) in chores) assertEquals(chore, said, Phrase.doing(chore))
        assertEquals("Push is blowing the leaves today.", Phrase.doingSentence("push", "blow leaves"))
    }

    @Test fun choresAsSaidAfterTo() {
        assertEquals("load the dishwasher", Phrase.toDo("load dishwasher"))
        assertEquals("do dishes", Phrase.toDo("dishes"))
        assertEquals("take out the trash", Phrase.toDo("take out the trash"))
    }

    @Test fun counts() {
        assertEquals("1 minute", Phrase.count(1, "minute"))
        assertEquals("25 minutes", Phrase.count(25, "minute"))
    }
}
