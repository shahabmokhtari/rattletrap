# What still needs a person

Nothing here blocks using the app. These are the things that could not be checked on an unattended Mac.

| What | Why it could not be done | How to check it |
|---|---|---|
| **Listening** | Nobody was here to hear it. Exports were measured instead: no clipped samples, no offset, silent ends, and Apple's own classifier calls every one of them music | Press Space, then Return a few times. Judge the balance of the five rows |
| **VoiceOver, in use** | The accessibility tree was read and every control has a name, a role and a value, but no one has listened to it | Command-F5, then walk through the bench with VoiceOver and the arrow keys |
| **A real drag from Finder** | This shell may not control the mouse outside the app. The code that receives a drop was run with real apps and files | Drop Mail, then a folder, then a single sound file on the window |
| **The Save, Export and Share panels** | They are drawn by the system, so the app cannot photograph them. They open, and saving and exporting were tested past the panel | Command-S, Command-E, File > Share Work Order |
| **Real sleep and wake** | Sleeping would have ended the unattended run. The sleep notice was simulated and the sound came back | Start the machine, close the lid, open it, press a key |
| **Changing the audio device while it plays** | No second device here | Start the machine, then connect headphones |
| **A second display** | Only the built-in one here | Drag the window across, and open the catalogue there |
| **An Intel Mac** | The Intel half was launched under Rosetta and ran, not on real hardware | Launch it on one |
| **The trackpad's haptic ticks** when painting pegs | They can only be felt | Drag across the holes |
| **Giving the app to others** | It is signed for this Mac only. Notarising needs a paid developer account | Sign with your Developer ID, then notarise |

No permission dialog ever appeared: the app reads only what any app may read and asks for nothing.
