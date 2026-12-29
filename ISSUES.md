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
