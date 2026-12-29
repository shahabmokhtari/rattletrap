# Percussive Maintenance

**It finds every sound buried in your Mac's apps and puts forty of them under your keyboard as an instrument.**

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

| Keys | |
|---|---|
| Shift and a key, Option and a key | Swap that sound for a similar one, keep it when the others change |
| Command-R | Record what you play into the groove |
| Arrow keys | Tempo (up, down) and swing (left, right) |
| Tab | Move to the holes below the keys and type into them |
| Command-L, Command-F | The catalogue of every sound found; search by name, app or likeness ("bell", "water") |
| Command-S, Command-E | Save a work order, export audio (WAV or M4A) |
| Command-Z | Undo anything |

A **work order** is a file you can send to a friend. It holds no audio, only measurements, so their Mac rebuilds your
groove from the nearest sounds it has. The same tune, played by a different computer.

Nothing leaves your Mac, no app is changed, and there is no account, network access or permission to grant.
The sounds belong to whoever made them: check before you publish an export.

## How to build it

You need macOS 15 or later and Xcode 26 or later. There are no outside dependencies.

```bash
./build.sh Release
```

The app lands in `build/Release/Percussive Maintenance.app`. Or open `PercussiveMaintenance.xcodeproj` and press Run.
`./test.sh` runs all the tests in about twenty seconds. The project file is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen), which you need only if you add files.

| Folder | |
|---|---|
| `Packages/Workshop` | Finding, measuring, tuning and mixing sounds. No interface, fully tested |
| `App/Sources` | The bench (Metal), catalogue, menus and audio engine |
| `Tools/IconMaker` | Draws the icon |

## Strengths

- The idea needs a Mac, and yours sounds different from everybody else's.
- Fun within seconds, all from the keyboard, with undo for everything.
- Runs at the display's full rate (120 frames a second here), and draws nothing when nothing moves.
- Speech is kept off the bench by Apple's on-device sound classifier, which also powers the search by likeness.

## Weaknesses

- **It is a toy with depth, not a studio.** One groove of two bars, no song mode, no effects, no MIDI.
- **It depends on what is installed.** A Mac without iMovie, GarageBand or Office has fewer and plainer sounds.
- **Names are what the developers left behind**, such as `connect_power-D52-D53-D54`. Charming or cryptic, depending on you.
- **"Sounds like" is a guess**, and sometimes a funny one.
- **The first launch works hard**: a few seconds of searching, then about a minute of quiet listening in the background.
- **Nobody has listened to it yet.** It was built and measured unattended.
- It is signed for local use only, so another Mac will warn about it.

## What still needs a person

NEEDS_TABLE

## More

[UNIQUENESS.md](UNIQUENESS.md) on why this did not exist, [DESIGN.md](DESIGN.md) for the design brief,
[DECISIONS.md](DECISIONS.md), [ISSUES.md](ISSUES.md) for everything found and fixed, [PROGRESS.md](PROGRESS.md).
