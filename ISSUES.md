# Issues

Everything found while testing, and what became of it. "Seen" means the fix was watched working in the running app or proven by a test.

## Before round 1

| # | Issue | Fix | Checked |
|---|---|---|---|
| 1 | Quick successive edits lost one another, because state changed inside an async task | State commits at once, only the machining is async | Test, seen |
| 2 | The same recording from two bundles sat on Q and W | Sounds that measure the same count as one | Test |
| 3 | VoiceOver's spoken introductions landed on keys as percussion | Apple's on-device classifier rejects speech | Seen |
| 4 | Xcode here has no Metal compiler, so the build failed | The shader ships as source and compiles at launch | Seen |

## Round 1

| # | Issue | Fix | Checked |
|---|---|---|---|
| 5 | Two edits in one pass of the run loop became one undo step | Every change is its own explicit undo group | Test, seen |
| 6 | Trimming the sound cache while a change was waiting could blank a key | A part missing from the cache is cut again | Test |
| 7 | Parts of an app deleted since last launch left empty keys, and the bench stayed limited to the missing app | They are replaced by their nearest relatives, and the limit is lifted | Test |
| 8 | An app dropped in from outside the usual folders was forgotten at the next launch | Known sounds are kept as long as their files exist | Test |
| 9 | **Menus never updated.** Undo, Clear Groove, the catalogue and their shortcuts stayed off | Menus and windows rebuilt in AppKit; every item works out its state when used | Seen |
| 10 | The bed was invisible in the rebuilt window | The view is hosted by a controller, not set as a bare content view | Seen |
| 11 | If graphics failed to start, the app showed an empty window and said nothing | It says so on the nameplate | Code only; cannot provoke it here |
| 12 | After closing the catalogue, Return and the arrow keys did nothing | The machine takes the keyboard back | Seen |
| 13 | Command-F with the catalogue already open lost the caret | Focus is requested, not simulated by closing and reopening | Seen |
| 14 | Down arrow and Return in the search field did nothing | They move into the results and hold the first one | Seen |
| 15 | Keyboard position on the rail was almost invisible | A clear ring | Seen |
| 16 | A kept part was marked only by the colour of a tiny screw | A brass collar around the well | Seen |
| 17 | Messages shared the nameplate with an unrelated part ("voltage / Exported b.m4a") | A message takes over the plate, and playing dismisses it | Seen |
| 18 | System sounds showed a generic folder or blank grid as their icon | A plate with gears | Seen |
| 19 | Service Notes cut off a line and had a white title bar | Reworded, same enamel edge to edge | Seen |
| 20 | "space" wrapped onto two lines beside Start in narrow windows | The legend never wraps | Seen |
| 21 | Lettering stayed small in large windows, then crowded the wells when enlarged | Header, footer and lettering grow with the wells | Seen |
| 22 | Searching "bell" listed "Cow Moo" before real bells | Names first, then apps, then what it sounds like | Seen |
| 23 | Holding down on Return queued a rebuild per press | Requests collapse into the latest | Test, seen |
| 24 | Memory passed 500 MB in a long session | Smaller cache; settles at about 145 MB | Measured |
| 25 | What the classifier heard was lost when quitting early | Saved as it goes | Seen |

### Round 1 reviews (a designer and a first-time user, both seeing only screenshots)

| # | Issue | Fix | Checked |
|---|---|---|---|
| 26 | The playhead only greyed the holes it passed | A bar crosses all five lanes and steps like an escapement; pegs flash as they fire | Seen |
| 27 | A short sound turned too briefly to show which key was struck | The well's rim lights, and its letter stays inverted while the nameplate talks about it | Seen |
| 28 | Holding a sound gave no sign of where it could go | Every well lights as a target and the parts dim | Seen |
| 29 | Opening the catalogue shrank and moved the keys | The window grows by the width of the drawer; the keys stay put | Seen, frame by frame |
| 30 | The brass collar on kept parts vanished on brass parts and read as "selected" | A black or white clamp with three lugs | Seen |
| 31 | Keep and swap could not be discovered | They appear beside whatever you just hit, with their shortcuts | Seen |
| 32 | Groove name, tempo and swing looked like readouts | Captions and arrows; the groove is a menu of styles | Seen |
| 33 | Nothing on screen offered saving, sharing or exporting | A share menu beside Record | Seen |
| 34 | "sounds like: keyboard musical" | "sounds like a keyboard"; search results say why they matched | Seen |
| 35 | Comma, full stop and semicolon were specks | Larger, centred on the letters | Seen |
| 36 | "parts" in some places, "sounds" in others | "Sounds" everywhere a person reads | Seen |

