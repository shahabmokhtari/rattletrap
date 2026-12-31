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

### Bug hunt through the source

A separate reviewer wrote tests against a copy of the project. Each defect was fixed, and most became a permanent test.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 66 | **Crash, again at every launch**, if any app holds a sound at 352.8 kHz or more: Apple's sound analyser aborts | Such sounds are brought down to 48 kHz before it hears them | Test at 352.8, 384 and 768 kHz |
| 67 | A damaged list of sounds cost the user their saved bench as well | The bench is read on its own, and put back once the Mac has been searched | Test |
| 68 | A groove name with `../` in someone else's file could make Share write over another work order | The name is cleaned and the copy gets a folder of its own | Test |
| 69 | An app dropped during the first search was replaced when the search ended | What was asked for stays | Test |
| 70 | Playing only a folder of known apps, then relaunching, then New Sounds, emptied and locked the bench | The bench goes back to everything, and an empty set is never accepted | Test |
| 71 | Undo could lead back to an empty, locked bench | Nothing before the first sound can be undone | Test |
| 72 | Undoing a take also took back other changes made while recording | A take is a step of its own, closed by any other change | Test |
| 73 | Asking for one app and then another could end with the first | Only the latest request counts | Test |
| 74 | After the sound output changed, music played but the bench stood still | The bench is told and keeps time again | Test |
| 75 | A saved swing of exactly 20% played straight | The mixer starts from the same groove as the bench | By reading |
| 76 | Two dropped folders with one name replaced each other | Only parts of macOS are joined by name | Test |
| 77 | "AAC" could save uncompressed audio | The panel asks for .m4a, and .mp4 is compressed as well | Test |
| 78 | Closing the catalogue in full screen left the window 304 points too wide | The width is settled on leaving full screen | By reading |

### Round 4 design review

| # | Issue | Fix | Checked |
|---|---|---|---|
| 79 | `end_call_tone_cept` and `Siri+ Buddy V1 A 240321_ML` as headlines | File names are turned into titles; the real name is a hover away | Test, and all 2,500 names on this Mac |
| 80 | "6.0 s" for every long sound: the analyser's limit shown as a fact | The true length | Test, seen |
| 81 | A sound was a smooth blue disc in the catalogue and a ragged red one on its key | Bare metal in the catalogue. The row gives it its colour and its cut, and the bench says so | Seen |
| 82 | New Sounds answered up to 0.3 s late | The old discs lift at once | Seen, measured |
| 83 | "Only Mail" while two kept sounds came from elsewhere | "Mail and 2 others" | Seen |
| 84 | One white ring meant playing, kept and waiting | A ring means playing. Kept is three clamps. Waiting lights all forty letters | Seen |
| 85 | The bar was half a step behind the hole it had just sounded | It is on the hole as it sounds, then rings | Seen |
| 86 | The disc in Help was flat, and "Starts here" pointed at nothing | Chamfer, lathe marks and screw; the line ends on the edge; the sound with the clearest start is used | Seen |
| 87 | Search by likeness hid where a sound came from, and grew without a word | "GarageBand, like water", and "Still listening to 1,762 sounds" | Seen |
| 88 | "Recording" was 3.86:1 in light | White, 7:1 | Seen |
| 89 | With four sounds, New Sounds changed almost nothing (own finding) | They are dealt out anew each time. If there is truly nothing else, it says so | Test, seen |
| 90 | On a small display with the catalogue open, "New sou..." | The row of controls gets smaller words before it cuts any | Built, see round 5 |

## Round 5

