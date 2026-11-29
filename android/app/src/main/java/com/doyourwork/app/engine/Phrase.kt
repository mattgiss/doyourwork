package com.doyourwork.app.engine

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Plain-English sentences about chores, so the app talks like a person: "Sam emptied the kids
 * bathroom trash today." Chore names are written as instructions ("empty kids bathroom trash"),
 * so the first word is put in the past tense. The same rules as iOS's Phrase.swift.
 */
object Phrase {
    private val irregular = mapOf(
        "bring" to "brought", "buy" to "bought", "do" to "did", "feed" to "fed", "get" to "got", "give" to "gave",
        "go" to "went", "hang" to "hung", "lay" to "laid", "leave" to "left", "make" to "made", "put" to "put",
        "read" to "read", "ride" to "rode", "run" to "ran", "set" to "set", "shut" to "shut", "sweep" to "swept",
        "take" to "took", "throw" to "threw", "write" to "wrote", "sit" to "sat", "spin" to "spun", "hide" to "hid",
        "beat" to "beat", "sell" to "sold", "tell" to "told", "find" to "found", "hold" to "held", "keep" to "kept",
        "cut" to "cut", "shake" to "shook", "wring" to "wrung", "split" to "split", "spread" to "spread", "dig" to "dug", "hit" to "hit", "let" to "let",
        "blow" to "blew", "grow" to "grew", "draw" to "drew", "fly" to "flew", "drive" to "drove", "eat" to "ate", "break" to "broke",
        "wake" to "woke", "wear" to "wore", "send" to "sent", "lend" to "lent", "spend" to "spent", "build" to "built", "bend" to "bent",
        "stick" to "stuck", "teach" to "taught", "catch" to "caught", "pay" to "paid", "wind" to "wound", "freeze" to "froze",
    )
    /** Short verbs that double their last letter: scrub → scrubbed. */
    private val doubles = setOf("scrub", "mop", "wrap", "chop", "prep", "drop", "plan", "stir", "pat", "rub", "tap", "trim", "stop", "dip", "plug", "pop", "tug", "hug", "jog",
        // Irregular in the past (put → put), but doubled before -ing: putting.
        "put", "cut", "get", "set", "sit", "run", "shut", "spin", "dig", "hit", "let")

    /** "empty" → "emptied", "sweep" → "swept", "wipe" → "wiped", "scrub" → "scrubbed". */
    fun past(verb: String): String {
        val v = verb.lowercase(Locale.ROOT)
        irregular[v]?.let { return keepCase(verb, it) }
        val out = when {
            v in doubles -> v + v.last() + "ed"
            v.endsWith("e") -> v + "d"
            v.length > 1 && v.endsWith("y") && v[v.length - 2] !in "aeiou" -> v.dropLast(1) + "ied"
            else -> v + "ed"
        }
        return keepCase(verb, out)
    }

    private fun keepCase(original: String, word: String) =
        if (original.firstOrNull()?.isUpperCase() == true) word.replaceFirstChar { it.uppercase() } else word

    /** Words that start a chore name but aren't something you do ("trash out", "dishes"). */
    private val notVerbs = setOf("the", "a", "an", "my", "your", "all", "dishes", "laundry", "trash", "bed", "room", "homework")

    /** Words after which "the" would read wrong: "feed the fish" yes, "empty the kids trash" yes, "take out the trash" no. */
    private val noArticleAfter = setOf("out", "up", "down", "off", "away", "in", "on", "over", "around", "the", "a", "an", "my", "your", "his", "her", "their", "our", "all", "some", "every", "and", "or", "with", "to", "for", "at", "from", "into", "of")

