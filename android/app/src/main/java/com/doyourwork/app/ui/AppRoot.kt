package com.doyourwork.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import com.doyourwork.app.model.Player
import kotlinx.coroutines.launch
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.res.painterResource
import com.doyourwork.app.R
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.width

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.remember
import com.doyourwork.app.widget.WidgetWriter
import androidx.compose.runtime.CompositionLocalProvider
import com.doyourwork.app.AppViewModel

/** Two panes need at least this much room for the list and for what opens beside it. */
private val MinPane = 300.dp
/** Wide enough for the list; any wider and it only pushes the names away from the numbers. */
private val MaxListPane = 420.dp
/** Rows stretched across a tablet are hard to read; keep the open screen column-width. */
private val MaxDetailPane = 640.dp

/**
 * How wide the list pane is beside the open screen: a little over a third of the width, within
 * limits, as on an iPad. An unfolded foldable is laid out as a small tablet like any other, not
 * split at its fold.
 */
fun listPaneWidth(window: Dp): Dp = (window * 0.36f).coerceIn(MinPane, MaxListPane)

/** The pages a layout swipes between: all three on a phone, or the two beside the family pane. */
fun pagesFor(twoPane: Boolean): List<String> = if (twoPane) listOf("feed", "settings") else listOf("family", "feed", "settings")

/** A foldable phone (it has a hinge sensor), folded or open: the tabs go in [SideRail]. */
fun isFoldable(context: android.content.Context): Boolean =
    context.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_SENSOR_HINGE_ANGLE)

/** Dares need each phone to be someone's: only a linked phone that knows whose it is has them. */
fun canDare(linked: Boolean, me: String?, players: List<Player>): Boolean = linked && players.any { it.id == me }

/** The profile's "Dare": when you can dare, and not on your own profile. */
fun daresFromProfile(linked: Boolean, me: String?, players: List<Player>, profileId: String): Boolean =
    canDare(linked, me, players) && me != profileId

/** The profile's "Photo and border": your own on your own phone, or anyone's on a phone that isn't someone's. */
fun editsLookFromProfile(linked: Boolean, me: String?, profileId: String): Boolean = !linked || me == null || me == profileId

private val TAB_PAGES = mapOf(
    "family" to TabPage("family", "Family") { painterResource(R.drawable.ic_tab_family) },
    "feed" to TabPage("feed", "Feed") { painterResource(R.drawable.ic_tab_feed) },
    "settings" to TabPage("settings", "Settings") { rememberVectorPainter(Icons.Filled.Settings) },
)

/**
 * The whole app (docs/design/whiteboard-redesign.md): the heading, and three pages swiped between
 * (family · feed · settings) under a floating tab bar. Tapping a family tile opens that person's
 * profile over the pages. Once there's room for two panes, family stays on the left and the right
 * pane swipes between feed and settings, or shows the profile. Admin changes sit where they belong (approving on a profile or in the feed, people on
 * profiles and the family page, the rest in settings), all behind one [AdminGate].
 * Kept apart from the activity so it can be drawn without the activity's sync loop.
 */