Own abuse and shortcut run, a designer, a first-time user, and a bug hunt in the code new since round 4.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 91 | Quitting with the catalogue open resized a live list and logged a re-entrancy warning | The narrower frame is worked out and saved; the window is left alone | Seen, log clean |
| 92 | "sounds like a mallet percussion" in the headline | All 303 labels are phrases a person would say | Test over every label |
| 93 | A kept sound changed pitch and size when its neighbours changed | A kept or placed sound settles its pitch; work orders carry it | Test, seen |
| 94 | A sound placed by hand was thrown away by New Sounds | Placing keeps it | Test |
| 95 | A work order opened while New Sounds was busy lost its sounds; undo at that moment lost redo | Whatever is asked for last wins | Test |
| 96 | A large app dropped before a small one won in the end | Same rule, counted from the drop | Test |
| 97 | The window grew by the width of the catalogue after some trips through full screen | It is settled on the way out | Real full screen, 1180 before and after |
| 98 | A folder dropped during the first search left New Sounds dead and silent | The scope is checked again after the search, and an empty one says so | Test |
| 99 | Dropping an app with 2,000 sounds froze the window for 1.2 s | Titles are worked out off the main thread and remembered | By reading and the hunt's measurement (0.15 s) |
| 100 | "NO_signal" became "Signal", `kick-v1` and `kick-v2` both "Kick" | Real words and last versions stay | Test |
| 101 | VoiceOver read raw file names on the keys | Titles | By reading |
| 102 | Search took 80 ms a letter with 8,000 sounds | One prepared line per sound, and no repeated work | Built; timing in round 6 |
| 103 | First search showed "Delete" beside the Word icon in huge type | The headline says what is happening; the found sound is in the line below | Seen |
| 104 | No visible way to save or send | The menu in the row is called Save and offers saving, sending and exporting; a tip says so later | Seen |
| 105 | Clamps lay under the disc like tape | Bevelled, bolted, above the disc, with a shadow | Seen, light and dark |
| 106 | A blow fogged the metal | Highlights flare, shadows stay | Seen |
| 107 | Help cut off its own example's name, and its privacy line contradicted sending | Two lines and a shorter name; "Apart from what you send yourself" | Seen |
| 108 | A sliver of a row above the catalogue's footnote | Rows fade out | Seen |
| 109 | Pegs did not say which key they play | Pointing at one lights its key | Built, see round 6 |
| 110 | View had no Enter Full Screen (own finding: a comment claimed AppKit adds it) | A standard item | Read from the live menu, used both ways |
| 111 | "Wl Completion Sound 13a69e47a3545e…" as a headline (own finding) | Checksums are dropped | Test |

## Round 6

A full round again: all shortcuts, abuse, every state in both appearances, memory and idle, three new reviewers.
Measured: 119 to 120 frames a second under abuse, 0.0% CPU at rest once sorting is done, memory flat over 150 New Sounds
(418 to 431 MB while playing, 148 MB at rest), search 3 ms a letter with 2,179 sounds.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 112 | The headline named one key while another key's letter was lit, after a pointer had rested on a peg | The last thing done wins; pointing counts again when the pointer moves | Seen |
| 113 | Two tips printed over each other on the very first key | One leaves before the next comes | Seen, frame by frame |
| 114 | Old and new discs were half transparent in the same well | Solid metal: the old one is gone before the new one falls | Seen, frame by frame |
| 115 | No way to mute a row (asked for by two first-time users) | Click its name, Machine > Mute, or Option-Command-1 to 5. Undo, work orders and exports respect it | Tests, seen |
| 116 | Smaller copies of a disc read as quieter ones | The headline says "2 semitones up" | Seen |
| 117 | The Catalogue button turned into "Mail and 3 kept" | It keeps its name; the status has its own place | Seen |
| 118 | A peg under the pointer looked switched off | Brighter metal and a bright rim | Seen, light and dark |
| 119 | The semicolon was larger than the capitals; an odd gap beside Record | Right size; one word that lights up | Seen |
| 120 | Tests wrote to the settings of the real app (own finding) | The count behind the tips is kept with the bench | Seen |
| 121 | Help did not say what small pegs, new pegs and Save do | It does | Seen |
| 122 | Placing a sound on a kept key while New Sounds or Use Only was busy brought the old one back | Kept keys are compared by what they hold, and the kit is dealt again | Tests |
| 123 | Return pressed right after Use Only could be lost | It is remembered | Test |
| 124 | Placing a sound whose file had been deleted left a dead, kept key for ever | The nearest sound steps in, the app says so, and the lost files leave the catalogue | Test |
| 125 | A damaged work order, or a folder with no sounds, cancelled whatever was under way | Only something that turns out to be good pushes other requests aside | Test |
| 126 | A loose sound dropped during the first search left 39 keys empty | It waits for the bench to be filled | Test |
| 127 | Swapping neighbours could still change a kept sound's pitch; two keys could hold the same copy | One way to put a sound on a key, which settles the kept ones first | Tests |
| 128 | After closing the catalogue in full screen the window could not be made small again | The smallest size comes back too | Test |
| 129 | Stored titles outlived the rules that made them | The rules have a number, stored with the titles | By reading |
| 130 | An overtaken drop, a drop with all keys kept, and newcomers with no room did nothing, silently | Each says why | Tests |
| 131 | `TOM_low` and `HAT_low` both became "Low" | Only prefixes known to be a team's initials are dropped | Test |
| 132 | A removed peg's key stayed lit; a search for spaces found "nothing" | Fixed | By reading |