    /**
     * A chore name as a verb and what follows it, with "the" put in where it reads right:
     * "empty kids trash" → ("empty", ["the", "kids", "trash"]). Null when the name doesn't start
     * with a verb ("dishes"), so it's said as it is.
     */
    private fun verbAndRest(chore: String): Pair<String, List<String>>? {
        val words = chore.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return null
        val first = words[0]
        if (first.lowercase(Locale.ROOT) in notVerbs || !first.all { it.isLetter() || it == '\'' }) return null
        val rest = words.drop(1)
        val article = rest.isNotEmpty() && rest[0].lowercase(Locale.ROOT) !in noArticleAfter && !rest[0][0].isDigit()
        return first to (if (article) listOf("the") else emptyList()) + rest
    }

    /**
     * A second verb joined by "and" changes like the first: "fold and put away laundry" →
     * "folding and putting away laundry".
     */
    private fun andVerb(rest: List<String>, change: (String) -> String): List<String> {
        if (rest.size < 2 || rest[0].lowercase(Locale.ROOT) != "and") return rest
        val second = rest[1]
        if (second.lowercase(Locale.ROOT) in notVerbs || !second.all { it.isLetter() || it == '\'' }) return rest
        return listOf(rest[0], change(second)) + rest.drop(2)
    }

    /**
     * What someone did, as the second half of a sentence: "emptied the kids bathroom trash". A name
     * that doesn't start with a verb is said as it is: "did dishes".
     */
    fun did(chore: String): String {
        if (chore.isBlank()) return "did a chore"
        val (verb, rest) = verbAndRest(chore) ?: return "did ${chore.trim()}"
        return (listOf(past(verb)) + andVerb(rest, ::past)).joinToString(" ")
    }

    /** "blow" → "blowing", "make" → "making", "tie" → "tying", "scrub" → "scrubbing", "see" → "seeing". */
    fun ing(verb: String): String {
        val v = verb.lowercase(Locale.ROOT)
        val out = when {
            v in doubles -> v + v.last() + "ing"
            v.endsWith("ie") -> v.dropLast(2) + "ying"
            v.endsWith("e") && !(v.endsWith("ee") || v.endsWith("oe") || v.endsWith("ye")) -> v.dropLast(1) + "ing"
            else -> v + "ing"
        }
        return keepCase(verb, out)
    }

    /**
     * What someone is doing, as the second half of a sentence: "is blowing the leaves". A name that
     * doesn't start with a verb: "is doing dishes".
     */
    fun doing(chore: String): String {
        if (chore.isBlank()) return "is doing a chore"
        val (verb, rest) = verbAndRest(chore) ?: return "is doing ${chore.trim()}"
        return (listOf("is", ing(verb)) + andVerb(rest, ::ing)).joinToString(" ")
    }

    /** "Push is blowing the leaves today." */
    fun doingSentence(name: String, chore: String) = "${name.replaceFirstChar { it.uppercase() }} ${doing(chore)} today."

    /** The chore as it's said after "to": "load dishwasher" → "load the dishwasher"; "dishes" → "do dishes". */
    fun toDo(chore: String): String {
        if (chore.isBlank()) return "do a chore"
        val (verb, rest) = verbAndRest(chore) ?: return "do ${chore.trim()}"
        return (listOf(verb) + rest).joinToString(" ")
    }

    /** "today", "yesterday", or "on Thursday" within the week, else "on Nov 12". */
    fun whenDone(day: LocalDate, today: LocalDate): String = when (day) {
        today -> "today"
        today.minusDays(1) -> "yesterday"
        else -> if (day.isAfter(today.minusDays(7))) "on " + day.format(DateTimeFormatter.ofPattern("EEEE", Locale.US))
        else "on " + day.format(DateTimeFormatter.ofPattern("MMM d", Locale.US))
    }

    /** "Sam emptied the kids bathroom trash today." */
    fun sentence(name: String, chore: String, day: LocalDate, today: LocalDate) =
        "${name.replaceFirstChar { it.uppercase() }} ${did(chore)} ${whenDone(day, today)}."

    /** "1 chore", "3 chores"; "1 minute", "25 minutes". */
    fun count(n: Int, word: String) = "$n $word${if (n == 1) "" else "s"}"
}
