# DOYOURWORK: App Store header and search-results art

Rebuild everything with:

    /Users/cyberdeck/Projects/doyourwork-games/.venv/bin/python make_art.py

The script reads from the repo and writes only into this folder. It exits with an error if any text would sit outside the canvas, run into the phone, or crowd the icon row. Chips shrink rather than wrap.

| File | Size | App Store Connect slot |
|---|---|---|
| `header-5244x2950.png` | 5244 × 2950 | Creative assets → Header |
| `header-3840x1646.png` | 3840 × 1646 | Creative assets → Header |
| `header-5244x2950-crop-check.png` | 5244 × 2950 | Not for upload: the header with Apple's measured crops drawn on |
| `search-3840x2560.png` | 3840 × 2560 | Creative assets → Search Results |
| `search-1920x1280.png` | 1920 × 1280 | Creative assets → Search Results (scaled from the 3840) |

I checked all four by eye at full size and in close crops. No text wraps or is cut off.

## Sources

- **Device screens:** `android/PlayStore/screenshots/phone/` (1080 × 1920, no status bar):
  - Header: three cards, each cut from one screen's busiest band (found by scanning for colour edges). The main card is the three player tiles from `01-scoreboard` (rows 318–708). The dim side cards are the level header from `03-pick-chores` (rows 0–396) and one approval row from `06-approvals` (rows 888–1212).
  - Search results: `01-scoreboard`.
  - The iOS App Store set isn't in the repo. CI makes it (`testAppStoreScreenshots` in `ios/DOYOURWORKUITests`) and keeps it only as a GitHub Actions artifact. I didn't download it, because the brief said not to contact outside services. The two sets are the same six screens, so swapping in iPhone captures later only means changing `SHOTS` (iPhone shots have a status bar to paint over first; see `crop_status_bar` in the games' `mockups.py`).
  - **One edit to a screen:** the scoreboard capture prints "Version 0.9.0" under the 30-day grid, but the app is 1.7. The script paints that label out in the screen's own black. Nothing else on any screen is changed.
- **Font:** `fonts/SchibstedGrotesk-Black.ttf`, the font the site and app use.
- **Colours:** black background (`pages.css --bg`) with a faint red glow, like the games' art. Red is `#D90015` (`--h1`); the badges use `#E2751C` (`--h4`). The highlight colour is a warm yellow, `#ECB028`, taken from the bottom of the icon's red-to-yellow gradient, so the hook matches the icon.
- **Icon:** `ios/DOYOURWORK/Assets.xcassets/AppIcon.appiconset/icon-1024.png`. The icon is a black square, so on black it had no edge. I added a thin grey rim on this art only.
- **Layout:** the approved games art (`search_results.py`, `headers.py` and `mockups.py` on `store-art-black-look`). The header was rebuilt to Apple's real crop, which the coordinator measured in App Store Connect's Preview at 5244 × 2950:
  - iPhone shows x 27–73% / y 8–60%.
  - iPad shows y 14–57%.
  - The folded Duo shows x 13–87% / y 13–60%.
  - The band every device shows is **x 32–68% / y 22–55%**.

  Both header sizes use the same fractions. Inside the band are only the hook (top of the band, y 22–28%) and the main scoreboard card (y 29–53.5%, as wide as the band allows). The dimmed, tilted side cards sit outside the band as decoration for iPad and Duo. The picture fades to plain black from about 56% to 60%. The script fails if the hook or main card leaves the band. The search art has a hook on the left, chips under it, and a phone tilted −7° on the right running off the bottom, with the icon and name at the bottom left.
- **Names on the art:** sockninja, broomrider and dishwizard. They are the made-up demo family in both screenshot sets (SUBMISSION.md says so; "pat" is the demo admin and isn't visible on this art). No real names or personal details appear.

## Text and why

**Search results hook** (three lines; the first two white, the third yellow):

> Chores,
> with a
> **scoreboard.**

The whole pitch in three words. It reads in under a second at thumbnail size and says what sets this app apart from to-do-style chore apps: there's a winner. It uses the same pattern as the approved "Snake, with power-ups." for Eat the Prey, so Matthew's apps read as one family. It also echoes the store name, "Chore Scoreboard", so search users see the subtitle backed up.

**Chips:** `25 min a day` · `Weekly winner` · `No ads`

- *25 min a day* is the app's own promise ("25 minutes a day. That's it."). It tells parents this isn't a giant chore system.
- *Weekly winner* is the hook for kids: the leaderboard has a payoff.
- *No ads* is the trust signal for a family app, and it's true (no ads, no tracking, no in-app purchases).

I didn't use "Private by design". It's the app's best point, but too long for a chip and too abstract at a glance. It belongs in screenshot 2's caption (below).

**Badges:** `+8 pts` and `+25 pts`, flying off the phone. They show points at a glance and match real point values on the approvals screen (8 and 25 points). They cover no name or number on the screen.

**Header line:** "Who's winning" (white) "this week?" (yellow). A question pulls the eye more than a statement, and it points straight at the ranked tiles under it. I cut "at chores" so the line could be set big in a band this short: it fills about 92% of the band's width at 5244 and about 88% at 3840, where the band's height is the limit.

## Concerns about this art

1. **Upscaled source.** The Play screenshots are 1080 × 1920. The search phone is about 1.36×. The header's main card is about 1.75× at 5244 and 1.13× at 3840. They look clean in crops (the UI is flat colour and bold type), but fresh 1320 × 2868 iPhone captures would be sharper. Re-render with those once you have them.
2. **Android screens on Apple art.** The UI is near-identical on both platforms and there's no status bar or navigation chrome. Still, if Apple review or Matthew wants iPhone pixels on iOS art, swap the source as described above.
3. **Side cards are clipped on purpose.** On the header, the main card overlaps the dim side cards, so their text is cut off ("Rena…", "…rd emptied the"). They're decoration outside the safe band, the same treatment as the games' fanned screens.
4. **The scoreboard still says "Sound on".** I couldn't find that string in the current Android or iOS source, so it may be stale like the version label. I left it alone, because it's small and harmless.

## Critique of the existing store screenshots

### Both sets: no captions at all

Both sets are raw screenshots with no captions:

- **Play:** `android/PlayStore/screenshots/` (phone, 7-inch and 10-inch tablet).
- **App Store:** the CI `testAppStoreScreenshots` run saves plain `XCUIScreen` captures. I didn't see the rendered iOS files.

This is the biggest weakness. In App Store search, the first three screenshots are the ad, and right now they're grey-on-black UI text that nobody can read at thumbnail size. The games' sets show the fix: a two-line caption (white, then gold) over a framed screen.

### Order

Slot 2 is `02-private-by-design`: the first-run welcome screen, which is mostly grey paragraph text. It's the weakest picture in the set, and it's in the second slot.

Suggested order (the first three show in search): **scoreboard → pick chores → approvals**, then today's card, your own chores, and private by design.

### Wrapped, cut-off or stale text (Play set, checked by eye)

- **`05-your-own-chores` (phone):** chore names are cut off inside their fields: "tidy the playr" and "clean out the" (the fridge). This breaks the no-cut-off-text rule. Widen the fields or use shorter demo chores.
- **`06-approvals` (phone):**
  - The fourth row wraps "Worth 10 points. Approve" / "it?", leaving an orphaned "it?".
  - The fifth row is sliced by the bottom edge ("Dishwizard switched…").
- **`04-todays-card`:** says "The puzzle opens once you send your card." The games moved out of the app: `AppViewModel.kt` notes that "the puzzle and snake" moved "to apps of their own". So the screenshot advertises a feature that's gone.
- **Tablet `01-scoreboard` / `04-todays-card`:** the right pane shows a "Play level 1 · 60 minutes left today" button. That's the same removed games feature.
- **Every scoreboard shot:**
  - Prints "Version 0.9.0". The app is 1.7.
  - Shows dishwizard on "0 pts" in third place. A zero is a flat note on the hero screen, even if points are weekly and the 15/30 days below are a different measure. Give the demo player some points.
- **Tablet `03-pick-chores`:** the last row ("scrub toilet") is cut by the bottom bar. That's a normal scroll edge, but it looks untidy.
- **Tablet `02-private-by-design` (10-inch):** small text in a sea of black. At store size it reads as an empty screen.
- **`graphics/feature-graphic.png`:**
  - The inset phone shows "Version 0.7.1" and the old "The puzzle opens…" card.
  - "dishwizard" is clipped at the phone's edge.
  - The tagline wraps to leave "household." alone on its own line.

Retaking the Play screenshots (`android/PlayStore/take-screenshots.sh`) would fix the stale puzzle and games text if the current build no longer shows it. They were last committed in `1798adb`.

### Suggested captions (two lines: white, then yellow; no full stops; for the six screens)

| # | Screen | Caption |
|---|---|---|
| 1 | Scoreboard | **Chores, with a** / **scoreboard** (or "Who's winning" / "this week?") |
| 2 | Pick chores | **Pick 25 minutes** / **Tap to fill the rest** |
| 3 | Approvals | **Parents say yes** / **Points land** |
| 4 | Today's card | **Check it off** / **Send it in** |
| 5 | Your own chores | **Say your chores** / **It sorts the list** |
| 6 | Private by design | **No accounts, no ads** / **Only your family sees it** |

Each line is about 20 characters, short enough to set big at 1320 px wide without wrapping. Check each one by eye after rendering, as the games' `text_check` does.

I didn't regenerate any screenshots, change the repo, or touch App Store Connect or Play Console.