Not done: a progress bar for the first search. It takes a few seconds, the count climbs and discs arrive; a bar would need a
total that is not known until the end.

## Round 7

All shortcuts, abuse, every state in both appearances, and three new reviewers: a first-time user, a designer and a bug hunter.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 133 | New Sounds gave about 2 of 40 keys the sound they already had (measured over 200 presses; P repeated 17% of the time) | The set just heard is left out while there are plenty of others | Measured again: 0 in 200; test |
| 134 | Copies of a sound were drawn smaller, though size means loudness | Same size, with punch marks: one on the second copy, two on the third | Seen, test |
| 135 | **My first fix for 134 did not work, and was committed as if it did.** Copies had no mark and every kept sound had one. The tests passed; a close look at a capture showed it | Count and kept flag go to the right places | Seen, and a test that fails with the bug put back |
| 136 | Falling discs were oversized, see-through and lay over their neighbours | A lower drop, solid almost at once | Seen, frame by frame |
| 137 | The headline named the new sound before its disc had landed, then shifted | It changes when the disc lands, all at once | Seen, frame by frame |
| 138 | Help was taller than a small display, its example disc could be blank just after launch, and the disc looked cheaper than the real ones | It scrolls; the disc is cut on the spot; same light and screw as on the bench | Seen, also at 560 points |
| 139 | Save lost its word in the smallest window | It keeps it | Seen |
| 140 | Nothing said that New Sounds can be undone | "Command-Z brings the last sounds back" | Seen |
| 141 | **A new peg did not play the sound last hit in its row, as Help promises, but whatever had rung last**, so while the groove ran it was the groove's choice (own finding, once 142 made it visible) | Only what a person hits counts | Test, seen |
| 142 | An empty hole did not say which sound a peg there would play | Pointing at it lights the key | Seen |
| 143 | While placing a sound it was unclear whether typing would search or place, and a sound could still be waiting for a key while the search field had the keyboard | The line says how to search again; going back to the field puts the sound down | Seen |
| 144 | A loose sound was replaced when its own work order was opened again, though the file was still there | The file is looked for where it was | Test |
| 145 | A kept sound whose file was missing at launch was replaced without a word | The app says so | Test |
| 146 | A damaged work order cancelled a good one, an empty folder cancelled an app, New Sounds overwrote newcomers | Three counters became one order: only a request that succeeds, and is newer, may change the bench | Tests |
| 147 | Use Only on a loose sound did nothing, silently, and cancelled New Sounds | It says why and leaves the rest alone | Test |
| 148 | While one app was played, stand-ins for lost files came from other apps | They come from that app | Test |
| 149 | "Try new sounds" could offer only speech, and then do nothing | Speech is not counted | By reading |
| 150 | Of several files dropped at once only the first was used, silently | All of them land, as one change; what cannot be read is counted | Test |
| 151 | Clear Groove unmuted rows | Mutes stay | Test |

Not changed: a kept sound on a drive that is not attached at launch is replaced for good (the app now says so). The clamps are
drawn at fixed places, so a very narrow disc can leave one holding air.

## Round 8