## Round 2

| # | Issue | Fix | Checked |
|---|---|---|---|
| 37 | Some recordings carry a constant offset, which reached the bass | Removed before machining | Test |
| 38 | **The Release build failed on Intel**: Swift's `Float16` does not exist there | Converted with Accelerate; the app is universal | Built |
| 39 | Buttons were cut short ("New sou…") at the smallest size and in very large windows | The row picks the widest version that fits | Seen |
| 40 | The bench slid out of view on the left while the drawer moved | It is pinned to the leading edge | Seen, frame by frame |
| 41 | VoiceOver met the groove menu three times, and tempo and swing without a role | One menu that says its value; two real sliders | Accessibility tree read |
| 42 | "Siri" and others were listed twice in the catalogue | Parts of macOS with one name are one place | Seen |
| 43 | "5 sounds were hiding in 1 places. Forty of them…" on a Mac with few sounds | Counts and wording follow the facts | Seen |
| 44 | Listening to every sound after first launch used 185% CPU | One lane on the efficiency cores: 91% for about 75 seconds, once | Measured |
| 45 | First launch showed an empty bench for three seconds | Sounds are tried in the wells as they are found | Seen, frame by frame |

## Round 3

| # | Issue | Fix | Checked |
|---|---|---|---|
| 46 | AppKit warned about a re-entrant table change when moving from search to results | Selection happens one turn later | Warning gone |
| 47 | Escape in the catalogue silenced the machine instead of closing the drawer | Puts the sound back, then closes | Seen |
| 48 | After dropping Mail the headline still counted the whole Mac | "4 sounds from Mail, spread over forty keys" | Seen |
| 49 | With the cursor on the rail, playing while recording wrote at the cursor | Recording always records | Seen |

### Round 3 reviews (a new designer and a new first-time user)

| # | Issue | Fix | Checked |
|---|---|---|---|
| 50 | Searching "bell" found a "belly laugh" | Labels are matched as a person would say them | Seen |
| 51 | The same recording was listed twice, once per file format | One name and one length is one sound (2,053 became 2,039) | Seen |
| 52 | The best ideas were only explained in Help: what the outline means, dropping an app, that everything is kept | One line at a time on the bench, then never again | Seen |
| 53 | "Looking inside Microsoft Word" was alarming from a new app | "Found in Microsoft Word. Nothing leaves this Mac." | Seen |
| 54 | The catalogue and Help looked like any app | A disc on every row, turning as it plays; the held sound shows its disc; Help is built around a disc from this Mac | Seen |
| 55 | In a kit from four sounds, neighbours were identical | Copies step up in pitch and down in size | Test, seen |
| 56 | Dropping a vanished sound renumbered its copies mid-change and left keys silent (found by the test for 55) | Vanished sounds are settled first, then the rest | Test |
| 57 | The nameplate named a sound before it was heard, and forgot what you had just played | Named when heard; your own strike stays for six seconds; Swap and Keep return on Stop | Seen |
| 58 | Recording was a faint word, and its width pushed Share aside | A filled red plate of fixed width, and "What you play goes into the groove" | Seen |
| 59 | The 32 steps had no landmark | The second bar stands apart | Seen |
| 60 | Secondary text in the catalogue was 4.26:1, and its selection 1.11:1 | Darker ink; the selection is a solid plate | Seen |
| 61 | "2,053 sounds" was also the name of the catalogue button | "Catalogue" | Seen |
| 62 | "Kept" looked like a link but was a state | "Release" says what it does | Seen |

## Round 4

Abuse run: a damaged work order, a sound that is not a sound, an app with nothing inside, a missing app, 60 strikes,
30 pegs, 12 catalogue toggles, 12 new kits, 12 undos, a simulated sleep. Then 8,100 sounds in 300 apps with absurdly long
names, Increase Contrast, Reduce Motion, 820 x 560, and the Intel half under Rosetta.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 63 | A file opened during launch was ignored until the whole Mac had been searched again | It is opened as soon as the bench can play | Seen: the damaged file now explains itself |
| 64 | Quitting with the catalogue open saved the widened window, which could grow with every launch | The window takes its own width back before it is saved | Width read at quit: 1180 |
| 65 | At the smallest size Record ran into Share, and Tempo and Swing were cut off | One label of fixed width; the smallest size follows the drawer | Seen |
| - | A crash report from 13:55 | Not the app: a test build copied outside its folder could not find its library | Report read |

Measured: 120 frames a second under abuse, 520 MB at the peak and 187 MB after settling, 9.5 KB of leaks in all (the
ones listed were SwiftUI's), no clipped samples in three exports.
