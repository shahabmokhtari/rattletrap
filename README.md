# Rattletrap

**It finds every sound buried in your Mac's apps and puts forty of them under your keyboard as an instrument.**

Try the machine in your browser: [rattletrap.awesomehq.app](https://rattletrap.awesomehq.app)

![The bench](docs/screenshots/01-ready-light.png)

Your Mac holds thousands of sounds nobody plays: Mail's failure thud, the click of a VoiceOver cursor, a doorbell inside
iMovie. This app finds them, about 2,000 on the Mac it was built on, and turns each into a metal cam. The outline of a disc
is the loudness of its sound, and one turn is one play. Nothing is synthesised and nothing is bundled: every note you
hear was already on your computer.

## How to use it

1. **Press any key.** Numbers are tones, Q to P are ticks, A to ; are snaps, Z to B are thuds, N to / are bass.
2. **Press Space.** The machine plays a groove with your sounds.
3. **Press Return** for new sounds, **Shift-Return** for a new groove.
4. **Drop an app on the window** to hear only that app. Mail has four sounds, and they make a fine drum kit.
5. **Rest the pointer on a hole** in the grid: it says which sound a peg there plays, or would play.

| Keys | |
|---|---|
| Shift and a key, Option and a key | Swap that sound for a similar one, keep it when the others change |
| Command-R | Record what you play into the groove |
| Option-Command-1 to 5 | Mute a row, as does a click on its name |
| Arrow keys | Tempo (up, down) and swing (left, right) |
| Tab | Move to the grid and put pegs in with the keys |
| Command-L, Command-F | The catalogue of every sound found; search by name, app or likeness ("bell", "water") |
| Command-S, Command-E | Save a work order, export audio (WAV or M4A) |
| Command-Z | Undo anything |

A **work order** is your groove as a file, to keep or to send to a friend (the Save menu does both). It holds no audio, only measurements, so their Mac rebuilds your
groove from the nearest sounds it has. The same tune, played by a different computer.

Nothing leaves your Mac unless you send it, no app is changed, and there is no account, network access or permission to grant.
The sounds belong to whoever made them: check before you publish an export.

## What it looks like

All of these are the running app, captured by itself. For the pictures it searched only macOS and Apple's own apps.

| | |
|---|---|
| ![Playing, in the dark](docs/screenshots/03-playing-dark.png) | ![Two sounds kept by their clamps](docs/screenshots/02-kept-light.png) |
| The machine at work | Clamps hold the sounds you keep |
| ![The catalogue](docs/screenshots/04-catalogue-light.png) | ![Only Mail](docs/screenshots/05-only-mail-dark.png) |
| Everything that is called or sounds like "water" | Nothing but Mail, and two sounds that were kept |

<img src="docs/icon.png" width="128" alt="The icon: a red cam in a round hole, in pale green enamel">

## How to build it

The app runs on macOS 15 or later. It was built with Xcode 27.2, the only version tried. There are no outside dependencies.

```bash
./build.sh Release
```

The app lands in `build/Release/Rattletrap.app`. Or open `Rattletrap.xcodeproj` and press Run.
`./test.sh` runs all the tests in about ten minutes. The website is deployed from `site` with `npx wrangler deploy`. The project file is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen), which you need only if you add files.

| Folder | |
|---|---|
| `Packages/Workshop` | Finding, measuring, tuning and mixing sounds. No interface |
| `App/Sources` | The bench (Metal), catalogue, menus and audio engine |
| `Tools/IconMaker` | Draws the icon, which is in `docs/icon.png` too |
| `site` | The website: plain HTML, CSS and JavaScript, no build step. The bench there is the app's shader moved to WebGL, and its sounds are made in the browser |

## Strengths

- The idea needs a Mac, and yours sounds different from everybody else's.
- Fun within seconds, all from the keyboard, with undo for everything.
- Runs at the display's full rate (120 frames a second here), and draws nothing when nothing moves.
- Speech is kept off the bench by Apple's on-device sound classifier, which also powers the search by likeness.

## Weaknesses

- **It is a toy with depth, not a studio.** One groove of two bars, no song mode, no effects, no MIDI.
- **It depends on what is installed.** A Mac without iMovie, GarageBand or Office has fewer and plainer sounds.
- **Names come from file names.** The app tidies them, but `Cr Out 5 Zakb` stays a mystery.
- **"Sounds like" is a guess**, and sometimes a funny one.
- **The first launch works hard**: a few seconds of searching, then about half a minute of
  quiet listening in the background, or longer while the Mac is busy with something else.
- **Nobody has listened to it yet.** It was built and measured unattended.
- It is signed for local use only, so another Mac will warn about it.

## What still needs a person

Nothing here blocks using the app. These are the things that could not be checked on an unattended Mac.

| What | Why it could not be done | How to check it |
|---|---|---|
| **Listening** | Nobody was here to hear it. Exports were measured instead: no clipped samples, no offset, silent ends, and Apple's own classifier calls every one of them music | Press Space, then Return a few times. Judge the balance of the five rows |
| **VoiceOver, in use** | The accessibility tree was read and every control has a name, a role and a value, but no one has listened to it | Command-F5, then walk through the bench with VoiceOver and the arrow keys |
| **A real drag from Finder** | This shell may not control the mouse outside the app. The code that receives a drop was run with real apps and files | Drop Mail, then a folder, then a single sound file on the window |
| **The Save, Export and Share panels** | They are drawn by the system, so the app cannot photograph them. They open, and saving and exporting were tested past the panel | Command-S, Command-E, File > Send to a Friend |
| **Real sleep and wake** | Sleeping would have ended the unattended run. The sleep notice was simulated and the sound came back | Start the machine, close the lid, open it, press a key |
| **Changing the audio device while it plays** | No second device here | Start the machine, then connect headphones |
| **A second display** | Only the built-in one here | Drag the window across, and open the catalogue there |
| **An Intel Mac** | The Intel half was launched under Rosetta and ran, not on real hardware | Launch it on one |
| **The trackpad's haptic ticks** when painting pegs | They can only be felt | Drag across the grid |
| **Giving the app to others** | It is signed for this Mac only. Notarising needs a paid developer account | Sign with your Developer ID, then notarise |

No permission dialog ever appeared: the app reads only what any app may read and asks for nothing.

## More

[UNIQUENESS.md](UNIQUENESS.md) on why this did not exist, [DESIGN.md](DESIGN.md) for the design brief,
[DECISIONS.md](DECISIONS.md), [ISSUES.md](ISSUES.md) for everything found and fixed, [PROGRESS.md](PROGRESS.md).
