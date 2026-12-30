# Uniqueness

**Chosen idea: Rattletrap** (called Percussive Maintenance while it was built). Your Mac has thousands of sounds buried inside its apps.
This finds them all and puts them under your keyboard as an instrument.

**Result: no equivalent found** (searched 29 December 2026). That is the outcome of the searches listed
below, not proof that nothing exists. Our own confidence is about 80%.

## Shortlist and verdicts

| Idea | Verdict | Deciding evidence |
|---|---|---|
| **Hidden sampler** | **No equivalent found** | nothing scans app bundles and makes them playable |
| The Mac's diary | Near | [an AWS account that writes a diary](https://builder.aws.com/content/3HthPqFAl2AfsU9isaLpd3UfaHL/my-aws-account-started-keeping-a-diary), [Daybook](https://github.com/prabeshbhetwal/Daybook) |
| Choir of Mac voices | Near, dense prior art | [Vocalotron](https://apps.apple.com/cn/app/id1458469486), [saysynth](https://pypi.org/project/saysynth), [VX-323](https://synthtopia.com/?p=2084), [Blob Opera](https://experiments.withgoogle.com/blob-opera) |
| App graveyard | **Exists**, dropped | [App Graveyard](https://github.com/raushanichaudhary/app-graveyard): tombstones, local-model epitaphs, macOS |
| Optical desk | **Exists** on the web, dropped | [Neon "Across the Desk"](https://github.com/neomjs/neo/pull/23559), [Knothole](https://github.com/Ale-Newport/Multi-Window) |
| Room camera | **Exists**, dropped | [ReverbRooms](https://github.com/timspin-ops/ReverbRooms), [rconvolve](https://rconvolve.pages.dev/) |

## Closest products to the chosen idea

| Product | What overlaps | What is different here |
|---|---|---|
| [XLN Audio XO](https://www.kvraudio.com/product/xo-by-xln-audio) | finds one-shots on disk, sorts by similarity, has a sequencer | made for a producer's sample library; you need samples first. Here the Mac and its apps *are* the instrument, and you can play one app at a time |
| [Algonaut Atlas 2](https://www.soundonsound.com/reviews/algonaut-atlas-2?amp) | clusters samples by timbre, builds kits | you choose library folders |
| [Samplism](https://apps.apple.com/us/app/samplism/id1034950576) | detects sound content of installed music software | tag browser for known libraries, not an instrument, nothing about ordinary apps |
| [File Juicer](https://echoone.com/filejuicer/formats/sfil) | pulls sound resources out of applications | extraction utility, you get files |
| [macossystemsounds](https://awesome.ecosyste.ms/projects/github.com%2Fextratone%2Fmacossystemsounds) | the system sounds, already extracted | a static collection |
| [Mike Solomon's 2008 tune](https://tidbits.com/2008/09/29/sound-different-with-apple-soundtrack/), [A. G. Cook's "Start Up"](https://musicradar.com/news/apple-start-up-ag-cook) | music made of Apple sounds | finished pieces by hand: proof people love the material |

**The honest objection:** "point XO at /Applications". That gives a map of samples. It does not give you
these three things, which are the product:
1. Nothing to collect or configure: open it and your own Mac is already an instrument.
2. **Strip one app**: drop Excel on the bench and play nothing but Excel, kick drum included.
3. **Work orders**: a saved groove holds no audio. On a friend's Mac it is rebuilt from the nearest
   sounds *their* Mac has, so it plays everywhere and sounds the same nowhere.

## Prototypes and why this one won

| Prototype | Riskiest part | What happened |
|---|---|---|
| Hidden sampler | are there enough good sounds, and can they be found and sorted fast? | 3,521 files on this Mac, 3,503 decoded and analysed in **0.98 s**. Three fully automatic kits rendered as grooves; Apple's sound classifier heard "music" at 0.81-0.87 and "synthesizer" at 0.75-0.80 |
| The Mac's diary | is the on-device model's voice worth reading daily? | no. Three runs on realistic facts gave list-like fragments ending in stock gloom ("Waiting. No one came."), and invented a mood the facts did not hold |
| Optical desk | light across real windows | beam maths and redraw were fast (120 redraws in 0.02 s), but no faithful composite capture was obtained, so its looks were **not** judged. It was dropped because it already exists |

The sampler was the most surprising (nobody expects 3,500 sounds, or `msosndNavZoomIn` in Excel), needs no
permission, answers the keyboard at once and changes whenever you install something.

## What was searched

Web search only (it returns summaries and links, US results). Reddit blocks the tool, so **Reddit was
effectively not checked** despite queries aimed at it. None of the products above were run.

Hidden sampler (22):
Mac app scans installed applications for hidden sound files in app bundles and plays them as an instrument sampler ·
make beats with macOS system sounds drum machine app keyboard ·
extract audio files from .app bundles Mac utility sound extractor browse system sounds ·
automatically find all samples on your computer and arrange by timbre similarity ·
Mac app to browse and play all sound effects inside installed applications Contents/Resources ·
"system sounds" macOS instrument GarageBand OR Ableton OR Kontakt ·
Windows system sounds remix drum machine app ·
"your Mac" sounds hidden in apps sampler groovebox ·
GitHub: macOS system sounds sampler; find audio files cluster t-SNE sample map; extract app sounds from all applications; macOS system sounds music toy sequencer ·
Hacker News: play your Mac's system sounds as a drum machine ·
Reddit wording: song made using only Mac system sounds; play sounds hidden inside apps as instrument ·
Product Hunt: turn your computer's hidden sounds into music instrument ·
Setapp: music making sampler drum pad keyboard ·
KVR: auto sort samples from hard drive random drum kit generator ·
App Store: sampler finds sounds already on your Mac ·
drag any Mac app onto it to turn the app's own sounds into a drum kit ·
share a beat pattern file that plays with the recipient's own computer sounds ·
"Percussive Maintenance" app (no product by that name found) ·
"Rattletrap" app (App Store, Homebrew and GitHub: no Mac or music app by that name).

The other five ideas had 13 to 26 searches each over the same places: the diary 19 (first-person machine journals,
dark-wake explainers, Setapp, App Store, GitHub, Hacker News wording), the graveyard 15, the voice choir 21
(TUNE-format scripts, VocalWriter, KVR choirs), the optical desk 27 (itch.io, Steam, multi-window games) and the
room camera 24 (impulse-response apps on every platform).