@Composable
fun AppRoot(vm: AppViewModel) {
    val logs by vm.store.logs.collectAsState()
    val family by vm.store.family.collectAsState()
    val syncedOnce by vm.syncedOnce.collectAsState()
    val linked by vm.relayLinked.collectAsState()
    val notice by vm.notice.collectAsState()
    notice?.let { m ->
        androidx.compose.material3.AlertDialog(onDismissRequest = { vm.notice.value = null }, text = { Text(m) },
            confirmButton = { androidx.compose.material3.TextButton(onClick = { vm.notice.value = null }) { Text("OK") } })
    }
    val players = family.players
    val cards by vm.store.cards.collectAsState()
    val syncStatus by vm.syncStatus.collectAsState()
    val shared by vm.store.state.collectAsState()
    val me by vm.store.me.collectAsState()
    // Saved state, so fold/unfold, a theme change and process death land on the same screen.
    var page by rememberSaveable { mutableStateOf("family") }
    /** Whose profile is open, if anyone's. */
    var profileId by rememberSaveable { mutableStateOf<String?>(null) }
    /** Whose photo and border settings shows: picked there or from a profile; null falls back to whose phone this is. */
    var personId by rememberSaveable { mutableStateOf<String?>(null) }
    /** "Switch person" was tapped in settings: ask whose profile, even on a phone that's someone's. */
    var choosing by rememberSaveable { mutableStateOf(false) }
    val person = if (choosing) null else players.firstOrNull { it.id == (personId ?: me) }
    val profile = players.firstOrNull { it.id == profileId }

    val scope = rememberCoroutineScope()
    // A foldable, folded or open: the heading and the tab bar give way to a rail down the side.
    val context = androidx.compose.ui.platform.LocalContext.current
    val rail = remember { isFoldable(context) }

    // Transparent over the backdrop (the wash shows through in glass), still setting the text colour for everything inside.
    Surface(Modifier.fillMaxSize().appBackdrop(), color = androidx.compose.ui.graphics.Color.Transparent, contentColor = MaterialTheme.colorScheme.onBackground) {
        if (!family.isSetUp) {
            Box(Modifier.fillMaxSize().safeDrawingPadding()) {
                // Only a phone that just joined a family waits for it; an unlinked one has nothing to wait for.
                if (linked && !syncedOnce) WaitingForFamily(vm, syncStatus) else SetupScreen(vm)
            }
            return@Surface
        }
        AdminGate(vm) {
        BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))) {
            // Two panes whenever both fit. The Z Fold 7's inner screen is about 750dp by 830dp, so
            // it gets two panes whichever way up it's held; its cover screen and other phones don't.
            val windowWidth = maxWidth
            val twoPane = windowWidth >= MinPane * 2
            val names = pagesFor(twoPane)
            val pager = key(twoPane) { rememberPagerState(initialPage = names.indexOf(page).coerceAtLeast(0)) { names.size } }
            LaunchedEffect(pager, names) { snapshotFlow { pager.currentPage }.collect { page = names[it] } }
            fun go(name: String) { names.indexOf(name).takeIf { it >= 0 }?.let { scope.launch { pager.animateScrollToPage(it) } } }
            val openProfile = { p: Player -> profileId = p.id }

            BackHandler(enabled = profile != null || pager.currentPage != 0) {
                when {
                    profile != null -> profileId = null
                    else -> scope.launch { pager.animateScrollToPage(0) }
                }
            }

            val familyPage = @Composable { m: Modifier ->
                FamilyPage(vm, players, logs, me, profile?.id.takeIf { twoPane }, onPick = openProfile, modifier = m)
            }
            val tabs = names.map { TAB_PAGES.getValue(it) }
            // The rail's tabs: picking one closes any open profile and goes to that page.
            val sideRail = @Composable {
                SideRail(tabs, pager.currentPage, onPick = { profileId = null; scope.launch { pager.animateScrollToPage(it) } },
                    modifier = Modifier.fillMaxHeight())
            }
            val pages = @Composable { m: Modifier ->
                Box(m) {
                    CompositionLocalProvider(LocalPageBottom provides if (rail) 0.dp else TabBarRoom) {
                        HorizontalPager(pager, Modifier.fillMaxSize(), key = { names[it] }) { i ->
                            when (names[i]) {
                                "family" -> familyPage(Modifier)
                                "feed" -> FeedPage(vm, players, logs, shared, me)
                                else -> SettingsPage(vm, person, players, logs, shared, syncStatus,
                                    onPick = { personId = it.id; choosing = false }, onSwitch = { choosing = true })
                            }
                        }
                    }
                    if (!rail) TabBar(tabs, pager.currentPage, onPick = { scope.launch { pager.animateScrollToPage(it) } },
                        modifier = Modifier.align(Alignment.BottomCenter))
                }
            }
            // Someone's profile, with the ways out of it. A fresh screen per person, so one kid's
            // half-picked card doesn't carry over to the next.
            val profileView = @Composable { p: Player ->
                key(p.id) {
                    PlayerScreen(vm, p, logs, cards, null, onBack = { profileId = null },
                        canDare = daresFromProfile(linked, me, players, p.id),
                        onEditLook = if (editsLookFromProfile(linked, me, p.id)) ({
                            personId = p.id; choosing = false; profileId = null; go("settings")
                        }) else null)
                }
            }
            if (twoPane) {
                // The heading runs across the top of both panes, so the family and what's beside it
                // start at the same height.
                Column(Modifier.fillMaxSize().statusBarsPadding()) {
                if (!rail) Heading()
                Row(Modifier.weight(1f)) {
                    familyPage(Modifier.width(listPaneWidth(windowWidth)).fillMaxHeight())
                    VerticalDivider()
                    BoxWithConstraints(Modifier.weight(1f).fillMaxHeight()) {
                        // Rows stretched across a big tablet are hard to read: keep the open screen column-width.
                        val inset = ((maxWidth - MaxDetailPane) / 2).coerceAtLeast(0.dp)
                        when {
                            profile != null -> Box(Modifier.fillMaxSize().padding(horizontal = inset)) { profileView(profile) }
                            else -> pages(Modifier.fillMaxSize().padding(horizontal = inset))
                        }
                    }
                    if (rail) sideRail()
                }
                }
            } else if (profile != null) {
                // Pushed over the pages, and the tab bar goes with them; the rail stays.
                Row(Modifier.fillMaxSize().statusBarsPadding()) {
                    Box(Modifier.weight(1f)) { profileView(profile) }
                    if (rail) sideRail()
                }
            } else {
                Row(Modifier.fillMaxSize().statusBarsPadding()) {
                    Column(Modifier.weight(1f)) {
                        if (!rail) Heading()
                        pages(Modifier.weight(1f))
                    }
                    if (rail) sideRail()
                }
            }
        }
        }
    }
}