All shortcuts, abuse, every state in both appearances, memory, idle, launch load, and three new reviewers.
Measured: 119.5 frames a second under abuse with 2,179 sounds, memory 423, 523, 527, 476, 205 MB over 150 New Sounds and 100
new grooves, 0.0% CPU at rest. A work order saved, buried and reopened gives the same tempo, swing and pegs.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 152 | **Crash**: files deleted while the tones were ringing in (or the headline waiting) meant waiting until infinity | One safe way to wait | Test; the probe that crashed at round 13 passes all 40. My first test for it passed with the bug put back, so it was thrown away |
| 153 | Dropping the app already in use, right after a larger one, lost to the larger one (caused by 146) | The last word counts here too | Test |
| 154 | 144 was only fixed outside the home folder, where nobody keeps sounds. Inside it a work order holds no path | This Mac remembers the way itself, outside the work order | Test, also after closing the app |
| 155 | A work order dropped during the first search could fill the bench with a single sound (caused by 144) | It waits for the search | Test |
| 156 | About every other press of New Sounds put the same recording back on a key under another file name (own finding, seen in a capture; measured 0.47 a press) | Alike counts as the same | Measured again: 0 in 200 |
| 157 | With 60 to 400 sounds New Sounds still repeated up to 10 keys a press | The ones just heard go last | Test |
| 158 | Every launch kept up to 650% CPU busy for five seconds looking for new apps (own finding) | Four folders at a time instead of fourteen, just as quick | Measured: 160 to 195%, 0.0% after six seconds |
| 159 | "The rest are not sounds" when there were only too many; several work orders dropped together opened one silently | Each case has its own words | Test |
| 160 | Keys typed into the grid did not count as last hit | They do | By reading |
| 161 | Leaving discs rose over the letters, went see-through and lost their punch marks | They drop down the hole, solid, into the dark | Seen, frame by frame |
| 162 | A struck peg turned pale, as if switched off; a peg not yet placed looked the same | More light on the same colour and a bright rim; an outline for one that is not there | Seen, light and dark |
| 163 | Soft hits were barely smaller; punch marks were tiny | Half the size; larger marks, further apart | Seen |
| 164 | Space, return and Shift hints stayed lit while the search field had the keyboard | They dim | Seen |
| 165 | Only Help said what a new peg plays | Pointing at an empty hole says "Click for a peg that plays 3" | Seen |

Not changed: "1 Beacon" is the name Apple gave the file.

## Round 9

A full round again. Measured: 119.4 frames a second under abuse; memory levels off at 486, 499, 496, 503 MB over 400 New Sounds;
new sounds arrive 0.2 s after Return, even with the Mac under heavy load from other work.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 166 | Pointing at an empty hole lit one key while the headline described another (own finding) | The headline follows | Seen |
| 167 | A disc changed shape when it was placed, and nothing said why (I had removed the explanation in 143) | "Where it is trimmed to suit the row" is back, and the line about whole sounds is not shown beside it | Seen |
| 168 | One sound was "like an aircraft" on the bench and "like water" in the list | "Like an aircraft or water" | Seen |
| 169 | Pointing at a peg explained nothing | "This peg plays W. Click to take it out." | Seen |
| 170 | Help said punch marks count all copies; they count within a row. Command-F, Command-Z and what Escape puts back were missing | Said, and added | Seen |
| 171 | A faint strip of the next row at the end of the catalogue | The fade ends sooner | Seen |
| 172 | During the first search, a work order opened after an app was still rebuilt from that app alone; one opened before an app beat it | It waits for the whole search and keeps its place in the order. If something newer won, it says so | Tests |
| 173 | Two dropped sounds with one name and size in two home folders became one | Every place is remembered, and the likeness decides | Test |
| 174 | Swapping or placing a sound while recording wrote a peg nobody had played | Being heard is not being played | Test |
| 175 | "No free key" although some were, when the first files dropped could not be read | It reads on until the keys are full | Test |
| 176 | A work order dropped together with a sound claimed that only one work order can be open | "Only this one was opened" | Test |
| 177 | After an undo the line about the peg under a resting pointer was out of date | It is looked at again | Test |
| 178 | A sound that landed late wiped a newer message (own finding, from a failing test) | Only playing by hand does | Test |

The hunter's random sequences of 60 actions (sounds, undo, orders, drops, recording) are now part of the tests.

## Round 10

