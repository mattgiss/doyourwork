# The whiteboard redesign

A new layout for both apps, sketched on a whiteboard in November 2026: the family as photo tiles,
and four pages you swipe between instead of buttons and pushed screens. Both apps follow this
document; where it says something, both do exactly that.

## The pages

Second round (late November 2026): the chores page is gone, the footer is an iOS 27-style tab
bar, and there's a choice of dark, light or glass.

One screen with a heading at the top and **three pages** below it that you swipe sideways
between: **family · feed · settings**. The app opens on **family**. Tapping a family tile opens
that person's **profile** over the pages.

- **Heading.** "doyourwork" in Pacifico (the font the icon's lettering comes from; bundled, SIL
  Open Font License), filled with the heat gradient left to right (`#FF3B2F` → `#E2751C` →
  `#EDB82A`), with a thin underline in the theme's muted colour below it. It stays put while the
  pages move.
- **Tab bar**, floating over the bottom of the pages, as iOS 27 draws it:
  - A pill holding the three pages, each an icon over its name ("Family", "Feed", "Settings";
    icons: three people, a list, a gear). The current one sits on a **darker** bubble (the page
    background in dark, `#E6E6EB` in light, black at 28% in glass) with its icon and name in the
    theme's main colour; the others are in the text colour. Tapping one goes to that page.
  - The pill itself is **lighter** than the page: in dark, the background mixed 16% towards the
    text colour, with a faint outline and a shadow; white with a soft shadow in light; frosted
    glass in glass.
  - Nothing beside the pill: dares are made from someone's profile (see "Daring someone").
  - Pages leave room at the bottom so their last item scrolls out from under the bar.
- **Style.** Rounded tiles and cards (corner radius 18 for tiles, 22 for cards) with gaps between
  them, like iOS. Nothing touches.

### family

- The people who do chores, as tiles in a grid, in family order, **as big as the page allows**:
  one person fills it, and the tiles shrink as more join (`FamilyGrid` in the core, the same on
  Android). Every number of columns up to 6 is tried and the one giving the biggest avatars wins
  (fewer columns on a tie); a tile is never taller than 1.4 times its width. The avatar is
  min(80% of the tile's width, the tile's height − 64 − 8% of it). Once avatars would be smaller
  than 84 points, the tiles are small instead (3 across, or one per 120 points up to 6, each 1.25
  times as tall as wide) and the page scrolls. The name is 15 points times a scale, and the streak
  badge is scaled by it, where scale = avatar ÷ 110, kept between 1 and 1.8.
- A tile holds their **avatar** (below), their shown name under it, and their streak under the
  name: the DYW mark (the icon's lettering) and "×N", N being their streak in days. **Everyone
  shows a streak**, so they line up at a glance; ×0 is drawn at 40% opacity.
- Tapping a tile opens that person's **profile**.
- Below the grid, on a linked phone: "This is <name>'s phone." or, when it hasn't been set, the
  "Whose phone is this?" row of names.
- The weekly standings and the 30-day log are gone from view (the data behind them, streaks and
  points, still drives everything).

### feed

Third round (28 November 2026): dares are in the timeline, the dares screen matches the rest of the
app, and a photo can be moved and scaled before it's used.

- What everyone is doing and has done over the last 7 days, grouped under "Today",
  "Yesterday" and the weekday name. In each day, **that day's dares come first**, then (today only)
  what people are doing, then the chores sent, newest first.
- **Everything reads as a sentence** (`Phrase` in the core, the same on Android), the name in bold:
  - **Doing** (today only): every chore on a locked-in card for today that this phone knows about
    and hasn't been sent yet: "**Push** is blowing the leaves today." (`Phrase.doingSentence`: the
    chore's first word as -ing, with the same "the" rule as the past tense). Under it, "checked off,
    not sent yet" once checked, else "on today's card", in the muted colour. Cards are kept on the
    phone they're made on, so on a linked phone this shows that phone's people.
  - **Done**: every chore sent: "**Push** blew the leaves today." (`Phrase.sentence`, with "today",
    "yesterday" or "on Thursday"). Under it the time and its status: "waiting", "approved" or
    "turned down".
- A chore item: the person's avatar (small, no border) on the left, the sentence beside it, the
  second line under it. At most 100 done items.
- A **dare** item (linked phones only, since only they have dares), on the same rounded tile with a
  small bolt in the theme's main colour before the second line: the darer's avatar, then
  "**Mateo** dared **Riley** to load the dishwasher." (the chore as it's said after "to": its name
  with the same "the" rule, `Phrase.toDo`), and under that:
  - a dare from an earlier day (revealed to everyone): "landed · +G for Mateo, +D for Riley" in the
    good colour when it landed (`Engine.dareLanded`; G and D are `Engine.dareGuesserPoints` and
    `Engine.dareDoerPoints`), else "missed" in the muted colour;
  - a dare made today: only the ones **you** made are shown (everyone else's stay secret until
    tomorrow), with "secret until tomorrow" in the muted colour.
- The separate "Yesterday's dares" card is gone. The dare-landed sound still plays the first time the
  feed shows yesterday's dares when you earned points from them.
- Empty (no chores and no dares to show): "Nothing done yet this week. Chores show up here as
  they're sent in."

### Daring someone

Dares have no page or button of their own: they're made from the person's profile. On a linked
phone that knows whose it is, someone else's profile header has a "Dare" text button (identifier
"dare-person" on iOS, test tag "dare" on Android). Tapping it turns the profile into daring them, in
place:

- The header says "Dare <name>" and its buttons go; the back chevron returns to their day.
- Under it, in the muted colour: "Guess what <name> will do today. If they do it and it's approved,
  you get G points and they get D. Nobody sees the dares until tomorrow.", then "N of 3 dares left
  today" (or "All 3 dares made today"), counted across everyone you dared.
- If they already sent today's card: "<name> already sent today's card, so it's too late to dare
  them." in the warning colour; a refused tap says why in the bad colour.
- Their pickable chores (the list they see, most overdue first) as the usual chore tiles, 2 across.
  A chore you've dared them to do is lit; tapping toggles it.
- At the bottom, "Your dares on <name> today" with those chores and "secret until tomorrow", then
  a "Done" button back to their day.

### Moving and scaling a photo

After a selfie is taken or a photo is chosen, and before it's used, a full-screen **Move and scale**
screen (identifier "photo-crop"):

- The photo on black, with a circle cut out of a 55% black veil: the circle's diameter is the
  screen's shorter side minus 48 points, centred. What's in the circle is the photo.
- At first the photo's short side fills the circle (zoom 1), centred. Pinch to zoom, from 1 to 4
  times; drag to move. The photo always covers the circle: zoom never goes under 1 and a drag stops
  where an edge would come inside the circle. Double tap switches between 1 and 2 times.
- "Cancel" (top left) drops the photo; "Use photo" (top right, bold, identifier "photo-use") saves it;
  "Move and scale" between them. The bar sits below the status bar (and the Dynamic Island).
- The square around the circle is what's kept: scaled to 192 × 192 and saved as described under
  Photos. The maths is `PhotoCrop` in the core (the same on Android): with the photo w × h pixels,
  the circle D points across, zoom z and offset (dx, dy) points from centred, the scale is
  s = D ÷ min(w, h) × z; the offset is clamped to |dx| ≤ (w·s − D) ÷ 2 and |dy| ≤ (h·s − D) ÷ 2; the
  crop is the square of side D ÷ s pixels centred on (w ÷ 2 − dx ÷ s, h ÷ 2 − dy ÷ s).

### A profile

Opened from a family tile: pushed over the pages on a phone (the tab bar goes with it), in the
right-hand pane on a wide screen.

- A rounded card in the theme's main colour at the top: a back chevron, their avatar with its
  border, their name (tap to rename) with "v2.4 · N points this week", their xp bar with the
  streak and what's left to the next version.
- On that card's right:
  - **Dare** (a bolt and "Dare"), opening the dares screen with them already picked. Only when
    you can dare: a linked phone that knows whose it is, and not on your own profile.
  - A **camera** button, "Photo and border", that goes to settings with this person chosen.
    Only on your own profile (a linked phone that knows whose it is), or on anyone's on a phone
    that isn't someone's.
- Below, their day exactly as before (pick a card, check it off, send it, games, bonus round),
  with the chores as **rounded tiles in a grid, 2 across**, each with the chore name and its
  minutes (or its verdict once sent). A picked tile (when picking) or an unchecked one (on a card)
  is lit in the theme's main colour; the others are on the surface colour. "!" and "!!" for
  neglected chores stay. The buttons stay at the bottom.

### settings

Rounded cards, top to bottom:

1. **Profile.** For the person chosen from a profile's camera button, else whose phone this is,
   else "Whose profile?" over the people as small avatar tiles. Their avatar large, with their
   border. Buttons: "Take a selfie", "Choose a photo", "Remove photo" (only when there is one),
   "Use a character instead" (the character picker; picking one takes the photo off). Their name,
   tap to rename. "Switch person".
2. **Borders.** Every border as a small tile showing it around their avatar. Unlocked ones can be
   tapped to wear; the one worn is outlined. Locked ones are faded with "at N points". Above the
   tiles: "N points so far. M more for <next border>." (or "Every border unlocked." at the end).
3. **Look.**
   - Three buttons side by side, one lit: **Dark** (a moon), **Light** (a sun), **Glass** (a
     drop). See Appearance.
   - Theme (the existing theme picker) and sound on/off.
4. **Admin settings.** Open on an admin's phone (or while unlocked); elsewhere one row, "Admin
   settings" with "Unlock". Open, under a small "Admin settings" heading, as cards: whose phone this
   is (linked phones, "Change"), chores ("N chores", "Add chores", each with "Edit"), phones, backup,
   and this phone (evening reminder, unlock with Face ID / fingerprint, reset or erase). See "Admin,
   in place".
5. **About.** Sync status on a linked phone ("Everything here stays on this device." otherwise) and
   the version.

### Appearance

Chosen per phone, kept on the phone, on top of whichever theme is picked. The theme's main and
band colours don't change; the background, text and surfaces do:

| | background | text | muted text | tiles and cards |
|---|---|---|---|---|
| Dark | the theme's background | the theme's text | the theme's muted | the theme's surface |
| Light | `#F2F2F7` mixed 1.5% towards the theme's main colour | `#141416` | `#6E6E73` | white, with a soft shadow |
| Glass | the theme's background mixed 35% towards black, under a wash of the theme's colours | the theme's text | the theme's muted | frosted glass (white at 13% where a real blur isn't possible), with a faint white outline |

- **The wash** (glass only), behind every page: the band colours' first stop at 75% in the top
  left, fading through the background to the last stop at 55% in the bottom right, with a glow of
  the theme's muted colour at 45% from the bottom left.
- The status bar and system controls follow: light in Light, dark otherwise.

### Admin, in place

There is no admin screen. Each admin action sits where it belongs, shown on every phone, and asks
when it's used, like a dare is made from the person's profile:

- **The gate.** Face ID / Touch ID / fingerprint when this phone has it turned on, otherwise (or on
  "Use PIN") an "Admin PIN" dialog that takes any admin's code, letters allowed. Once through, admin
  stays unlocked for five minutes, then locks; it also locks when the app leaves the screen and when
  the scoreboard is erased. A family with no admin codes isn't asked.
- **Approving.** A waiting chore on a person's profile or in the feed has "Yes" and "No" in place of
  the word "waiting" ("Approve this chore" / "Turn down this chore" to a screen reader). With two or
  more waiting, the profile also has "Approve all N". Family tiles show "N waiting" (the last 7 days,
  the feed's window).
- **People.** "Edit" in a profile's header (beside "Dare") opens the person's editor: username,
  display name, does chores, admin and their code, or remove them. An "Add a person" tile ends the
  family.
- **Everything else** is in Settings under "Admin settings" (above).

### Wide screens

On a tablet or an unfolded foldable (iOS: regular width; Android: the same test the two-pane
layout uses today), the app is laid out as a small tablet, like an iPad mini: no split at the fold
and no tabletop layout. Folded, it's a phone. The heading runs across the top of both panes;
**family** is the left pane, a little over a third of the width (between 300 and 420 points), and
the right pane holds feed · settings with its own tab bar, or the profile of whoever was tapped.

Every page starts the same distance under the heading (12 points on Android, 8 on iOS) with the
same side margins, so the family's first tile, the feed, settings and a profile's header card line
up. The heading has no rule under it.

## Avatars

A person's avatar is their photo cropped to a circle; with no photo, their character on a circle
of the theme's main colour. Their border is drawn behind it.

The drawings are on a 100 × 100 square: the avatar is the circle at (50, 58), radius 30, and the
border's layers are painted in order **behind** it, each filled even-odd, in its own colour, or
the theme's text colour when the layer has none (so the Ring shows against a character on the
theme's main colour). The tile shows the whole square.

## Borders

Written for both apps by `node tools/borders/build.mjs` (`BorderArt.swift`, `BorderArt.kt`, and a
sheet at `launch/brand/borders.svg`). A border unlocks once the person's total xp (the number their
version comes from) reaches its points:

| id | name | points |
|---|---|---|
| none | No border | 0 |
| ring | Ring | 0 |
| puppy | Puppy ears | 50 |
| bunny | Bunny ears | 100 |
| panda | Panda ears | 150 |
| cat | Cat ears | 250 |
| mouse | Mouse ears | 350 |
| hearts | Hearts | 500 |
| fox | Fox ears | 650 |
| bear | Bear ears | 800 |
| frog | Frog eyes | 1000 |
| crown | Crown | 1200 |
| flowers | Flower crown | 1500 |
| flames | Flames | 1800 |
| party | Party hat | 2100 |
| stars | Stars | 2500 |
| unicorn | Unicorn horn | 3000 |
| horns | Little horns | 3500 |
| halo | Halo | 5000 |

Only unlocked borders can be chosen. A border chosen elsewhere that this phone doesn't know, or
hasn't been earned, still shows if it's known; an unknown one shows as none.

## Photos

- Taken with the front camera or picked from the photo library, moved and scaled by the person
  (see Moving and scaling a photo; the middle square if they don't change anything),
  scaled to 192 × 192 and saved as JPEG, lowering the quality from 0.8 in steps of 0.1 until the
  base64 is at most 24,000 characters. Nothing else about the photo is kept (no location, no
  original).
- Saved with the person on the phone. On a linked phone it goes to the family's other phones like
  the rest of the family's data: as a state entry sealed with the family key, so the server can't
  see it.
- A photo is shown only if it's base64 of a JPEG (starts FF D8) within the limit; anything else is
  shown as no photo.

## Sync and backups

Two new `family_state` keys, written for every member like `character|<id>` (an empty list when
there's none, so removing reaches the other phones), and emptied for removed members:

| key | items |
|---|---|
| `photo\|<id>` | one item: the photo's base64 JPEG |
| `border\|<id>` | one item: the border id |

Older app versions ignore both. Backups gain optional `photo` and `border` on each member.
