# Design brief: Percussive Maintenance

**Feeling.** Lifting the lid of a machine you thought you knew and finding it full of small, beautiful parts.
Curiosity first, then the grin of hitting it and hearing it work.

**Signature moment.** You open the app. The names of sounds nobody was meant to see stream past while it looks
inside your apps. Then forty machined parts drop into the bed, the top row ringing as it lands. You press a key.
It is Excel. You press Space, and your Mac is a groove machine.

**The central idea: the shape is the sound.** Every part is a cam, the disc that tells a mechanical music machine
when to strike. One turn is one play of the sound and the radius is its loudness, starting with the attack at the
top. A click is a needle, a bell is a snail shell, a rattle has teeth. When a sound plays its cam turns exactly once.
Nothing is decoration, and no two Macs look alike.

**Main interaction.** The bed is your keyboard, row for row. Low sounds lie low, bright ones high:
tones on the numbers, ticks on Q, snaps on A, thuds and bass on Z. Below it is the rail, two bars of holes; a peg in a hole is a hit.

## Colour
| Name | Light | Dark | Use |
|---|---|---|---|
| Bed | `#B0C0B7` | `#23332E` | machine-tool enamel, the green-grey of old lathes |
| Ink | `#1E2A26` | `#E6ECE8` | stamped lettering |
| Brass gold | `#D9A21B` | same | tones |
| Bare aluminium | `#C9CED1` | same | ticks |
| Red | `#C93A22` | same | snaps |
| Blue | `#2B62A8` | same | thuds |
| Green | `#2F8A5B` | same | bass |

Colour is only ever a family. It never means "active" or "selected"; those are shown by movement and light.
Families are also told apart by row and by lane, so nothing depends on seeing colour.

## Type
**DIN Alternate** for everything stamped on the machine: names, key letters, lanes, numbers. It began as the German
engineering lettering standard, and it ships with macOS. **SF Pro** for sentences and system controls.
Sound names are shown exactly as their developer typed them, at 34 pt, because the names are half the joy.

## Motion
- A cam turns once per play, at the speed of its sound. Struck again, it carries on from where it is.
- A struck part jumps on its spindle and the light across its face shivers, then settles like a cymbal.
- New parts drop in from above with weight; old ones are lifted out. Any of it can be interrupted.
- Reduce Motion: nothing turns, jumps or drops. A struck part brightens and fades.
- When nothing sounds, nothing moves and nothing is drawn.

## Sound
Only sounds from this Mac. They are tuned to one pentatonic scale, levelled per family and placed in one small room.
The interface itself is silent.

## Directions explored
1. **Machine bed** (chosen): [a-machine-bed.png](docs/directions/a-machine-bed.png). Enamel, milled wells, anodised cams.
2. **Service manual**: [b-service-manual.png](docs/directions/b-service-manual.png). Ink line drawings on white. Elegant and the
   clearest view of the shapes, but it explains a machine where the first makes you want to touch one.
3. **Cut paper**: [c-cut-paper.png](docs/directions/c-cut-paper.png). Poster-flat shapes. The most striking still; it had no
   answer to "what does it do when you hit it", and metal does.

Why this look belongs to this idea: percussive maintenance is hitting a machine until it works. So there is a machine,
it has parts, and you hit them.