First-time user: nothing blocking. Designer: nothing embarrassing. Bug hunt: nothing serious, but real small ones, so another round follows.
Measured: 117.6 frames a second under abuse, 437 MB.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 179 | A disc in the catalogue turned four times too fast for a long sound, against the app's own promise that one turn is the sound | The turn and the sound now share one length | Test, seen |
| 180 | After placing a sound its disc went on turning, and the sound itself went on for up to ten seconds over the new one | Both end when it is placed or put back | Test, seen |
| 181 | Searching "water" showed "like an aircraft or wa…", cut off just before the reason | What was searched for comes first | Seen |
| 182 | Copies of a sound look alike, and only Help said so | The headline says "copy 2" | Seen |
| 183 | New discs were see-through for a few frames as they arrived | Solid three times sooner | Seen |
| 184 | After New Sounds the resting pointer kept the word, so the tip about Command-Z was never shown | New sounds have the word | Seen |
| 185 | Command-Z did nothing while the caret was in an empty search field | With nothing typed to take back, it goes to the bench | Test |
| 186 | VoiceOver could not put a held sound on a key; with the grid in focus, neither could the keyboard | Every way of pressing a key now does the same | Tests |
| 187 | Picking a sound whose file has gone kept the audio engine awake | It wakes only when there is something to play | Test |
| 188 | A second click on the picked row did not play it again. The first repair, a tap gesture, did nothing: the list swallows it | The mouse press itself is watched | Seen |
| 189 | A row dropped back on its own list was probably placed and kept | Sounds already known are ignored there | By reading |
| 190 | Menu commands stayed live under the Save panel | They wait; only Help and Quit do not | Test |
| 191 | A tempo change right after an undo could not itself be undone | An undo ends the run of changes | Test |
| 192 | A click on the grid before the first sounds had landed left an undo step that did nothing | It waits until the bench is ready | Test |
| 193 | A failed export showed "avfaudio error -54" | It names the file and the folder, and says what to do | By reading |
| 194 | `test.sh` could hide a failure behind messages from macOS itself | Filtered | Seen |

Not changed: with a first-run library New Sounds can take a second on a very busy Mac; on a sorted one it took 0.1 to 0.2 s, ten times out of ten.

## Round 11

First-time user: nothing blocking. Designer: nothing embarrassing. Measured: 119.5 frames a second under abuse; memory over 480 New Sounds
levels off at 464, 479, 484, 474, 476, 484 MB and falls to 201 MB at rest. At rest the app uses 0.0% of the processor. The search through all apps
after a launch takes a few seconds on a quiet Mac and up to 40 on this one while other work keeps the disk busy (profiled: it is listing folders).

| # | Issue | Fix | Checked |
|---|---|---|---|
| 195 | "One turn is the whole sound" stood beside a sound that had just been trimmed | "One turn is one play", as in Help | Seen |
| 196 | In the smallest window the line under the name was cut off in the middle of a fact | It gets shorter in whole facts: "Mail, copy 2, C3", then only the app | Seen |
| 197 | The catalogue said to pick a sound while it showed only apps, and named another place to drop an app than Help | It says to open a source first, and to drop on the window | Seen |
| 198 | A new disc was still see-through for one or two frames | Solid at once | Seen |
| 199 | "Play the Whole Sound" in a disc's menu had gone silent. My own regression, from 180 | It checks that what is held has not changed, not that something is | Test |
| 200 | Command-Z took back old typing instead of new sounds, after any search (185 covered only an unused field) | The last thing done is taken back first | Tests |
| 201 | A work order forgot which sounds were kept | It remembers, and older files still open | Test |
| 202 | A sound with a rest six seconds in was listed and played only up to the rest (one ringtone here) | The file is asked for its length | Test |
| 203 | Record pressed at the very moment of the last note makes that note its own undo step | Not changed: nothing is lost, and it takes a robot | By test |

Whole evenings of ordinary use (keep, swap, new sounds, record, search, place, save, reopen, undo all the way and back) are now tests too.

Not changed, on purpose: Save shows only its icon when a long groove name leaves no room; discs fade while a sound waits for its key.

## Round 12

Designer: nothing embarrassing. Bug hunt: nothing serious; every item of every menu was invoked, undone and redone. Measured: 119.9 frames a second
under abuse, 458 MB; a first search takes 8 seconds with the Mac's load average above 900.
Two captures of this round were taken while the Mac stood still for ten seconds. They showed what a slow Mac would show, so they counted.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 204 | On a slow Mac a placed sound had its clamps before its disc, so the old sound looked kept | The old disc rises at once; clamps close on a disc that has landed | Seen, frame by frame |
| 205 | On a slow Mac nothing answered an app that was dropped | The discs rise at once, as they do for New Sounds | Seen |
| 206 | "Everything stays the way you leave it" and "Mail and 1 kept" were drawn over each other for a moment | One line leaves before the next one comes | Seen |
| 207 | The title moved by a few points when a held sound was placed | The disc is as large as the drawing in an icon | Seen |
| 208 | An app that was renamed or moved lost its kept sounds, and the notice said the file had gone | Its sounds are looked for at the same place in every other app before anything is replaced | Tests |
| 209 | Since 202, silence at the end of a file counted as sound (about 14 sounds here). My own regression | A sound ends with the last thing that can be heard | Tests, seen on this Mac's files |
| 210 | A catalogue from before 202 kept its wrong lengths | It is made anew once | By reading |
| 211 | "Try 30 new sounds" placed twelve and forgot the rest | It offers twelve, and then the others | Test |
| 212 | Of two work orders opened together at launch the last won without a word; in a running app the first wins and says so | The same in both | Test |

## Round 13

First-time user: nothing blocking or annoying. Designer: nothing embarrassing. Measured: 118.1 frames a second under abuse; memory over 480 New Sounds
peaks at 661 MB while a catalogue from an older version is made anew, then levels off at 471, 480, 487 MB, and is 191 MB at rest.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 213 | The headline's total and the catalogue's did not add up: one counts different sounds, the other what each app carries | "2,039 different sounds" | Seen |
| 214 | A last line of one word in Help | Shorter sentence | Seen |
| 215 | Apple's classifier waits for three seconds of sound unless told otherwise, so it had said nothing at all about 937 of the 2,039 sounds here. Short voices passed as sounds, and a search by likeness missed half the Mac. Found because the control of a new test failed | It listens a second at a time. 1,940 sounds now have a likeness, up from 990 | Tests, and every sound on this Mac before and after |
| 216 | The classifier was made ready again for every single sound | Sounds are laid end to end and heard in batches: a quarter of the work, with the same verdicts (226 of 227 on speech) | Measured |
| 217 | With another app in front macOS all but stopped the listening, and it never finished | The app asks to stay awake for those seconds. 35 seconds after a first launch everything has been heard | Measured |
| 218 | Voices reached the bench: with the first forty, by Shift and a key, in place of a friend's sounds, and with a new app's sounds | Every way onto the bench listens first and changes only what talks. What somebody asks for by name still comes | Tests of each way |
| 219 | A sound edited and dropped on its key again kept playing the old recording | A disc is known by what was measured, not only by its path | Test |
| 220 | Right after a launch, New Sounds said a renamed app had no sounds any more | The catalogue follows the app, as the bench does | Test |
| 221 | The second "Try 12 new sounds" pushed off most of the first twelve | It goes for other keys while there are any | Test |
| 222 | "Big Waterfall, sounds like an air horn": one second decided | The guess that holds for the whole sound comes first | Tried on sounds whose names say what they are |

## Round 14

First-time user: nothing blocking. Designer: nothing embarrassing. Bug hunt: no crash, hang or lost work; three small regressions of round 13.
Measured: 114.0 frames a second under abuse, during the first half minute; 517 MB; idle 0.0% once everything has been heard; a swap in the very first
second answers within half a second. A Release build from a fresh clone has no warnings.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 223 | "Hard Rain" was listed twice: one recording in two formats, a hundredth of a second apart | Lengths may differ by a few hundredths | Test, seen |
| 224 | Search results moved while they were being read, as more sounds were listened to | What turns up late goes to the end | Test, seen |
| 225 | A sound that two apps share was found by likeness in only one of them | Both copies are listened to | Test |
| 226 | A new app that ships its sounds twice had some that were never offered | The copy that is offered is the one that is listened to | Test |
| 227 | An app with ninety voices and fourteen sounds got one sound on 27 keys | What is left is dealt out again | Test |
| 228 | Command-Z right after a swap or New Sounds took back the change before it | It takes back what was asked for last, even if that is still on its way | Test |
| 229 | In the first half minute New Sounds took about a second, because its sounds were listened to first (since 218) | Sounds are listened to in random order, and once 300 are known the app chooses from those: 50 milliseconds from about four seconds after launch | Measured |

## Round 15

First-time user: nothing blocking. Designer: nothing embarrassing. Measured: 118.0 frames a second under abuse, 482 MB; memory over 480 New Sounds
levels off at 502, 498, 502 MB and is 227 MB at rest.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 230 | The two second lines of the header stood five points apart | One baseline | Seen, at two sizes |
| 231 | A sound waiting for its key did not say how to get rid of it | "Escape puts it back" | Seen, tried |
| 232 | Results said "From iMovie" and then "iMovie, like water", and lengths were written in two ways | "iMovie" in both; from ten seconds on minutes and seconds | Seen |
| 233 | An updated app was only half noticed: a sound recorded anew under its old name played out of tune and cut short from the bench, and one that had become a voice still counted as none (serious) | What is on the bench is measured again when its file changed, and what was heard before is forgotten | Tests |
| 234 | A folder dropped again did not show what had been added to it | It is looked through again | Test |
| 235 | Undo was grey in the menu while the very first request was still on its way; Use Only and a dropped app were not covered by 228; Return, Command-Z, Return could bring two sets | The menu names what is on its way, all four requests are covered, and what was taken back is thrown away | Tests |

## Round 16

First-time user: nothing blocking. Designer: nothing embarrassing. Hunter: nothing serious; 1200 random actions in four long
sessions left no silent key, no raised disc and nothing that could not be undone. That test stays. Measured: 118.1 frames a
second under abuse, 488 MB; the clean checkout builds without warnings.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 236 | In the first half minute New Sounds dealt back up to four discs of a row that had just left (since 229) | Every row is listened to by need, scarce ticks included, and the short cut waits until each has plenty | Test that fails without it; measured, 50 ms |
| 237 | A note recorded where its peg already was left no trace | The peg goes in again | Test |
| 238 | The outline of a peg that would be placed was swallowed by its lightened hole | The hole stays dark | Seen, both appearances |
| 239 | A folder of known apps dropped twice said it held no sounds (since 234) | It may keep its own | Test |
| 240 | Files of a dropped folder that were recorded anew kept their old measurements after a relaunch | Measured again, as in 233 | Test |
| 241 | With several requests at once, the end of one hid another from Command-Z, or left a Command-Z that did nothing | Each request has an entry of its own, gone when it ends or something newer wins; work orders and dropped sounds too | Tests |
| 242 | A loose sound edited between launches was not found again by a new work order | Its new size is remembered | Test |

## Round 17

First-time user: nothing blocking or annoying. Designer: nothing embarrassing and nothing real, matters of taste only. Hunter: nothing serious, one small
bug that an ordinary person would meet. Measured: 115.6 frames a second
under abuse, 428 MB; idle 0.1 percent, 179 MB; shortcuts and the work order round trip pass; no crash since 152 was fixed.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 243 | The catalogue promised only an app's sounds, though kept ones stay; Help did not say what to type into the grid | Both say so | Seen |
| 244 | "Try 12 new sounds" could offer sounds that New Sounds had put on the bench already, and then put them on a second key | What is on the bench is not offered | Test |
| 245 | A maker's folder in Applications with loose sounds beside its apps played only the loose ones when dropped; some system bundles that share a name said they held none | A drop means everything inside it, and a shelf keeps what it has from other places | Tests |

## Round 18

First-time user: nothing blocking or annoying. Designer: nothing embarrassing and nothing real. Hunter: nothing serious, two small bugs. Measured: 115.4 frames a second under abuse, 457 MB; shortcuts
and the work order round trip pass; no crash.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 246 | While discs were exchanged some wells went dark for a moment. Two rounds had called it taste, but it was a fault: the shadow of a shrinking disc turned inside out | It cannot any more | Seen, frame by frame |
| 247 | The header moved by a point or more when loading ended, and when Swap and Keep appeared | One baseline for all of it | Seen, at two sizes |
| 248 | A dropped folder of apps stored their sounds a second time: found twice in a search, and gone from the folder after a relaunch | Each sound has one home, and a dropped folder is a second way to it, remembered between launches (instead of three patches) | Tests; seen |

## Round 19

First-time user: nothing blocking or annoying. Designer: nothing embarrassing, three real details. Hunter: nothing serious, three small bugs around folders. Measured: 115.5 frames a second under abuse, 468 MB; shortcuts and
the work order round trip pass.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 249 | A search for "mail" listed sixteen Microsoft sounds before the first of Mail | Whoever types all of an app's name gets that app first | Seen |
| 250 | A dropped folder had the gears of the system for an icon | A folder | Seen |
| 251 | The first launch could show one sound of two apps as two discs, without a punch mark | Each sound is shown once while the Mac is searched | Seen |
| 252 | The name below the disc in Help hung far under a small one | It keeps its distance | Seen |
| 253 | `test.sh` could swallow the result of the app tests, and a run that found no tests counted as passed | The line is always shown, and none is a failure | Run |
| 254 | An app tidied into a folder of Applications between launches lost its kept sounds (a gap in 208), and so did apps in a maker's folder that was renamed | It is looked for there too | Tests |
| 255 | A folder dropped during the first search kept only its loose sounds; unknown apps in a dropped folder got no shelf of their own | A dropped folder is always remembered, and an app inside it counts as an app | Tests |

## Round 20

First-time user: nothing blocking. Designer: one real flaw, 256, which was also found here. Hunter: played the README from top to bottom, one sitting and the next day, and found nothing an
ordinary person would run into; of three contrived cases one is fixed (259). The other two stay: a dropped folder with only apps in it that is renamed between launches loses the
"only this folder" setting, not its sounds; and a deleted app whose sound exists elsewhere with the same inner path and byte count is taken for moved.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 256 | A disc under the pointer looked half transparent, as if it were disabled: hovering added grey to the metal and paled the well around it | Hovering puts more light on the metal and keeps its colour | Seen, light and dark |
| 257 | "This peg plays 0" could be read as "plays nothing" | "This peg plays key 0" | Seen |
| 258 | When two keys were used equally often in a row, the line at the pointer could change its mind on a redraw and name another key than the title: seen in one of eight fresh launches | The first of the most used keys, always | Twelve fresh launches: none |
| 259 | Dropping an app during the first search and quitting before its end made nearly the whole Mac "new" the next day | Half a search is not saved | Test |

## Round 21

First-time user: nothing blocking or annoying. Designer: nothing embarrassing, nothing real. Hunter: one small bug. Measured: 118 frames a second and 474 MB under abuse,
0.0% of the processor and 181 MB at rest; shortcuts and the work order round trip pass.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 260 | With the pointer at rest on a peg, taking that peg out (or an undo, or a new groove) changed the line at the pointer but not the headline: two keys on one screen (112, 166 and 258 again, by another way) | One place decides for both, whether the pointer moved, clicked or stayed | Tests |
| 261 | The example in Help could be a thin sliver, which explains little | The tone most like what the text describes: loud at first, dying away all the way round | Seen, four launches |
| 262 | Two folders with one name and as many sounds could change places in the catalogue | Their paths decide | Test |

## Round 22

Captures studied in both looks, nothing to fix. Hunter: one small bug and two contrived ones. Measured: 116.5 frames a second and 507 MB under abuse; shortcuts and the work
order round trip pass.

| # | Issue | Fix | Checked |
|---|---|---|---|
| 263 | After Stop, with the pointer at rest on a hole, the headline still spoke of another key than the line at the pointer: 260 by yet another way | The rule now lives in the model instead of the view: while the machine stands still the headline follows the pointer, whatever has changed | Random walks of three people: mouse, keyboard, and playing along |
| 264 | After painting pegs with a drag, the line at the pointer described the hole where the drag began | It is asked again when the button comes up | Same walks |
| 265 | Typing a key over the same peg moved on without a sound | It is heard like any other | Test |

## Round 23, clean

Captures studied in both looks: nothing to fix. The hunter compared the screen with the truth over random walks through the catalogue, dropped apps and folders, grooves, mutes and fourteen
relaunches: no bug of any size. All 46 core and 138 app tests pass. Measured: 116.9 frames a second and 466 MB under abuse; shortcuts and the work order round trip pass; no crash.

One thing was seen once and never again: with the Mac at several hundred times its normal load, Command-F did not put the caret into the search field. 45 more tries did not bring it back.

## After release preparation

| # | Issue | Fix | Checked |
|---|---|---|---|
| 266 | macOS warned that the app "will not open in macOS 28". The app has an Apple silicon half, but its Intel half had been started once under Rosetta as a test, the only such start found | `LSRequiresNativeExecution`: an Apple silicon Mac never runs the Intel half. Intel Macs are not affected | Started normally and with `open --arch x86_64`: ARM64 both times |
